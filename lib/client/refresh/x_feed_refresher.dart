import 'dart:async';
import 'dart:math';

import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/account_selector.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/refresh/x_refresh_pacer.dart';
import 'package:quax/client/refresh/x_refresh_scheduler.dart';
import 'package:quax/client/regulated_fetch.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/client/x_feed_chunk.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/network/account_endpoint.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/refresh/feed_refresher.dart';
import 'package:quax/network/refresh/refresh_errors.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/utils/iterables.dart';

/// The loop sends nothing once the screen was not touched for this long.
const idleAfter = Duration(minutes: 2);

/// Refreshes the feeds one chunk at a time, at the pace X bears without suspending the accounts: when the user pulls a
/// feed, when it opens late, and, for a feed of several chunks, in a slow loop while the user reads it.
class XFeedRefresher extends FeedRefresher {
  final RegulatedFetch fetch;
  final List<Account> Function() accounts;
  final Stream<void> accountsChanged;
  final Random random;

  /// The chunks whose search the user waits for, which then hears of a rate limit too.
  final Set<String> _awaitedByUser = {};
  final List<StreamSubscription<void>> _subscriptions = [];
  Map<String, XFeedChunk> _chunksByHash = {};
  List<RefreshChunk> _chunks = [];
  bool _feedsKnown = false;
  // The last touch of the screen: the loop sends nothing once the user left the app on screen alone
  DateTime? _lastActivity;
  // The loop waits for a minute after a search of a gesture, whatever the account
  DateTime? _loopOpensAt;
  Timer? _timer;
  // The login of each account, by account key, to tell a new login from a deletion
  Map<String, String> _logins = {};
  // Without account, one search is tried as a guest each time the app shows
  bool _guestSearchDue = false;
  Object? _guestError;

  XFeedRefresher(
    super.host, {
    required this.fetch,
    required this.accounts,
    required this.accountsChanged,
    required this.random,
  });

  @override
  bool get needsAccount => true;

  @override
  int get accountCount => accounts().length;

  @override
  Object? get missingAccount => _guestError;

  @override
  void start() {
    _logins = _loginsOf(accounts());
    _subscriptions
      ..add(accountsChanged.listen((_) => _onAccountsChanged()))
      ..add(fetch.successes.listen(_onSuccess));
  }

  @override
  void destroy() {
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }

  @override
  void feedsRead(ChunksByFeed feeds) {
    _chunksByHash = chunksByHash(feeds).cast();
    _chunks = refreshChunksOf(feeds);
    if (_feedsKnown) return _planAgain();
    _feedsKnown = true;
    _loopOpensAt = _minuteAfterLastSearch();
  }

  @override
  void appShown() {
    _guestSearchDue = true;
    _lastActivity = host.now();
  }

  @override
  void appHidden() => _timer?.cancel();

  /// Wakes the loop up when it slept.
  @override
  void userActive() {
    _lastActivity = host.now();
    if (!(_timer?.isActive ?? false)) _scheduleLoop();
  }

  bool _isIdle(DateTime now) => _lastActivity == null || now.difference(_lastActivity!) >= idleAfter;

  /// When the loop may start in an app launched again: closing it does not reset the pace of its searches.
  DateTime? _minuteAfterLastSearch() {
    final now = host.now();
    final asked = _chunks.map((chunk) => host.times[chunk.hash]?.attemptedAt).nonNulls;
    final past = asked.where((time) => !time.isAfter(now));
    return past.sorted((a, b) => b.compareTo(a)).firstOrNull?.add(normalRhythmFloor);
  }

  @override
  void feedShown() {
    _refreshIfLate();
    _planAgain();
  }

  void _planAgain() {
    _searchAsGuestOnce();
    _scheduleLoop();
  }

  Iterable<RefreshChunk> get _shownChunks => _chunks.where((chunk) => chunk.feeds.contains(host.shownFeedId));

  bool _isAsked(RefreshChunk chunk) => host.requests.containsKey(chunk.hash);

  /// Refreshes one chunk of the shown feed, unless one was asked lately or X refuses every account. A feed of one chunk
  /// waits for the user to pull it, once it loaded.
  void _refreshIfLate() {
    final shown = _shownChunks.toList();
    if (!host.isRunning || accounts().isEmpty || !shown.any(_isAccepted)) return;
    if (shown.length == 1 && host.times[shown.single.hash]?.refreshedAt != null) return;
    if (shown.any((chunk) => _isAsked(chunk) || !isLate(host.times[chunk.hash], host.now()))) return;
    unawaited(_searchForUser(chunksByPriority(shown, host.times, host.now()).first.hash));
  }

  /// Refreshes the chunk that needs it most. A search of the feed already on its way is not sent twice.
  @override
  Future<bool> pull(Map<String, FeedChunk> chunks) async {
    final pulled = _chunks.where((chunk) => chunks.containsKey(chunk.hash));
    final hash =
        (pulled.firstWhereOrNull(_isAsked) ?? chunksByPriority(pulled, host.times, host.now()).firstOrNull)?.hash;
    return hash != null && await _awaitForUser(hash, () => host.requests[hash] ?? _searchForUser(hash));
  }

  /// Sends the request of [failure] again, with its account. Another chunk of the shown feed stands in for one no feed
  /// is made of anymore.
  @override
  Future<bool>? retry(RefreshFailure failure) {
    final sentOn = failure.sentOn;
    final account = accounts().firstWhereOrNull((saved) => accountKey(saved) == sentOn?.account);
    final sameType = _shownChunks.where((chunk) => chunk.endpoint == sentOn?.endpoint);
    final hash = _chunksByHash.containsKey(failure.hash)
        ? failure.hash
        : chunksByPriority(sameType, host.times, host.now()).firstOrNull?.hash;
    if (account == null || hash == null) return null;
    return _awaitForUser(
      hash,
      () => host.requests[hash] ?? _search(account, _chunksByHash[hash]!, RequestOrigin.gesture),
    );
  }

  Future<bool> _awaitForUser(String hash, Future<bool> Function() search) {
    _awaitedByUser.add(hash);
    return search().whenComplete(() => _awaitedByUser.remove(hash));
  }

  Future<bool> _searchForUser(String hash) {
    final chunk = _chunksByHash[hash]!;
    final account = _accountFor(chunk.endpoint);
    return account == null ? _searchAsGuest(chunk) : _search(account, chunk, RequestOrigin.gesture);
  }

  /// The account to search with on a gesture: like any request of the user, one X refused only when no other is left.
  Account? _accountFor(String endpoint) {
    AccountEndpoint of(Account account) => AccountEndpoint(account: accountKey(account), endpoint: endpoint);
    final picked = AccountSelector(
      accounts(),
      hasCredit: (account) => fetch.status.hasCredit(of(account), host.now()),
      isRefused: (account) => fetch.status.isRefused(of(account), loginId: account.id),
    ).pick(tried: const {});
    // Without credit left, the search tells when to try again
    return picked ?? accounts().firstOrNull;
  }

  void _searchAsGuestOnce() {
    final chunk = _shownChunks.firstOrNull;
    if (!host.isRunning || !_guestSearchDue || accounts().isNotEmpty || chunk == null) return;
    _guestSearchDue = false;
    if (!_isAsked(chunk)) unawaited(_searchAsGuest(_chunksByHash[chunk.hash]!));
  }

  /// Searches [chunk] as a guest, and tells when it fails that an account is needed.
  Future<bool> _searchAsGuest(XFeedChunk chunk) => _run(chunk, () async {
    try {
      await host.noteAnswer(chunk, await _firstPageOf(chunk, fetch.get));
      _guestError = null;
      return true;
    } catch (_) {
      // An account added meanwhile makes the guest search pointless
      if (accounts().isEmpty) _guestError = NoAccountAvailableException();
      return false;
    }
  });

  /// Searches [chunk] with [account], and tells whether X answered.
  Future<bool> _search(Account account, XFeedChunk chunk, RequestOrigin origin) => _run(chunk, () async {
    var sent = fetch.lastSent;
    var reachedX = false;
    if (origin == RequestOrigin.gesture) _loopOpensAt = host.now().add(normalRhythmFloor);
    try {
      final page = await _firstPageOf(chunk, (uri) async {
        final response = await fetch.sendAs(account, uri, origin, onSent: (number) => sent = number);
        reachedX = true;
        return response;
      });
      await host.noteAnswer(chunk, page);
      return true;
    } on AccountGoneException {
      return false;
    } catch (error) {
      if (reachedX || _mayHaveReachedX(error)) host.noteAttempt(chunk, error);
      _noteError(chunk, account, error, sent: sent);
      return false;
    }
  });

  Future<bool> _run(XFeedChunk chunk, Future<bool> Function() search) {
    final running = host.run(chunk, search);
    // The search took its turn before its first await: the loop now waits after it
    _scheduleLoop();
    return running.whenComplete(_scheduleLoop);
  }

  Future<PostPage> _firstPageOf(XFeedChunk chunk, XFetch send) async =>
      (await chunk.loadWith((uri) => send(uri).then(checkStatusCode), null)).orThrow();

  void _noteError(XFeedChunk chunk, Account account, Object error, {required int sent}) {
    // The loop just waits for the end of the window
    if (isRateLimit(error) && !_awaitedByUser.contains(chunk.hash)) return;
    final accountEndpoint = AccountEndpoint(account: accountKey(account), endpoint: chunk.endpoint);
    // The error of a login the user replaced since would bring back a card just dropped
    if (_logins[accountEndpoint.account] != account.id) return;
    host.errors.add((error: error, hash: chunk.hash, sentOn: accountEndpoint, sent: sent));
  }

  /// Takes an added account into the rotation, and forgets what was known of an account deleted or logged in again.
  void _onAccountsChanged() {
    final logins = _loginsOf(accounts());
    for (final key in _logins.keys.where((key) => logins[key] != _logins[key])) {
      if (logins.containsKey(key)) {
        host.errors.accountLoggedInAgain(key);
      } else {
        fetch.status.forget(key);
        host.errors.accountDeleted(key);
      }
    }
    _logins = logins;
    if (logins.isNotEmpty) _guestError = null;
    if (!_feedsKnown) return;
    feedShown();
    host.publish();
  }

  void _onSuccess(RequestSucceeded success) {
    host.errors.accountSucceeded(success.accountEndpoint, success.sent);
    host.publish();
  }

  /// Plans the next request of the loop, unless the user would be idle by then: the next touch plans it again.
  void _scheduleLoop() {
    _timer?.cancel();
    if (!host.isRunning) return;
    final plan = planNextRefresh(_refreshState(), random);
    if (plan == null || _isIdle(plan.start)) return;
    final wait = plan.start.difference(host.now());
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () => _sendPlanned(plan));
  }

  RefreshState _refreshState() => RefreshState(
    chunks: _chunks,
    times: host.times,
    chunksInFlight: host.requests.keys.toSet(),
    shownFeed: host.shownFeedId,
    accounts: accounts(),
    endpointStatus: fetch.status,
    regulator: fetch.regulator,
    opensAt: _loopOpensAt,
    now: host.now(),
  );

  /// Sends the planned request, unless its account can no longer send or a request of the user took its turn.
  void _sendPlanned(PlannedRefresh plan) {
    final now = host.now();
    final account = accounts().firstWhereOrNull((saved) => saved.id == plan.account.id);
    final accountEndpoint = AccountEndpoint(account: accountKey(plan.account), endpoint: plan.chunk.endpoint);
    final canSend =
        !_isIdle(now) &&
        account != null &&
        !fetch.status.isRefused(accountEndpoint, loginId: account.id) &&
        backgroundMayUseCredit(fetch.status.limitOf(accountEndpoint, now)) &&
        !fetch.regulator.earliestStart(accountEndpoint, RequestOrigin.background, now).isAfter(now);
    if (!canSend) return _scheduleLoop();
    unawaited(_search(account, _chunksByHash[plan.chunk.hash]!, RequestOrigin.background));
  }

  @override
  bool canLoad(String hash) => _chunks.any((chunk) => chunk.hash == hash && (_isAsked(chunk) || _isAccepted(chunk)));

  /// Whether X does not refuse all the accounts on the endpoint of [chunk].
  bool _isAccepted(RefreshChunk chunk) => accounts().any(
    (account) => !fetch.status.isRefused(
      AccountEndpoint(account: accountKey(account), endpoint: chunk.endpoint),
      loginId: account.id,
    ),
  );
}

/// Whether X may have got the request that failed with [error].
bool _mayHaveReachedX(Object error) =>
    error is TimeoutException || error is AccountSuspendedException || error is SessionRejectedException;

Map<String, String> _loginsOf(List<Account> accounts) => {
  for (final account in accounts) accountKey(account): account.id,
};

/// The chunks of X in [feeds], each once with all the feeds made of it.
List<RefreshChunk> refreshChunksOf(ChunksByFeed feeds) {
  // The hash of a chunk is computed at each read
  final hashesByFeed = feeds.map((feed, chunks) => MapEntry(feed, chunks.map((chunk) => chunk.hash).toSet()));
  Set<String> feedsOf(String hash) =>
      hashesByFeed.entries.where((feed) => feed.value.contains(hash)).map((feed) => feed.key).toSet();
  return [
    for (final MapEntry(key: hash, value: chunk) in chunksByHash(feeds).entries)
      if (chunk is XFeedChunk) RefreshChunk(hash, chunk.endpoint, feedsOf(hash)),
  ];
}

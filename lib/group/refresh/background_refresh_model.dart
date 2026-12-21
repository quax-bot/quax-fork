import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_triple/flutter_triple.dart';
import 'package:logging/logging.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/regulated_fetch.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunk_page.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';
import 'package:quax/group/refresh/background_refresh_scheduler.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/subscriptions/refreshed_profiles.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

/// Keeps the first page of every chunk of the feeds up to date while the app is on screen, and tells what failed.
/// The loop sends nothing once the screen was not touched for this long.
const idleAfter = Duration(minutes: 2);

class BackgroundRefreshModel extends Store<BackgroundRefreshState> {
  static final _log = Logger('BackgroundRefreshModel');

  final FeedCache cache;
  final RegulatedFetch fetch;
  final List<Account> Function() accounts;
  final Stream<void> accountsChanged;
  final Future<Map<String, List<FeedChunk>>> Function() feeds;
  final ShownFeedId shownFeed;
  final void Function(Iterable<UserWithExtra> authors) onAuthors;
  final Random random;

  final Set<String> _chunksInFlight = {};
  final Set<String> _accountsInFlight = {};
  final List<StreamSubscription<void>> _subscriptions = [];
  Disposer? _stopObservingShownFeed;
  Map<String, FeedChunk> _chunksByHash = {};
  List<RefreshChunk> _chunks = [];
  Map<String, RefreshTimes> _times = {};
  bool _loaded = false;
  int _reloads = 0;
  bool _running = false;
  bool _stopped = false;
  // The last touch of the screen: the loop sends nothing once the user left the app on screen alone
  DateTime? _lastActivity;
  Timer? _timer;
  // The login of each account, by account key, to tell a new login from a deletion
  Map<String, String> _logins = {};
  // Without account, one search is tried as a guest each time the app shows
  bool _guestSearchDue = false;
  final Map<String, RefreshFailure> _accountErrors = {};
  final Map<String, DateTime> _lastSuccess = {};
  final Map<String, RefreshFailure> _chunkErrors = {};
  final Set<String> _retrying = {};
  Object? _guestError;

  BackgroundRefreshModel({
    required this.cache,
    required this.fetch,
    required this.accounts,
    required this.accountsChanged,
    required this.feeds,
    required this.shownFeed,
    required this.onAuthors,
    required this.random,
  }) : super(const BackgroundRefreshState());

  /// Follows the chunks of the feeds and the shown feed, and runs while [lifecycleState] says the app is on screen.
  Future<void> start(AppLifecycleState? lifecycleState) async {
    _logins = _loginsOf(accounts());
    _subscriptions
      ..add(FeedChunksChanged.changes.listen((_) => _reloadChunks()))
      ..add(accountsChanged.listen((_) => _onAccountsChanged()))
      ..add(fetch.successes.listen(_onSuccess));
    _stopObservingShownFeed = shownFeed.observer(onState: (_) => _planAgain());
    lifecycleChanged(lifecycleState);
    await _reloadChunks();
  }

  /// Stops planning requests. The answers of the requests still on their way are still stored.
  Future<void> stop() async {
    _stopped = true;
    _running = false;
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _stopObservingShownFeed?.call();
  }

  /// Runs while the app is visible, even without the focus, and catches up each time it comes back.
  void lifecycleChanged(AppLifecycleState? state) {
    final running = !_stopped && (state == AppLifecycleState.resumed || state == AppLifecycleState.inactive);
    if (running == _running) return;
    _running = running;
    if (running) {
      _guestSearchDue = true;
      _lastActivity = _now();
      _planAgain();
    } else {
      _timer?.cancel();
    }
  }

  Future<void> _reloadChunks() async {
    final reload = ++_reloads;
    final Map<String, List<FeedChunk>> byFeed;
    final Map<String, RefreshTimes> times;
    try {
      byFeed = await feeds();
      times = await cache.refreshTimes();
    } catch (error, stackTrace) {
      return _log.severe('Could not read the chunks of the feeds', error, stackTrace);
    }
    // A reload started later already holds newer chunks
    if (reload != _reloads) return;
    _chunksByHash = chunksByHash(byFeed);
    _chunks = refreshChunksOf(byFeed);
    // The times known here may be newer than the ones written
    _times = {...times, ..._times}..removeWhere((hash, _) => !_chunksByHash.containsKey(hash));
    _loaded = true;
    _planAgain();
  }

  /// Notes that the user touched the screen, which plans the next request when none was planned: one past the idle
  /// time of the previous touch was left without timer.
  void userActive() {
    _lastActivity = _now();
    if (!(_timer?.isActive ?? false)) _replan();
  }

  bool _isIdle(DateTime now) => _lastActivity == null || now.difference(_lastActivity!) >= idleAfter;

  /// Plans the next request again, and searches as a guest when that is due.
  void _planAgain() {
    if (!_loaded) return;
    _replan();
    _publish();
    final shownChunk = _chunks.firstWhereOrNull((chunk) => chunk.feeds.contains(shownFeed.id));
    if (_running && _guestSearchDue && accounts().isEmpty && shownChunk != null) {
      _guestSearchDue = false;
      unawaited(_searchAsGuest(_chunksByHash[shownChunk.hash]!));
    }
  }

  /// Takes an added account into the rotation, and forgets what was known of an account deleted or logged in again.
  void _onAccountsChanged() {
    final logins = _loginsOf(accounts());
    final changed = _logins.keys.where((key) => logins[key] != _logins[key]);
    for (final key in changed) {
      _accountErrors.remove(key);
      if (!logins.containsKey(key)) {
        fetch.status.forget(key);
        _lastSuccess.remove(key);
        // A deleted account takes its cards away, those of its chunks too
        _chunkErrors.removeWhere((_, failure) => failure.account == key);
      }
    }
    _logins = logins;
    if (logins.isNotEmpty) _guestError = null;
    _planAgain();
  }

  /// Searches [chunk] as a guest, and tells when it fails that an account is needed.
  Future<void> _searchAsGuest(FeedChunk chunk) async {
    _chunksInFlight.add(chunk.hash);
    try {
      final page = await fetchChunkPage(chunk, null, send: (uri) => fetch.get(uri).then(checkStatusCode));
      if (page.chains.isEmpty && page.error != null) throw page.error!;
      _guestError = null;
      await _noteAnswer(chunk, page, _now());
    } catch (_) {
      // An account added meanwhile makes the guest search pointless
      if (accounts().isNotEmpty) return;
      _guestError = NoAccountAvailableException();
      _publish();
    } finally {
      _chunksInFlight.remove(chunk.hash);
      // An account added meanwhile can now ask the chunk
      _replan();
    }
  }

  void _replan() {
    _timer?.cancel();
    if (!_running || !_loaded) return;
    final plan = planNextRefresh(_state(), random);
    if (plan == null) return;
    final idleAt = _lastActivity?.add(idleAfter);
    // Past it, the next touch plans again
    if (idleAt == null || !plan.start.isBefore(idleAt)) return;
    final wait = plan.start.difference(_now());
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () => _wake(plan));
  }

  RefreshState _state() => RefreshState(
    chunks: _chunks,
    times: _times,
    chunksInFlight: _chunksInFlight,
    accountsInFlight: _accountsInFlight,
    shownFeed: shownFeed.id,
    accounts: accounts(),
    endpointStatus: fetch.status,
    regulator: fetch.regulator,
    now: _now(),
  );

  /// Sends the planned request, unless its account can no longer send or a request of the user took its turn.
  void _wake(PlannedRefresh plan) {
    final now = _now();
    final account = accounts().firstWhereOrNull((saved) => saved.id == plan.account.id);
    final accountEndpoint = AccountEndpoint(account: accountKey(plan.account), endpoint: plan.chunk.endpoint);
    final canSend =
        _running &&
        !_isIdle(now) &&
        !_chunksInFlight.contains(plan.chunk.hash) &&
        account != null &&
        !fetch.status.isRefused(accountEndpoint, loginId: account.id) &&
        backgroundMayUseCredit(fetch.status.limitOf(accountEndpoint, now)) &&
        !fetch.regulator.earliestStart(accountEndpoint, RequestOrigin.background, now).isAfter(now);
    if (!canSend) return _replan();
    // Reserved and sent in the same synchronous block, so that no request of the user comes in between
    fetch.regulator.reserve(accountEndpoint, RequestOrigin.background, now);
    _send(plan, account, accountEndpoint);
    // The other accounts need not wait for this answer
    _replan();
  }

  void _send(PlannedRefresh plan, Account account, AccountEndpoint accountEndpoint) {
    final chunk = _chunksByHash[plan.chunk.hash]!;
    _chunksInFlight.add(chunk.hash);
    _accountsInFlight.add(accountEndpoint.account);
    var reachedX = false;
    final request = fetchChunkPage(
      chunk,
      null,
      send: (uri) async {
        final response = await fetch.sendInBackground(account, uri);
        reachedX = true;
        return checkStatusCode(response);
      },
    );
    // The request left before the first await of fetchChunkPage, with this number
    final sent = fetch.lastSent;
    // A request that timed out stays in flight until X answers it, as Dart cannot cancel it
    request.whenComplete(() {
      _chunksInFlight.remove(chunk.hash);
      _accountsInFlight.remove(accountEndpoint.account);
      _replan();
    }).ignore();
    request
        .timeout(requestTimeout)
        .then(
          (page) => _onPage(plan, chunk, accountEndpoint, page, sent: sent),
          onError: (Object error) => _onFailure(plan, accountEndpoint, error, reachedX: reachedX, sent: sent),
        )
        .catchError(
          (Object error, StackTrace stackTrace) => _log.severe('Could not note an answer', error, stackTrace),
        );
  }

  Future<void> _onPage(
    PlannedRefresh plan,
    FeedChunk chunk,
    AccountEndpoint accountEndpoint,
    TweetStatus page, {
    required int sent,
  }) async {
    if (page.chains.isEmpty && page.error != null) {
      return _onFailure(plan, accountEndpoint, page.error!, reachedX: true, sent: sent);
    }
    final now = _now();
    // A login replaced since tells nothing of the new one
    final currentLogin = _logins[accountEndpoint.account] == plan.account.id;
    if (currentLogin) _lastSuccess[accountEndpoint.account] = now;
    final failure = _accountErrors[accountEndpoint.account];
    // Under the mock of X, which tells no success, the answers of the refresh drop the cards themselves
    if (currentLogin && failure?.endpoint == accountEndpoint.endpoint && sent > failure!.sent) {
      _accountErrors.remove(accountEndpoint.account);
    }
    final stored = _noteAnswer(chunk, page, now);
    _replan();
    await stored;
  }

  /// Notes the answer of X to [chunk] in memory at once, then in the cache.
  Future<void> _noteAnswer(FeedChunk chunk, TweetStatus page, DateTime now) async {
    _times[chunk.hash] = (refreshedAt: now, attemptedAt: now);
    _chunkErrors.remove(chunk.hash);
    _publish();
    onAuthors(authorsOf(page.chains));
    await cache.storeFirstPage(chunk.hash, page);
    await cache.recordRefreshed(chunk.hash, now, hasUnrelatedPosts: containsUnrelatedTweets(chunk, page));
  }

  Future<void> _onFailure(
    PlannedRefresh plan,
    AccountEndpoint accountEndpoint,
    Object error, {
    required bool reachedX,
    required int sent,
  }) async {
    if (error is AccountGoneException) return;
    final timedOut = error is TimeoutException;
    // The request could not leave: no attempt is noted, but the account shows the error
    if (!reachedX && !timedOut) {
      _noteError(plan.chunk.hash, accountEndpoint, error, loginId: plan.account.id, sent: sent);
      return _replan();
    }
    final now = _now();
    // A 429 is not shown, nor noted: the refresh waits for the end of the window
    if (error is HttpException && error.statusCode == 429) return _replan();
    final hash = plan.chunk.hash;
    _times[hash] = (refreshedAt: _times[hash]?.refreshedAt, attemptedAt: now);
    _noteError(hash, accountEndpoint, error, loginId: plan.account.id, sent: sent);
    _replan();
    await cache.recordFailedAttempt(hash, now);
  }

  void _noteError(
    String hash,
    AccountEndpoint accountEndpoint,
    Object error, {
    required String loginId,
    required int sent,
  }) {
    // The error of a login the user replaced since would bring back a card just dropped
    if (_logins[accountEndpoint.account] != loginId) return;
    final failure = (
      error: error,
      hash: hash,
      account: accountEndpoint.account,
      endpoint: accountEndpoint.endpoint,
      sent: sent,
    );
    if (isChunkError(error)) {
      _chunkErrors[hash] = failure;
    } else {
      _accountErrors[accountEndpoint.account] = failure;
    }
    _publish();
  }

  /// Drops the error of an account once a request of the same type succeeds with it, of the refresh or of the user.
  void _onSuccess(RequestSucceeded success) {
    final failure = _accountErrors[success.accountEndpoint.account];
    if (failure == null || failure.endpoint != success.accountEndpoint.endpoint || success.sent <= failure.sent) return;
    _accountErrors.remove(success.accountEndpoint.account);
    _publish();
  }

  /// Sends the request of [failure] again, as a request of the user, with its account if it is still there.
  Future<void> retry(RefreshFailure failure) async {
    final account = accounts().firstWhereOrNull((saved) => accountKey(saved) == failure.account);
    final chunk = _chunksByHash[failure.hash];
    // One request per chunk at a time, of the refresh or of the user
    if (account == null || chunk == null || _chunksInFlight.contains(chunk.hash)) return;
    _chunksInFlight.add(chunk.hash);
    _retrying.add(chunk.hash);
    // A request of the refresh planned on this chunk would leave alongside
    _replan();
    _publish();
    var sent = fetch.lastSent;
    final accountEndpoint = AccountEndpoint(account: accountKey(account), endpoint: endpointOf(chunk));
    try {
      final page = await fetchChunkPage(
        chunk,
        null,
        send: (uri) => fetch.sendAs(account, uri, onSent: (number) => sent = number).then(checkStatusCode),
      );
      if (page.chains.isEmpty && page.error != null) throw page.error!;
      _lastSuccess[accountKey(account)] = _now();
      await _noteAnswer(chunk, page, _now());
    } on AccountGoneException {
      // Nothing to tell of a deleted account
    } catch (error) {
      // As for the refresh, a rate limit notes nothing: the card stays as it was
      if (error is RateLimitedException || (error is HttpException && error.statusCode == 429)) return;
      _times[chunk.hash] = (refreshedAt: _times[chunk.hash]?.refreshedAt, attemptedAt: _now());
      _noteError(chunk.hash, accountEndpoint, error, loginId: account.id, sent: sent);
      unawaited(cache.recordFailedAttempt(chunk.hash, _now()));
    } finally {
      _chunksInFlight.remove(chunk.hash);
      _retrying.remove(chunk.hash);
      _publish();
      _replan();
    }
  }

  void _publish() {
    final neverLoaded = _chunks.where((chunk) => _times[chunk.hash]?.refreshedAt == null).toList();
    update(
      BackgroundRefreshState(
        accountErrors: Map.of(_accountErrors),
        lastSuccess: Map.of(_lastSuccess),
        chunkErrors: Map.of(_chunkErrors),
        retrying: Set.of(_retrying),
        guestError: _guestError,
        neverLoaded: neverLoaded.map((chunk) => chunk.hash).toSet(),
        unloadable: neverLoaded.where((chunk) => !_canLoad(chunk)).map((chunk) => chunk.hash).toSet(),
        known: true,
      ),
    );
  }

  /// Whether an account can still load [chunk]: one X did not refuse on its endpoint.
  bool _canLoad(RefreshChunk chunk) => accounts().any(
    (account) => !fetch.status.isRefused(
      AccountEndpoint(account: accountKey(account), endpoint: chunk.endpoint),
      loginId: account.id,
    ),
  );

  DateTime _now() => fetch.now();
}

Map<String, String> _loginsOf(List<Account> accounts) => {
  for (final account in accounts) accountKey(account): account.id,
};

/// Whether [error] comes from the chunk rather than from the account, such as a list or a community deleted. An error
/// X writes in its answer may come from the account: X answers `ProductDisabled` to every search of a suspended one.
bool isChunkError(Object error) => error is NotFoundException;

/// Each chunk of [byFeed] by its hash, once.
Map<String, FeedChunk> chunksByHash(Map<String, List<FeedChunk>> byFeed) => {
  for (final chunk in byFeed.values.expand((chunks) => chunks)) chunk.hash: chunk,
};

/// The chunks of [byFeed] to refresh, each once with all the feeds made of it.
List<RefreshChunk> refreshChunksOf(Map<String, List<FeedChunk>> byFeed) {
  // The hash of a chunk is computed at each read
  final hashesByFeed = byFeed.map((feed, chunks) => MapEntry(feed, chunks.map((chunk) => chunk.hash).toSet()));
  return chunksByHash(byFeed).entries.map((entry) {
    final feeds = hashesByFeed.entries.where((feed) => feed.value.contains(entry.key)).map((feed) => feed.key);
    return RefreshChunk(entry.key, endpointOf(entry.value), feeds.toSet());
  }).toList();
}

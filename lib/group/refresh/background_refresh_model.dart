import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_triple/flutter_triple.dart' show Disposer;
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
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/subscriptions/refreshed_profiles.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

/// Keeps the first page of every chunk of the feeds up to date while the app is on screen.
class BackgroundRefreshModel {
  static final _log = Logger('BackgroundRefreshModel');

  final FeedCache cache;
  final RegulatedFetch fetch;
  final List<Account> Function() accounts;
  final Future<Map<String, List<FeedChunk>>> Function() feeds;
  final ShownFeedId shownFeed;
  final Set<String> Function() tabFeeds;
  final void Function(Iterable<UserWithExtra> authors) onAuthors;
  final Random random;

  final _catchUpBudget = CatchUpBudget();
  final Set<String> _chunksInFlight = {};
  final Set<String> _accountsInFlight = {};
  final List<StreamSubscription<void>> _subscriptions = [];
  Disposer? _stopObservingShownFeed;
  Map<String, FeedChunk> _chunksByHash = {};
  List<RefreshChunk> _chunks = [];
  Map<String, RefreshTimes> _times = {};
  Set<String> _catchUpChunks = {};
  bool _loaded = false;
  int _reloads = 0;
  bool _running = false;
  bool _stopped = false;
  // Set when a request could not reach X: no catch-up until X answers again
  bool _offline = false;
  Timer? _timer;

  BackgroundRefreshModel({
    required this.cache,
    required this.fetch,
    required this.accounts,
    required this.feeds,
    required this.shownFeed,
    required this.tabFeeds,
    required this.onAuthors,
    required this.random,
  });

  /// Follows the chunks of the feeds and the shown feed, and runs while [lifecycleState] says the app is on screen.
  Future<void> start(AppLifecycleState? lifecycleState) async {
    _subscriptions.add(FeedChunksChanged.changes.listen((_) => _reloadChunks()));
    _stopObservingShownFeed = shownFeed.observer(onState: (_) => _catchUp());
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
    running ? _catchUp() : _timer?.cancel();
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
    _catchUp();
  }

  /// Catches up the late chunks of the open feeds, along with those of the catch-ups still going on.
  void _catchUp() {
    if (!_loaded) return;
    final open = {?shownFeed.id, ...tabFeeds()};
    _catchUpChunks = {..._catchUpChunks, ...lateChunksOf(_chunks, _times, open, _now())};
    _replan();
  }

  void _replan() {
    _timer?.cancel();
    if (!_running || !_loaded) return;
    final plan = planNextRefresh(_state(), random);
    if (plan == null) return;
    final wait = plan.start.difference(_now());
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () => _wake(plan));
  }

  RefreshState _state() => RefreshState(
    chunks: _chunks,
    times: _times,
    chunksInFlight: _chunksInFlight,
    accountsInFlight: _accountsInFlight,
    shownFeed: shownFeed.id,
    tabFeeds: tabFeeds(),
    catchUpChunks: _offline ? const {} : _catchUpChunks,
    accounts: accounts(),
    endpointStatus: fetch.status,
    regulator: fetch.regulator,
    catchUpBudget: _catchUpBudget,
    now: _now(),
  );

  /// Sends the planned request, unless its account can no longer send or a request of the user took its turn.
  void _wake(PlannedRefresh plan) {
    final now = _now();
    final account = accounts().firstWhereOrNull((saved) => saved.id == plan.account.id);
    final accountEndpoint = AccountEndpoint(account: accountKey(plan.account), endpoint: plan.chunk.endpoint);
    final canSend =
        _running &&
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
    // A request that timed out stays in flight until X answers it, as Dart cannot cancel it
    request.whenComplete(() {
      _chunksInFlight.remove(chunk.hash);
      _accountsInFlight.remove(accountEndpoint.account);
      _replan();
    }).ignore();
    request
        .timeout(requestTimeout)
        .then(
          (page) => _onPage(plan, chunk, accountEndpoint, page),
          onError: (Object error) => _onFailure(plan, accountEndpoint, error, reachedX: reachedX),
        )
        .catchError(
          (Object error, StackTrace stackTrace) => _log.severe('Could not note an answer', error, stackTrace),
        );
  }

  Future<void> _onPage(PlannedRefresh plan, FeedChunk chunk, AccountEndpoint accountEndpoint, TweetStatus page) async {
    if (page.chains.isEmpty && page.error != null) {
      return _onFailure(plan, accountEndpoint, page.error!, reachedX: true);
    }
    final now = _now();
    _spend(plan, accountEndpoint, now);
    _answered(chunk.hash);
    _times[chunk.hash] = (refreshedAt: now, attemptedAt: now);
    _replan();
    onAuthors(authorsOf(page.chains));
    await cache.storeFirstPage(chunk.hash, page);
    await cache.recordRefreshed(chunk.hash, now, hasUnrelatedPosts: containsUnrelatedTweets(chunk, page));
  }

  Future<void> _onFailure(
    PlannedRefresh plan,
    AccountEndpoint accountEndpoint,
    Object error, {
    required bool reachedX,
  }) async {
    if (error is AccountGoneException) return;
    final timedOut = error is TimeoutException;
    // The request could not leave: nothing is noted, and the budget is kept
    if (!reachedX && !timedOut) {
      _offline = true;
      return _replan();
    }
    final now = _now();
    _spend(plan, accountEndpoint, now);
    // A 429 is not shown, nor noted: the refresh waits for the end of the window
    final rateLimited = error is HttpException && error.statusCode == 429;
    if (reachedX) _answered(plan.chunk.hash, rateLimited: rateLimited);
    if (rateLimited) return _replan();
    final hash = plan.chunk.hash;
    _times[hash] = (refreshedAt: _times[hash]?.refreshedAt, attemptedAt: now);
    _replan();
    await cache.recordFailedAttempt(hash, now);
  }

  /// Notes that X answered: catch-ups go on again, without the chunk unless X only said to wait.
  void _answered(String hash, {bool rateLimited = false}) {
    _offline = false;
    if (!rateLimited) _catchUpChunks = _catchUpChunks.difference({hash});
  }

  void _spend(PlannedRefresh plan, AccountEndpoint accountEndpoint, DateTime now) {
    if (plan.mode != RefreshMode.catchUp) return;
    _catchUpBudget.spend(accountEndpoint, fetch.status.limitOf(accountEndpoint, now), now);
  }

  DateTime _now() => fetch.now();
}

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

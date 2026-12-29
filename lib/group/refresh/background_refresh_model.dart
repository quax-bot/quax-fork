import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_triple/flutter_triple.dart';
import 'package:logging/logging.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/refresh/feed_refresher.dart';
import 'package:quax/network/refresh/refresh_errors.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/subscriptions/refreshed_profiles.dart';
import 'package:quax/utils/app_clock.dart';

/// Makes the refresher of a network.
typedef RefresherMaker = FeedRefresher Function(SocialNetwork network, FeedRefreshHost host);

/// Keeps the shown feed up to date: tells the refresher of each network when to look at its chunks, stores what they
/// get, and tells the screens what failed.
class BackgroundRefreshModel extends Store<BackgroundRefreshState> implements FeedRefreshHost {
  static final _log = Logger('BackgroundRefreshModel');

  final FeedCache cache;
  final Future<ChunksByFeed> Function() feeds;
  final ShownFeedId shownFeed;
  final void Function(Iterable<Author> authors) onAuthors;
  final DateTime Function() _clock;
  late final Map<SocialNetwork, FeedRefresher> _refreshers;

  @override
  final Map<String, Future<bool>> requests = {};

  @override
  final RefreshErrors errors = RefreshErrors();

  @override
  Map<String, RefreshTimes> times = {};

  final Set<String> _retrying = {};
  StreamSubscription<void>? _feedsChanged;
  Disposer? _stopObservingShownFeed;
  Map<String, FeedChunk> _chunksByHash = {};
  bool _loaded = false;
  int _reloads = 0;
  Future<void>? _reloading;
  bool _onScreen = false;

  BackgroundRefreshModel({
    required this.cache,
    required this.feeds,
    required this.shownFeed,
    required this.onAuthors,
    RefresherMaker refresherOf = _ownRefresher,
    this._clock = appTime,
  }) : super(const BackgroundRefreshState()) {
    _refreshers = {for (final network in networks) network: refresherOf(network, this)};
  }

  static FeedRefresher _ownRefresher(SocialNetwork network, FeedRefreshHost host) => network.refresherFor(host);

  @override
  bool get isRunning => _onScreen && _loaded;

  @override
  DateTime now() => _clock();

  @override
  String? get shownFeedId => shownFeed.id;

  /// How many accounts of the user the feeds load with.
  int get accountCount => _refreshers.values.fold(0, (count, refresher) => count + refresher.accountCount);

  /// Whether an account of the user loads some of [chunks].
  bool needsAccount(Iterable<FeedChunk> chunks) =>
      chunks.any((chunk) => _refreshers[chunk.network]?.needsAccount ?? false);

  /// Follows the chunks of the feeds and the shown feed, and runs while [lifecycleState] says the app is on screen.
  Future<void> start(AppLifecycleState? lifecycleState) async {
    _tellAll((refresher) => refresher.start());
    _feedsChanged = FeedChunksChanged.changes.listen((_) => _reloadChunks());
    // The shown feed changes while the screens build, when they cannot be told anything
    _stopObservingShownFeed = shownFeed.observer(onState: (_) => scheduleMicrotask(_onFeedShown));
    lifecycleChanged(lifecycleState);
    await _reloadChunks();
  }

  @override
  Future<void> destroy() async {
    _onScreen = false;
    _tellAll((refresher) => refresher.destroy());
    await _feedsChanged?.cancel();
    await _stopObservingShownFeed?.call();
    await super.destroy();
  }

  void _tellAll(void Function(FeedRefresher refresher) tell) => _refreshers.values.forEach(tell);

  /// Runs while the app is visible, even without the focus.
  void lifecycleChanged(AppLifecycleState? state) {
    final onScreen = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (onScreen == _onScreen) return;
    _onScreen = onScreen;
    if (!onScreen) return _tellAll((refresher) => refresher.appHidden());
    _tellAll((refresher) => refresher.appShown());
    _onFeedShown();
  }

  /// Notes that the user touched the screen.
  void userActive() => _tellAll((refresher) => refresher.userActive());

  Future<void> _reloadChunks() => _reloading = _readChunks();

  Future<void> _readChunks() async {
    final reload = ++_reloads;
    final ChunksByFeed byFeed;
    final Map<String, RefreshTimes> stored;
    try {
      byFeed = await feeds();
      stored = await cache.refreshTimes();
    } catch (error, stackTrace) {
      return _log.severe('Could not read the chunks of the feeds', error, stackTrace);
    }
    // A reload started later already holds newer chunks
    if (reload != _reloads) return;
    _chunksByHash = chunksByHash(byFeed);
    // The times known here may be newer than the ones written
    times = {...stored, ...times}..removeWhere((hash, _) => !_chunksByHash.containsKey(hash));
    errors.keepChunks(_chunksByHash.keys.toSet());
    for (final MapEntry(key: network, value: refresher) in _refreshers.entries) {
      refresher.feedsRead(byFeed.map((feed, chunks) => MapEntry(feed, _chunksOf(network, chunks))));
    }
    // An edit of the feed on screen waits for the next pull or the next opening
    if (_loaded) return publish();
    _loaded = true;
    _onFeedShown();
  }

  List<FeedChunk> _chunksOf(SocialNetwork network, Iterable<FeedChunk> chunks) =>
      chunks.where((chunk) => chunk.network == network).toList();

  void _onFeedShown() {
    if (!_loaded) return;
    if (_onScreen) _tellAll((refresher) => refresher.feedShown());
    publish();
  }

  /// Refreshes the feed made of [hashes] on a pull of the user, on all its networks. Returns once the posts are in the
  /// cache, telling whether something answered.
  Future<bool> refreshFeed(Set<String> hashes) async {
    // The feed was just edited, or the app just started
    if (!hashes.every(_chunksByHash.containsKey)) await _latestReload();
    final pulled = hashes.map((hash) => _chunksByHash[hash]).nonNulls.toList();
    final answers = await Future.wait([
      for (final MapEntry(key: network, value: refresher) in _refreshers.entries)
        if (_chunksOf(network, pulled) case final chunks when chunks.isNotEmpty)
          refresher.pull({for (final chunk in chunks) chunk.hash: chunk}),
    ]);
    return answers.contains(true);
  }

  /// Waits for the chunks to be read, again if the feeds changed meanwhile.
  Future<void> _latestReload() async {
    for (Future<void>? awaited; awaited != _reloading;) {
      awaited = _reloading;
      await awaited;
    }
  }

  /// Sends the request of [failure] again, or drops its error when nothing is left to ask.
  Future<void> retry(RefreshFailure failure) async {
    final request = _refreshers.values.map((refresher) => refresher.retry(failure)).nonNulls.firstOrNull;
    if (request == null) {
      errors.remove(failure);
      return publish();
    }
    _retrying.add(failure.hash);
    publish();
    await request;
    _retrying.remove(failure.hash);
    publish();
  }

  @override
  Future<bool> run(FeedChunk chunk, Future<bool> Function() request) {
    final running = request();
    requests[chunk.hash] = running;
    return running.whenComplete(() {
      requests.remove(chunk.hash);
      publish();
    });
  }

  @override
  Future<void> noteAnswer(FeedChunk chunk, PostPage page) async {
    // In memory at once, then in the cache
    final answeredAt = now();
    times[chunk.hash] = (refreshedAt: answeredAt, attemptedAt: answeredAt);
    errors.chunkAnswered(chunk.hash);
    onAuthors(authorsOf(page.conversations));
    await cache.storeFirstPage(chunk.hash, page);
    await cache.recordRefreshed(chunk.hash, answeredAt, hasUnrelatedPosts: chunk.hasUnrelatedPosts(page));
  }

  @override
  void noteAttempt(FeedChunk chunk, Object error) {
    if (isRateLimit(error)) return;
    final attemptedAt = now();
    times[chunk.hash] = (refreshedAt: times[chunk.hash]?.refreshedAt, attemptedAt: attemptedAt);
    unawaited(cache.recordFailedAttempt(chunk.hash, attemptedAt));
  }

  @override
  void publish() {
    bool isToLoad(MapEntry<String, FeedChunk> chunk) =>
        times[chunk.key]?.refreshedAt == null && (_refreshers[chunk.value.network]?.canLoad(chunk.key) ?? false);
    update(
      BackgroundRefreshState(
        accountErrors: errors.byAccount,
        chunkErrors: errors.byChunk,
        retrying: Set.of(_retrying),
        missingAccount: _refreshers.values.map((refresher) => refresher.missingAccount).nonNulls.firstOrNull,
        toLoad: _loaded ? _chunksByHash.entries.where(isToLoad).map((chunk) => chunk.key).toSet() : null,
      ),
    );
  }
}

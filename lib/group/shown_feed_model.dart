import 'dart:async';

import 'package:flutter_triple/flutter_triple.dart';
import 'package:http/http.dart' as http;
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunk_page.dart';
import 'package:quax/group/shown_feed.dart';
import 'package:quax/subscriptions/refreshed_profiles.dart';
import 'package:quax/user.dart';

/// What a view of a feed shows: its list, and the loading or the error at the bottom of the list.
class ShownFeedView {
  final ShownFeed feed;
  final bool loadingMore;
  final Object? bottomError;

  const ShownFeedView(this.feed, {this.loadingMore = false, this.bottomError});
}

/// The list of one view of a feed: built from the cache, rebuilt on demand, and going down page by page.
class ShownFeedModel extends Store<ShownFeedView> {
  final FeedCache cache;
  final void Function(Iterable<UserWithExtra> authors) onAuthors;

  /// Sends a request of the user, for the next pages X has to answer. Null for the client of the app.
  final Future<http.Response> Function(Uri uri)? send;

  Map<String, FeedChunk> _chunks;
  StreamSubscription<ChunkStored>? _storedSubscription;

  /// The writes told during each read of the cache, applied once the list is built from it.
  final Set<List<ChunkStored>> _toldDuringReads = {};
  int _rebuilds = 0;
  bool _destroyed = false;

  ShownFeedModel({required this.cache, required List<FeedChunk> chunks, required this.onAuthors, this.send})
    : _chunks = {for (final chunk in chunks) chunk.hash: chunk},
      super(ShownFeedView(ShownFeed(hashes: chunks.map((chunk) => chunk.hash).toSet())));

  ShownFeed get feed => state.feed;

  /// Builds the list from the cache, without any request, then follows the writes to the cache.
  Future<void> open() async {
    _storedSubscription = cache.stored.listen(_onStored);
    await rebuild();
  }

  /// Builds the list again from the cache, with no request.
  Future<void> rebuild() async {
    final ticket = ++_rebuilds;
    final told = <ChunkStored>[];
    _toldDuringReads.add(told);
    try {
      final cached = await cache.cachedPagesByChunk(feed.hashes);
      // Only the latest rebuild shows, the one started after the others
      if (_destroyed || ticket != _rebuilds) return;
      final built = told.fold(feed.rebuild(cached), (built, event) => built.onChunkStored(event));
      // A new list drops the error at the bottom of the old one
      update(ShownFeedView(built, loadingMore: state.loadingMore));
    } finally {
      _toldDuringReads.remove(told);
    }
    // A write told during the read may have missed it: an empty list tries again
    if (told.any((event) => _fills(event))) unawaited(rebuild());
  }

  /// Follows the chunks the feed is made of now, without removing a post from the list.
  void withChunks(List<FeedChunk> chunks) {
    _chunks = {for (final chunk in chunks) chunk.hash: chunk};
    _showFeed(feed.withChunks(_chunks.keys.toSet()));
  }

  /// Loads next pages until one shows a post, or no chunk has pages left.
  Future<void> loadMore() async {
    if (state.loadingMore || !feed.hasMore) return;
    update(ShownFeedView(feed, loadingMore: true));
    final shownBefore = feed.shown.length;
    Object? error;
    try {
      // A page that only brings held posts does not end the loading
      while (!_destroyed && feed.hasMore && feed.shown.length == shownBefore) {
        await _loadNextPage();
      }
    } catch (failure) {
      error = failure;
    }
    if (!_destroyed) update(ShownFeedView(feed, bottomError: error));
  }

  Future<void> _loadNextPage() async {
    final askedAt = feed.generation;
    final hash = feed.nextPageChunk!;
    final page = await _nextPage(_chunks[hash]!, feed.positions[hash]!.cursor!);
    if (!_destroyed) _showFeed(feed.applyNextPage(hash, page, askedAt: askedAt));
  }

  /// The page after [cursor] of [chunk]: from the cache when it holds it, otherwise from X, then stored.
  Future<TweetStatus> _nextPage(FeedChunk chunk, String cursor) async {
    final cached = await cache.cachedPageAfter(chunk.hash, cursor);
    if (cached != null) return TweetStatus(chains: cached.chains, cursorBottom: cached.cursor, cursorTop: null);
    final page = await fetchChunkPage(chunk, cursor, send: send);
    await cache.storeNextPage(chunk.hash, cursor, page);
    onAuthors(authorsOf(page.chains));
    return page;
  }

  void _onStored(ChunkStored event) {
    if (_toldDuringReads.isNotEmpty) {
      for (final told in _toldDuringReads) {
        told.add(event);
      }
      return;
    }
    _showFeed(feed.onChunkStored(event));
    if (_fills(event)) unawaited(rebuild());
  }

  /// Whether [event] brings posts to an empty list, which then fills itself.
  bool _fills(ChunkStored event) => feed.shown.isEmpty && feed.hashes.contains(event.hash) && event.addedIds.isNotEmpty;

  /// Shows [next], keeping the loading or the error at the bottom of the list.
  void _showFeed(ShownFeed next) =>
      update(ShownFeedView(next, loadingMore: state.loadingMore, bottomError: state.bottomError));

  @override
  Future<void> destroy() async {
    _destroyed = true;
    await _storedSubscription?.cancel();
    await super.destroy();
  }
}

/// Keeps the list of each view of a feed for the session, so that coming back to a tab finds it as it was.
class ShownFeedRegistry {
  final Map<String, ShownFeedModel> _models = {};

  /// The model of the view [key], made by [create] the first time.
  ShownFeedModel modelOf(String key, ShownFeedModel Function() create) => _models.putIfAbsent(key, () {
    final model = create();
    unawaited(model.open());
    return model;
  });
}

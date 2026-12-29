import 'dart:async';

import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/refresh/feed_refresher.dart';
import 'package:quax/network/refresh/refresh_errors.dart';

/// Refreshes all of a feed at once, when it opens late and on a pull. For the networks read without an account, which
/// has nothing to lose by asking often.
class DirectRefresher extends FeedRefresher {
  ChunksByFeed _feeds = const {};
  Map<String, FeedChunk> _chunks = const {};

  DirectRefresher(super.host);

  @override
  void feedsRead(ChunksByFeed feeds) {
    _feeds = feeds;
    _chunks = chunksByHash(feeds);
  }

  @override
  void feedShown() {
    final shown = _feeds[host.shownFeedId] ?? const [];
    for (final MapEntry(key: hash, value: chunk) in {for (final chunk in shown) chunk.hash: chunk}.entries) {
      if (!host.requests.containsKey(hash) && isLate(host.times[hash], host.now())) unawaited(_load(chunk));
    }
  }

  @override
  Future<bool> pull(Map<String, FeedChunk> chunks) async => (await Future.wait([
    for (final MapEntry(key: hash, value: chunk) in chunks.entries) host.requests[hash] ?? _load(chunk),
  ])).contains(true);

  @override
  Future<bool>? retry(RefreshFailure failure) => switch (_chunks[failure.hash]) {
    final chunk? => host.requests[failure.hash] ?? _load(chunk),
    null => null,
  };

  Future<bool> _load(FeedChunk chunk) => host.run(chunk, () async {
    try {
      await host.noteAnswer(chunk, (await chunk.load(null)).orThrow());
      return true;
    } catch (error) {
      host
        ..noteAttempt(chunk, error)
        ..errors.add((error: error, hash: chunk.hash, sentOn: null, sent: 0));
      return false;
    }
  });
}

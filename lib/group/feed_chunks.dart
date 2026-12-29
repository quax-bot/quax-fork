import 'package:quax/database/entities.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/utils/iterables.dart';

/// Splits a feed into chunks. The oldest subscriptions come first, so a new one only changes the last chunk.
List<FeedChunk> feedChunksOf(SubscriptionGroupGet group) {
  final byNetwork = group.feedSubscriptions
      .sorted((a, b) => a.createdAt.compareTo(b.createdAt))
      .groupBy(networkOfSubscription);
  final options = (includeReplies: group.includeReplies, includeReposts: group.includeRetweets);
  return [for (final network in networks) ...network.chunksOf(byNetwork[network] ?? const [], options)];
}

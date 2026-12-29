import 'package:quax/database/entities.dart';
import 'package:quax/network/social_network.dart';

/// The longest query X reads for one search.
const maxQueryLength = 512;

/// How X looks [subscription] up in a search query.
String _termOf(SearchableSubscription subscription) => switch (subscription) {
  UserSubscription(:final screenName) => 'from:$screenName',
  SearchSubscription(:final id) => '($id)',
};

String _feedSearchQuery(List<SearchableSubscription> subscriptions, FeedOptions options) {
  final subscriptionsQuery = subscriptions.map(_termOf).join(' OR ');

  return [
    if (subscriptionsQuery.isNotEmpty) '($subscriptionsQuery)',
    ..._filterTerms(options),
  ].join(' ');
}

/// The terms that keep or leave out the replies and reposts, as the feed asks.
List<String> _filterTerms(FeedOptions options) => [
  if (!options.includeReplies) '-filter:replies',
  options.includeReposts ? 'include:nativeretweets' : '-filter:retweets',
];

/// The search of the posts of a list, with the filters of the feed.
String buildListSearchQuery(String listId, FeedOptions options) =>
    ['list:$listId', ..._filterTerms(options)].join(' ');

/// Builds the X search query used to load one chunk of a feed or group.
String buildFeedSearchQuery(List<SearchableSubscription> subscriptions, FeedOptions options) {
  final query = _feedSearchQuery(subscriptions, options);

  assert(subscriptions.length <= 1 || query.length <= maxQueryLength,
      'A chunk of several subscriptions should be packed to fit one query');

  return query;
}

/// Splits [subscriptions] into the fewest chunks whose queries each fit [maxQueryLength].
/// Walks the given order, so appending a subscription only disturbs the last chunk. A subscription
/// too long to fit a query on its own gets a chunk of its own and is left to fail against X, rather
/// than being silently dropped or truncated.
List<List<SearchableSubscription>> packFeedChunks(List<SearchableSubscription> subscriptions, FeedOptions options) {
  int queryLengthOf(List<SearchableSubscription> chunk) =>
      _feedSearchQuery(chunk, options).length;

  final chunks = <List<SearchableSubscription>>[];
  for (final subscription in subscriptions) {
    if (chunks.isNotEmpty && queryLengthOf([...chunks.last, subscription]) <= maxQueryLength) {
      chunks.last.add(subscription);
    } else {
      chunks.add([subscription]);
    }
  }

  return chunks;
}

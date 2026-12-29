import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/utils/json.dart';

/// The trends of Bluesky. The posts of each one are in a feed of its own, as a search of its name finds few.
List<Trend> parseBlueskyTrends(Json body) => jsonObjects(body['trends']).map(_parseTrend).nonNulls.toList();

Trend? _parseTrend(Json trend) {
  final name = trend['displayName'] as String?;
  final feedUri = blueskyFeedUriOf(trend['link'] as String? ?? '');
  if (name == null || feedUri == null) return null;
  return Trend(
    name: name,
    postCount: trend['postCount'] as int?,
    target: TrendFeed(() => (cursor) => Bluesky.getFeed(feedUri, cursor: cursor)),
  );
}

/// The id of the feed whose page is /profile/did:plc:…/feed/….
String? blueskyFeedUriOf(String link) => switch (Uri.tryParse(link)?.pathSegments) {
  ['profile', final did, 'feed', final key] => 'at://$did/app.bsky.feed.generator/$key',
  _ => null,
};

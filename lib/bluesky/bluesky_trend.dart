import 'package:quax/bluesky/bluesky_parser.dart';

/// A subject people talk about on Bluesky. Its posts are in a feed of their own, as a search of its name finds few.
class BlueskyTrend {
  final String name;
  final int? postCount;
  final String feedUri;

  const BlueskyTrend({required this.name, required this.postCount, required this.feedUri});
}

List<BlueskyTrend> parseBlueskyTrends(Json body) => jsonObjects(body['trends']).map(_parseTrend).nonNulls.toList();

BlueskyTrend? _parseTrend(Json trend) {
  final name = trend['displayName'] as String?;
  final feedUri = _feedUriOf(trend['link'] as String? ?? '');
  if (name == null || feedUri == null) return null;
  return BlueskyTrend(name: name, postCount: trend['postCount'] as int?, feedUri: feedUri);
}

/// The id of the feed whose page is /profile/did:plc:…/feed/….
String? _feedUriOf(String link) => switch (Uri.tryParse(link)?.pathSegments) {
  ['profile', final did, 'feed', final key] => 'at://$did/app.bsky.feed.generator/$key',
  _ => null,
};

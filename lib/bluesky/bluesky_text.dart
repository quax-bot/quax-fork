import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/network/network_json.dart';

/// Turns the facets of a Bluesky post into the entities X uses for the same links and mentions.
Entities blueskyEntities(String text, dynamic facets) {
  final bytes = utf8.encode(text);
  final entities = jsonObjects(facets).map((facet) => _entityOf(bytes, facet)).nonNulls.toList();
  return Entities()
    ..urls = entities.whereType<Url>().toList()
    ..userMentions = entities.whereType<UserMention>().toList();
}

Object? _entityOf(Uint8List bytes, Json facet) {
  final start = facet['index']?['byteStart'] as int?;
  final end = facet['index']?['byteEnd'] as int?;
  final feature = jsonObjects(facet['features']).firstOrNull;
  if (start == null || end == null || start < 0 || start >= end || end > bytes.length || feature == null) return null;

  // Bluesky counts in UTF-8 bytes, and X in code points
  String decode(int from, int to) => utf8.decode(bytes.sublist(from, to), allowMalformed: true);
  final shown = decode(start, end);
  final before = decode(0, start).runes.length;
  final indices = [before, before + shown.runes.length];

  return switch (feature[r'$type']) {
    'app.bsky.richtext.facet#link' => linkEntity(shown, feature['uri'] as String?, indices),
    // Not a hashtag entity, which would open the search of X
    'app.bsky.richtext.facet#tag' => linkEntity(
      shown,
      Uri.https('bsky.app', '/hashtag/${feature['tag'] ?? ''}').toString(),
      indices,
    ),
    'app.bsky.richtext.facet#mention' =>
      UserMention()
        ..idStr = feature['did'] as String?
        ..screenName = shown.replaceFirst('@', '')
        ..indices = indices,
    _ => null,
  };
}

final _webLink = RegExp(r'https?://[^\s<>"]*[^\s<>".,;:!?)\]]');

/// Bluesky sends the description of an account as plain text, so its links are looked for here.
UserEntities blueskyDescriptionEntities(String description) {
  int runesUntil(int offset) => description.substring(0, offset).runes.length;
  final links = _webLink
      .allMatches(description)
      .map((match) => linkEntity(match[0]!, match[0], [runesUntil(match.start), runesUntil(match.end)]))
      .toList();
  return UserEntities()..description = (UserEntityUrl()..urls = links);
}

/// The first link of a profile, as X only has one. Older profiles hold it as `website`.
Url? blueskyProfileLink(Json user) {
  final url = jsonObjects(user['links']).firstOrNull?['url'] as String? ?? user['website'] as String?;
  if (url == null || url.isEmpty) return null;
  final shown = url.replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/$'), '');
  return linkEntity(shown, url, const []);
}

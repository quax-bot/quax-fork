import 'dart:convert';
import 'dart:typed_data';

import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// Reads the text of a Bluesky post, whose links, mentions and hashtags are in its [facets].
PostText blueskyText(String text, dynamic facets) {
  final bytes = utf8.encode(text);
  return cutText(text, jsonObjects(facets).map((facet) => _rangeOf(bytes, facet)).nonNulls);
}

TextRange? _rangeOf(Uint8List bytes, Json facet) {
  final start = facet['index']?['byteStart'] as int?;
  final end = facet['index']?['byteEnd'] as int?;
  final feature = jsonObjects(facet['features']).firstOrNull;
  if (start == null || end == null || start < 0 || start >= end || end > bytes.length || feature == null) return null;

  // Bluesky counts in UTF-8 bytes
  String decode(int from, int to) => utf8.decode(bytes.sublist(from, to), allowMalformed: true);
  final shown = decode(start, end);
  final part = _partOf(shown, feature);
  if (part == null) return null;
  final before = decode(0, start).runes.length;
  return (start: before, end: before + shown.runes.length, part: part);
}

TextPart? _partOf(String shown, Json feature) => switch (feature) {
  {r'$type': 'app.bsky.richtext.facet#link', 'uri': final String url} => LinkPart(shown, url),
  {r'$type': 'app.bsky.richtext.facet#tag', 'tag': final String tag} => TagPart(tag),
  {r'$type': 'app.bsky.richtext.facet#mention', 'did': final String id} => MentionPart(
    shown.replaceFirst('@', ''),
    id: id,
  ),
  _ => null,
};

final _webLink = RegExp(r'https?://[^\s<>"]*[^\s<>".,;:!?)\]]');

/// Bluesky sends the description of an account as plain text, so its links are looked for here.
PostText blueskyBio(String description) =>
    PostText(splitText(description, _webLink, (match) => LinkPart(match[0]!, match[0]!)));

/// The first link of a profile. Older profiles hold it as `website`.
LinkPart? blueskyProfileLink(Json user) {
  final url = jsonObjects(user['links']).firstOrNull?['url'] as String? ?? user['website'] as String?;
  if (url == null || url.isEmpty) return null;
  return LinkPart(url.replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/$'), ''), url);
}

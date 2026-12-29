import 'package:html_unescape/html_unescape.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// Reads [text] with the [entities] X gives apart. X escapes the text of a post, but not the one of a long post, where
/// [isEscaped] is false.
PostText textOfX(String text, dynamic entities, {bool isEscaped = true}) =>
    cutText(text, _rangesOf(entities), plain: (part) => _withHandles(isEscaped ? _unescaper.convert(part) : part));

/// A link, as X shows it. Null when it leads nowhere.
LinkPart? linkOfX(Json link) {
  final target = link['expanded_url'] as String? ?? link['url'] as String?;
  return target == null ? null : LinkPart(link['display_url'] as String? ?? target, target);
}

final _unescaper = HtmlUnescape();

final _mentionOrHashtag = RegExp(r'(#|(?<=\W|^)@)(\w+)');

/// X leaves some mentions and hashtags out of its entities, such as those of a bio.
Iterable<TextPart> _withHandles(String text) => splitText(
  text,
  _mentionOrHashtag,
  (match) => match[1] == '#' ? TagPart(match[2]!) : MentionPart(match[2]!),
);

/// The link to the whole of a post cut short, which is already whole here.
final _linkToItself = RegExp(r'^https://(twitter|x)\.com/i/web/status/.');

Iterable<TextRange> _rangesOf(dynamic entities) => [
  // The media show under the text
  for (final media in jsonObjects(entities?['media'])) ?_range(media, null),
  for (final tag in jsonObjects(entities?['hashtags']))
    if (tag['text'] case final String text) ?_range(tag, TagPart(text)),
  for (final mention in jsonObjects(entities?['user_mentions']))
    if (mention['screen_name'] case final String handle)
      ?_range(mention, MentionPart(handle, id: mention['id_str'] as String?)),
  for (final link in jsonObjects(entities?['urls']))
    if (linkOfX(link) case final part?)
      ?_range(link, _linkToItself.hasMatch(part.url) ? PlainPart(part.text) : part),
];

TextRange? _range(Json entity, TextPart? part) => switch (entity['indices']) {
  [final int start, final int end, ...] => (start: start, end: end, part: part),
  _ => null,
};

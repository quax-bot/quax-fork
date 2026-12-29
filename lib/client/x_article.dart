import 'dart:convert';
import 'dart:math';

import 'package:quax/client/x_media.dart';
import 'package:quax/post/article.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// Reads an article. X leaves its content out of the timelines.
Article articleOfX(Json article) {
  final content = article['content_state'] as Json?;
  final entities = _entitiesOf(content?['entityMap'], jsonObjects(article['media_entities']));
  return Article(
    title: article['title'] as String? ?? '',
    preview: article['preview_text'] as String? ?? '',
    cover: articleMediaOfX(article['cover_media'] as Json?),
    blocks: jsonObjects(content?['blocks']).expand((block) => _blocksOf(block, entities)).toList(),
  );
}

/// Reads an article as QuaX saved it when it only knew X, without its content nor the size of its cover: most are 5:2.
Article savedArticleOfX(Json article) {
  final cover = article['coverMediaUrl'] as String?;
  return Article(
    title: article['title'] as String? ?? '',
    preview: article['previewText'] as String? ?? '',
    cover: cover == null ? null : Photo(cover, width: 5, height: 2),
  );
}

/// What an article refers to by a key: a link inside a text, or a block of its own.
sealed class _Entity {}

class _Link extends _Entity {
  final String url;

  _Link(String url) : url = url.startsWith(RegExp('https?://')) ? url : 'https://$url';
}

class _Block extends _Entity {
  final ArticleBlock block;

  _Block(this.block);
}

/// X sends them as a list, as an object that holds this list, or as the JSON of one of the two.
Map<int, _Entity> _entitiesOf(dynamic json, Iterable<Json> media) => switch (json is String ? jsonDecode(json) : json) {
  final Json object => _entitiesOf(object['entityMap'], media),
  _ => {
    for (final item in jsonObjects(json))
      ?int.tryParse('${item['key']}'): ?_entityOf(item['value'], media),
  },
};

_Entity? _entityOf(dynamic value, Iterable<Json> media) {
  final data = value is Json ? value['data'] : null;
  if (data is! Json) return null;
  return switch (value['type']) {
    'LINK' when data['url'] is String => _Link(data['url'] as String),
    'MARKDOWN' when data['markdown'] != null => _Block(_codeOf('${data['markdown']}')),
    'MEDIA' => _mediaBlockOf(data, media),
    'TWEET' when data['tweetId'] != null => _Block(EmbeddedPostBlock('${data['tweetId']}')),
    'DIVIDER' => _Block(const DividerBlock()),
    _ => null,
  };
}

_Block? _mediaBlockOf(Json data, Iterable<Json> media) {
  final byId = {for (final item in media) item['media_id']: item};
  final shown = jsonObjects(data['mediaItems']).map((item) => articleMediaOfX(byId[item['mediaId']])).nonNulls.toList();
  return shown.isEmpty ? null : _Block(MediaBlock(shown, caption: data['caption'] as String?));
}

final _fencedCode = RegExp(r'^```([^\n]*)\n(.*?)(?:```)?$', dotAll: true);

CodeBlock _codeOf(String markdown) {
  final code = markdown.trim();
  final fenced = _fencedCode.firstMatch(code);
  return fenced == null ? CodeBlock(code) : CodeBlock(fenced[2]!.trimRight(), language: fenced[1]!.trim());
}

/// A block of X: its text, then what it refers to. An atomic one only holds the latter.
Iterable<ArticleBlock> _blocksOf(Json block, Map<int, _Entity> entities) => [
  if (block['type'] != 'atomic') TextBlock(_textOf(block, entities), _kindOf(block['type'])),
  for (final range in jsonObjects(block['entityRanges']))
    if (entities[range['key']] case _Block(:final block)) block,
];

TextBlockKind _kindOf(dynamic type) => switch (type) {
  'unordered-list-item' => TextBlockKind.bulletItem,
  'ordered-list-item' => TextBlockKind.numberedItem,
  'blockquote' => TextBlockKind.quote,
  'header-one' => TextBlockKind.largeHeader,
  'header-two' => TextBlockKind.mediumHeader,
  'header-three' => TextBlockKind.smallHeader,
  _ => TextBlockKind.paragraph,
};

/// Cuts the text of [block] wherever a style, a link or a mention starts or ends.
PostText _textOf(Json block, Map<int, _Entity> entities) {
  final text = (block['text'] as String? ?? '').runes.toList();
  final styles = _markersOf<String>(block['inlineStyleRanges'], 'style');
  final keys = _markersOf<int>(block['entityRanges'], 'key');
  final urls = _markersOf<String>(block['data']?['urls'], 'text');
  final mentions = _markersOf<String>(block['data']?['mentions'], 'text');
  final edges = [...styles, ...keys, ...urls, ...mentions].expand((marker) => [marker.start, marker.end]).toList();

  final parts = <TextPart>[];
  for (var start = 0; start < text.length;) {
    final end = edges.where((edge) => edge > start).fold(text.length, min);
    final link = keys.at(start).map((key) => entities[key]).whereType<_Link>().firstOrNull;
    parts.add(
      _partOf(
        String.fromCharCodes(text, start, end),
        url: link?.url ?? urls.at(start).map((url) => _Link(url).url).firstOrNull,
        handle: mentions.at(start).firstOrNull,
        emphasis: styles.at(start).map(_emphasisOf).nonNulls.toSet(),
      ),
    );
    start = end;
  }
  return PostText(parts);
}

TextPart _partOf(String text, {String? url, String? handle, required Set<TextEmphasis> emphasis}) => switch ((
  url,
  handle,
)) {
  (final url?, _) => LinkPart(text, url, emphasis: emphasis),
  (_, final handle?) => MentionPart(handle, emphasis: emphasis),
  _ => PlainPart(text, emphasis: emphasis),
};

TextEmphasis? _emphasisOf(String style) => TextEmphasis.values.asNameMap()[style.toLowerCase()];

/// A range of a text in code points, and what X says of it.
typedef _Marker<T> = ({int start, int end, T value});

extension<T> on List<_Marker<T>> {
  Iterable<T> at(int position) =>
      where((marker) => position >= marker.start && position < marker.end).map((marker) => marker.value);
}

/// Styles and entities have an offset and a length, links and mentions two indexes.
List<_Marker<T>> _markersOf<T>(dynamic ranges, String valueKey) => [
  for (final range in jsonObjects(ranges))
    if (range[valueKey] case final T value)
      if ((range['offset'] ?? range['fromIndex'] ?? 0) as int case final start)
        (start: start, end: (range['toIndex'] ?? start + (range['length'] as int? ?? 0)) as int, value: value),
];

import 'package:quax/post/media.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// A long text with a title. It has no block until it is opened, when its network sends them apart.
class Article {
  final String title;
  final String preview;
  final Media? cover;
  final List<ArticleBlock> blocks;

  /// Every photo and video, to go through them full screen.
  late final List<Media> media = [?cover, ...blocks.whereType<MediaBlock>().expand((block) => block.media)];

  late final List<String> embeddedPosts = blocks.whereType<EmbeddedPostBlock>().map((block) => block.id).toList();

  Article({required this.title, this.preview = '', this.cover, this.blocks = const []});

  factory Article.fromJson(Json json) => Article(
    title: json['title'] as String? ?? '',
    preview: json['preview'] as String? ?? '',
    cover: Media.fromJson(json['cover']),
    blocks: jsonObjects(json['blocks']).map(ArticleBlock.fromJson).nonNulls.toList(),
  );

  Json toJson() => withoutNulls({
    'title': title,
    'preview': preview,
    'cover': cover?.toJson(),
    'blocks': blocks.map((block) => block.toJson()).toList(),
  });
}

sealed class ArticleBlock {
  const ArticleBlock();

  Json toJson();

  static ArticleBlock? fromJson(Json json) => switch (json) {
    {'text': final List<dynamic> text} => TextBlock(
      PostText.fromJson(text),
      TextBlockKind.values.asNameMap()[json['kind']] ?? TextBlockKind.paragraph,
    ),
    {'media': final List<dynamic> media} => MediaBlock(
      Media.listFromJson(media),
      caption: json['caption'] as String?,
    ),
    {'post': final String id} => EmbeddedPostBlock(id),
    {'code': final String code} => CodeBlock(code, language: json['language'] as String? ?? ''),
    {'divider': true} => const DividerBlock(),
    _ => null,
  };
}

enum TextBlockKind { paragraph, largeHeader, mediumHeader, smallHeader, bulletItem, numberedItem, quote }

class TextBlock extends ArticleBlock {
  final PostText text;
  final TextBlockKind kind;

  const TextBlock(this.text, [this.kind = TextBlockKind.paragraph]);

  @override
  Json toJson() => {'text': text.toJson(), 'kind': kind.name};
}

/// Photos and videos shown together.
class MediaBlock extends ArticleBlock {
  final List<Media> media;
  final String? caption;

  const MediaBlock(this.media, {this.caption});

  @override
  Json toJson() => withoutNulls({'media': media.map((item) => item.toJson()).toList(), 'caption': caption});
}

/// A post shown inside an article, loaded with it.
class EmbeddedPostBlock extends ArticleBlock {
  final String id;

  const EmbeddedPostBlock(this.id);

  @override
  Json toJson() => {'post': id};
}

class CodeBlock extends ArticleBlock {
  final String code;
  final String language;

  const CodeBlock(this.code, {this.language = ''});

  @override
  Json toJson() => {'code': code, 'language': language};
}

class DividerBlock extends ArticleBlock {
  const DividerBlock();

  @override
  Json toJson() => {'divider': true};
}

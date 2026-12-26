import 'package:dart_twitter_api/twitter_api.dart' show Media;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/article/article_parser.dart';
import 'package:quax/article/embedded_posts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/tweet/_card_frame.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/ui/kept_alive.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/ui/sized_image.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/urls.dart';
import 'package:skeletonizer/skeletonizer.dart';

class Article {
  final String title;
  final String previewText;
  final List<ArticleTextBlock> textParts;
  final Map<int, EntityValue> entities;
  final Media? cover;

  late final _inReadingOrder = [
    for (final part in textParts)
      for (final range in part.entityRanges) ?entities[range['key']],
  ];

  /// Every photo and video, to go through them full screen.
  late final List<Media> media = [?cover, ..._inReadingOrder.whereType<ArticleMediaEntity>().expand((entity) => entity.media)];

  late final List<String> embeddedPostIds = _inReadingOrder
      .whereType<TweetEntity>()
      .map((entity) => entity.id)
      .toList();

  Article(this.title, this.previewText, this.textParts, this.entities, this.cover);

  Map<String, dynamic> toJson() => {'title': title, 'previewText': previewText, 'coverMediaUrl': cover?.mediaUrlHttps};

  factory Article.fromJson(Map<String, dynamic> e) => Article(
    e['title'] as String? ?? '',
    e['previewText'] as String? ?? '',
    [],
    {},
    _coverOf(e['coverMediaUrl'] as String?),
  );

  factory Article.fromGraphqlJson(Map<String, dynamic> articleResult) {
    final content = articleResult['content_state'] as Map<String, dynamic>?;
    return Article(
      articleResult['title'] as String? ?? '',
      articleResult['preview_text'] as String? ?? '',
      (content?['blocks'] as List<dynamic>? ?? []).map((block) => blockToRichText(block)).toList(),
      EntityMapParser.parse(content?['entityMap'], articleResult['media_entities'] as List<dynamic>? ?? const []),
      _coverOf(articleResult['cover_media']?['media_info']?['original_img_url'] as String?),
    );
  }

  static Media? _coverOf(String? url) => url == null ? null : articleCover(url);
}

class ArticleWidget extends StatelessWidget {
  final Article article;
  final String username;
  final bool expand;
  final bool loading;
  final VoidCallback? onTap;
  final Widget? bottomBar;

  const ArticleWidget({
    super.key,
    required this.article,
    required this.username,
    required this.expand,
    this.loading = false,
    required this.onTap,
    this.bottomBar,
  });

  TextSpan _tapSpan(
    BuildContext context, {
    required String? text,
    required TextStyle? style,
    required VoidCallback onTap,
  }) => TextSpan(
    text: text,
    style: (style ?? const TextStyle()).merge(linkStyle(context)),
    recognizer: TapGestureRecognizer()..onTap = onTap,
  );

  TextSpan _linkSpan(BuildContext context, {required String? text, required TextStyle? style, required String url}) {
    if (!url.startsWith('https://') && !url.startsWith('http://')) {
      url = 'https://$url';
    }
    return _tapSpan(context, text: text, style: style, onTap: () => openUri(context, url));
  }

  TextSpan _mentionSpan(
    BuildContext context, {
    required String? text,
    required TextStyle? style,
    required String screenName,
  }) {
    return _tapSpan(
      context,
      text: text,
      style: style,
      onTap: () {
        Navigator.pushNamed(context, routeProfile, arguments: ProfileScreenArguments(null, screenName, null));
      },
    );
  }

  InlineSpan entityPlaceHolderReplace(BuildContext context, EntityPlaceHolderTextSpan placeHolder) {
    final key = placeHolder.entityKey;
    if (!article.entities.containsKey(key)) {
      return placeHolder;
    }

    final entity = article.entities[key];
    if (entity is LinkEntity) {
      return _linkSpan(context, text: placeHolder.text, style: placeHolder.style, url: entity.url);
    }
    return placeHolder;
  }

  InlineSpan replacePlaceHolders(BuildContext context, InlineSpan span) {
    if (span is TextSpan) {
      if (span is EntityPlaceHolderTextSpan) {
        return entityPlaceHolderReplace(context, span);
      }

      if (span is DataUrlTextSpan) {
        return _linkSpan(context, text: span.text, style: span.style, url: span.url);
      }

      if (span is DataMentionTextSpan) {
        return _mentionSpan(context, text: span.text, style: span.style, screenName: span.screenName);
      }

      if (span.children != null && span.children!.isNotEmpty) {
        final newChildren = span.children!.map((child) => replacePlaceHolders(context, child)).toList();
        return TextSpan(text: span.text, style: span.style, children: newChildren);
      }

      return span;
    }

    return span;
  }

  List<Widget> _blocks(BuildContext context) {
    var number = 0;
    bool isQuote(ArticleTextBlock part) => part.type == ArticleTextBlockType.blockquote;
    return article.textParts.splitBetween((part, next) => !isQuote(part) || !isQuote(next)).expand((parts) {
      final part = parts.first;
      if (isQuote(part)) {
        number = 0;
        return [_Quote(paragraphs: parts.map((part) => replacePlaceHolders(context, part.inlineSpan)).toList())];
      }
      number = part.type == ArticleTextBlockType.orderedListItem ? number + 1 : 0;
      return [
        if (part.type != ArticleTextBlockType.atomic)
          _TextBlock(type: part.type, number: number, text: replacePlaceHolders(context, part.inlineSpan)),
        for (final range in part.entityRanges) ?_entity(context, article.entities[range['key']]),
      ];
    }).toList();
  }

  /// Null for an entity that is part of the text.
  Widget? _entity(BuildContext context, EntityValue? entity) {
    final child = switch (entity) {
      null || LinkEntity() => null,
      ArticleMediaEntity(:final media, :final caption) => _ArticleMedia(
        media: media,
        caption: caption,
        username: username,
        fullScreenMedia: article.media,
      ),
      TweetEntity(:final id) => EmbeddedPost(id),
      MarkdownEntity() => entity.toWidget(context),
      DividerEntity() => const Divider(height: 1),
    };
    if (child == null) return null;
    return Padding(
      // An embedded post has its own margin above
      padding: EdgeInsets.only(top: entity is TweetEntity ? 0 : 10, bottom: 10),
      child: SelectionContainer.disabled(child: child),
    );
  }

  Widget _buildCollapsed(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AttachmentBlock(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (article.cover case final cover?)
            AspectRatio(aspectRatio: 5 / 2, child: SizedImage('${cover.mediaUrlHttps}:medium')),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  article.title,
                  style: const TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w700),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (article.previewText.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    article.previewText,
                    style: TextStyle(fontSize: 14, height: 1.35, color: colorScheme.onSurfaceVariant),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!expand) return _buildCollapsed(context);

    return KeptAlive(
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (article.cover case final cover?)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _ArticleMedia(media: [cover], username: username, fullScreenMedia: article.media),
              ),
            Text(
              article.title,
              style: const TextStyle(fontSize: 27, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -0.4),
            ),
            const SizedBox(height: 6),
            if (bottomBar != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: bottomBar),
            if (loading)
              const _ArticleTextSkeleton()
            else
              Provider(
                create: (_) => EmbeddedPostsStore(const {}, () => Twitter.getTweetsByIds(article.embeddedPostIds))..load(),
                dispose: (_, posts) => posts.destroy(),
                child: SelectionArea(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _blocks(context)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A paragraph, a heading or an item of a list.
class _TextBlock extends StatelessWidget {
  final ArticleTextBlockType type;

  /// The place of the item in a numbered list.
  final int number;
  final InlineSpan text;

  const _TextBlock({required this.type, required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    final content = Text.rich(text);
    return switch (type) {
      ArticleTextBlockType.header => Padding(padding: const EdgeInsets.only(top: 22, bottom: 2), child: content),
      ArticleTextBlockType.unorderedListItem => _ListItem(marker: const _Bullet(), child: content),
      ArticleTextBlockType.orderedListItem => _ListItem(marker: _ItemNumber(number), child: content),
      _ => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: content),
    };
  }
}

class _ListItem extends StatelessWidget {
  final Widget marker;
  final Widget child;

  const _ListItem({required this.marker, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        marker,
        Expanded(child: child),
      ],
    ),
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet();

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: MediaQuery.textScalerOf(context).scale(articleTextStyle.fontSize!) * articleTextStyle.height!,
    alignment: AlignmentDirectional.centerStart,
    child: Icon(Icons.circle, size: 6, color: Theme.of(context).colorScheme.onSurface),
  );
}

class _ItemNumber extends StatelessWidget {
  final int number;

  const _ItemNumber(this.number);

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: 26),
    child: Text('$number.', style: articleTextStyle.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  );
}

class _Quote extends StatelessWidget {
  final List<InlineSpan> paragraphs;

  const _Quote({required this.paragraphs});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(color: colors.outline, borderRadius: BorderRadius.circular(3)),
            ),
            Expanded(
              child: DefaultTextStyle.merge(
                style: TextStyle(color: colors.onSurfaceVariant),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [for (final paragraph in paragraphs) Text.rich(paragraph)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArticleMedia extends StatelessWidget {
  final List<Media> media;
  final String? caption;
  final String username;
  final List<Media> fullScreenMedia;

  const _ArticleMedia({required this.media, this.caption, required this.username, required this.fullScreenMedia});

  @override
  Widget build(BuildContext context) {
    final caption = this.caption;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        TweetMedia(
          sensitive: false,
          media: media,
          username: username,
          margin: EdgeInsets.zero,
          fullScreenMedia: fullScreenMedia,
        ),
        if (caption != null && caption.isNotEmpty)
          Text(
            caption,
            style: TextStyle(fontSize: 14, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

/// The text of an article, while it loads.
class _ArticleTextSkeleton extends StatelessWidget {
  const _ArticleTextSkeleton();

  @override
  Widget build(BuildContext context) => LoadingSkeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final length in const [220, 160, 260, 120])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(BoneMock.chars(length), style: articleTextStyle),
          ),
      ],
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:quax/article/block_selection_area.dart';
import 'package:quax/article/embedded_posts.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/article.dart';
import 'package:quax/post/media.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/ui/kept_alive.dart';
import 'package:quax/ui/post_text_spans.dart';
import 'package:quax/ui/sized_image.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/utils/clipboard.dart';
import 'package:quax/utils/image_urls.dart';
import 'package:quax/utils/iterables.dart';
import 'package:skeletonizer/skeletonizer.dart';

class ArticleWidget extends StatelessWidget {
  final Article article;

  /// Where the accounts and the posts it refers to are.
  final SocialNetwork? network;
  final String username;
  final bool expand;
  final bool loading;
  final VoidCallback? onTap;
  final Widget? bottomBar;

  const ArticleWidget({
    super.key,
    required this.article,
    required this.network,
    required this.username,
    required this.expand,
    this.loading = false,
    required this.onTap,
    this.bottomBar,
  });

  /// The blocks, where the items of a list are numbered and the quotes that follow each other make one.
  List<Widget> _blocks() => article.blocks.splitBetween((block, next) => !_continues(block, next)).expand(_run).toList();

  bool _continues(ArticleBlock block, ArticleBlock next) =>
      block is TextBlock && next is TextBlock && block.kind == next.kind;

  /// The [blocks] of the same kind that follow each other, such as the items of a list.
  Iterable<Widget> _run(List<ArticleBlock> blocks) {
    final texts = blocks.whereType<TextBlock>();
    if (texts.firstOrNull?.kind == TextBlockKind.quote) {
      return [_Quote(paragraphs: [for (final text in texts) _text(text)])];
    }
    return [
      for (final (index, block) in blocks.indexed)
        switch (block) {
          TextBlock(:final kind) => _TextBlock(kind: kind, number: index + 1, child: _text(block)),
          // An embedded post has its own margin above
          EmbeddedPostBlock(:final id) => _outOfText(EmbeddedPost(id), top: 0),
          MediaBlock(:final media, :final caption) => _outOfText(
            _ArticleMedia(media: media, caption: caption, username: username, fullScreenMedia: article.media),
          ),
          CodeBlock(:final language, :final code) => _outOfText(_CodeBlock(language: language, code: code)),
          DividerBlock() => _outOfText(const Divider(height: 1)),
        },
    ];
  }

  Widget _text(TextBlock block) => PostTextSpans(
    text: block.text,
    network: network,
    builder: (_, spans) => Text.rich(TextSpan(style: _styleOf(block.kind), children: spans)),
  );

  Widget _outOfText(Widget child, {double top = 10}) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 10),
    child: SelectionContainer.disabled(child: child),
  );

  String? get _coverPicture => switch (article.cover) {
    final Photo photo => photoUrl(photo, 'medium'),
    final cover => cover?.pictureUrl,
  };

  Widget _buildCollapsed(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AttachmentBlock(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_coverPicture case final picture?) AspectRatio(aspectRatio: 5 / 2, child: SizedImage(picture)),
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
                if (article.preview.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    article.preview,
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
              EmbeddedPosts(
                ids: article.embeddedPosts,
                load: (ids) async => await network?.postsById(ids) ?? const {},
                child: BlockSelectionArea(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _blocks()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// As large as the text of an opened post.
const _textStyle = TextStyle(fontSize: largePostTextSize, height: 1.6);

TextStyle _styleOf(TextBlockKind kind) => switch (kind) {
  TextBlockKind.largeHeader => _headerStyle(24),
  TextBlockKind.mediumHeader => _headerStyle(22),
  TextBlockKind.smallHeader => _headerStyle(20),
  _ => _textStyle,
};

TextStyle _headerStyle(double size) =>
    TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -0.2);

/// A paragraph, a heading or an item of a list.
class _TextBlock extends StatelessWidget {
  final TextBlockKind kind;

  /// The place of the item in its list.
  final int number;
  final Widget child;

  const _TextBlock({required this.kind, required this.number, required this.child});

  @override
  Widget build(BuildContext context) => switch (kind) {
    TextBlockKind.largeHeader || TextBlockKind.mediumHeader || TextBlockKind.smallHeader => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 2),
      child: child,
    ),
    TextBlockKind.bulletItem => _ListItem(marker: const _Bullet(), child: child),
    TextBlockKind.numberedItem => _ListItem(marker: _ItemNumber(number), child: child),
    TextBlockKind.paragraph ||
    TextBlockKind.quote => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: child),
  };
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
        SelectionContainer.disabled(child: marker),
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
    height: MediaQuery.textScalerOf(context).scale(_textStyle.fontSize!) * _textStyle.height!,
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
    child: Text('$number.', style: _textStyle.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  );
}

class _Quote extends StatelessWidget {
  final List<Widget> paragraphs;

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
                  children: paragraphs,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  final String language;
  final String code;

  const _CodeBlock({required this.language, required this.code});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return AttachmentBlock(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(language, style: TextStyle(fontSize: 13, color: color)),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  color: color,
                  tooltip: MaterialLocalizations.of(context).copyButtonLabel,
                  onPressed: () => copyToClipboard(context, code, L10n.of(context).text_copied),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: SelectableText(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 14, height: 1.45)),
          ),
        ],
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
            child: Text(BoneMock.chars(length), style: _textStyle),
          ),
      ],
    ),
  );
}

import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:auto_direction/auto_direction.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/article/article_widget.dart';
import 'package:quax/community/community_screen.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/post/shown_text.dart';
import 'package:quax/profile/profile_arguments.dart';
import 'package:quax/saved/folder_picker.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/search/search_arguments.dart';
import 'package:quax/status_arguments.dart';
import 'package:quax/tweet/_expandable_tweet_text.dart';
import 'package:quax/tweet/_footer_button.dart';
import 'package:quax/tweet/_like_button.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/_more_actions_sheet.dart';
import 'package:quax/tweet/_post_author.dart';
import 'package:quax/tweet/_post_banners.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/attachments/post_attachment.dart';
import 'package:quax/tweet/tweet_action_display.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/unavailable_tweet.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:quax/ui/post_text_spans.dart';
import 'package:quax/utils/clipboard.dart';
import 'package:quax/utils/urls.dart';
import 'package:share_plus/share_plus.dart';

class TweetTile extends StatefulWidget {
  /// The account whose profile shows the post.
  final String? profileId;
  final Post tweet;
  final bool isPinned;
  final bool isQuotedTweet;

  // Whether to draw a connector line above/below the avatar, linking this tile to the
  // previous/next tweet of the same thread.
  final bool threadConnectTop;
  final bool threadConnectBottom;

  final bool tweetOpened;
  final bool large;
  final bool articleLoading;
  final int initialMediaIndex;

  const TweetTile(
      {super.key,
      this.profileId,
      required this.tweet,
      this.isPinned = false,
      this.tweetOpened = false,
      this.large = false,
      this.articleLoading = false,
      this.isQuotedTweet = false,
      this.threadConnectTop = false,
      this.threadConnectBottom = false,
      this.initialMediaIndex = 0});

  @override
  TweetTileState createState() => TweetTileState();
}

class TweetTileState extends State<TweetTile> {
  Post get tweet => widget.tweet;
  bool get isPinned => widget.isPinned;
  bool get isQuotedTweet => widget.isQuotedTweet;

  TranslationStatus _translationStatus = TranslationStatus.original;

  /// Kept in case the user swaps back and forth.
  PostText? _translation;

  final GlobalKey _globalKey = GlobalKey(); // needed for "share tweet as image"

  late int _mediaIndex = widget.initialMediaIndex;

  @override
  void didUpdateWidget(TweetTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A list can give this tile another tweet when it reuses it
    if (oldWidget.tweet.id != widget.tweet.id) {
      _translationStatus = TranslationStatus.original;
      _translation = null;
      _mediaIndex = widget.initialMediaIndex;
    }
  }

  Future<void> onClickTranslate(PostTranslator translate, Locale locale) async {
    if (_translation != null) return setState(() => _translationStatus = TranslationStatus.translated);

    setState(() => _translationStatus = TranslationStatus.translating);
    try {
      final translation = await translate(tweet, locale);
      if (!mounted) return;
      setState(() {
        _translation = translation;
        _translationStatus = TranslationStatus.translated;
      });
    } catch (error) {
      if (mounted) showTranslationError('$error');
    }
  }

  void showTranslationError(String message) {
    setState(() {
      _translationStatus = TranslationStatus.translationFailed;
    });

    showSnackBar(context, icon: '💥', message: message);
  }

  void onClickShowOriginal() => setState(() => _translationStatus = TranslationStatus.original);

  void onClickOpenTweet(Post post) => openStatus(context, StatusScreenArguments.of(post));

  /// Shows a one-time hint teaching the long-press-to-file gesture after the first save.
  void _maybeShowFolderHint(BuildContext context) {
    var prefs = PrefService.of(context, listen: false);
    if (prefs.get<bool>(optionSavedFolderHintShown) ?? false) {
      return;
    }

    prefs.set(optionSavedFolderHintShown, true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(L10n.of(context).long_press_folder_hint)));
  }

  /// Shows a one-time notice, on the very first like, that likes never leave the device.
  void _maybeShowLikeToast(BuildContext context) {
    var prefs = PrefService.of(context, listen: false);
    if (prefs.get<bool>(optionLikedFirstToastShown) ?? false) {
      return;
    }

    prefs.set(optionLikedFirstToastShown, true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(L10n.of(context).likes_stay_on_device_notice),
      duration: const Duration(seconds: 6),
    ));
  }

  Widget _footerButton(IconData icon, String name, {String? label, Color? color, VoidCallback? onPressed}) =>
      FooterButton(
        icon: Icon(icon, size: postActionIconSize, color: color, semanticLabel: name),
        label: label,
        color: color,
        onPressed: onPressed,
      );

  Widget _buildTranslateButton(_PostData data) {
    final l10n = L10n.of(context);
    Widget translate(Color color) => _footerButton(
      Icons.translate,
      l10n.translate,
      color: color,
      onPressed: () => _translate(data),
    );
    return switch (_translationStatus) {
      TranslationStatus.original => translate(buttonsColor(context)),
      TranslationStatus.translating => const FooterButton(
        icon: SizedBox.square(dimension: postActionIconSize, child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      TranslationStatus.translationFailed => translate(Theme.of(context).colorScheme.error),
      TranslationStatus.translated => _footerButton(
        Icons.translate,
        l10n.show_original,
        color: Theme.of(context).colorScheme.primary,
        onPressed: onClickShowOriginal,
      ),
    };
  }

  void _translate(_PostData data) {
    if (data.network?.translate case final translate?) onClickTranslate(translate, data.locale);
  }

  TweetActionsConfig get _actionsConfig =>
      parseTweetActions(PrefService.of(context).get<String>(optionTweetActions));

  /// Opens the actions left out of the bar.
  Widget? _buildMoreButton(_PostData data) {
    final actions = _actionsConfig.disabled.where(data.isAvailable).toList();
    if (actions.isEmpty) return null;
    return FooterButton(
      icon: Icon(Icons.more_horiz, size: 20, color: buttonsColor(context), semanticLabel: L10n.of(context).more),
      padding: const EdgeInsetsDirectional.only(start: 12, top: 2, bottom: 2),
      onPressed: () => _showMoreActions(data, actions),
    );
  }

  Widget _buildFooterBar(_PostData data) {
    final actions = _actionsConfig.enabled.where(data.isAvailable);

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
          // Shrinks the buttons rather than push the last ones off the screen
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: actions.map((a) => _buildFooterAction(a, data)).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooterAction(TweetAction action, _PostData data) {
    final color = buttonsColor(context);
    final icon = tweetActionIcon(action);
    final label = tweetActionLabel(context, action);

    return switch (action) {
      TweetAction.reply || TweetAction.retweet || TweetAction.views =>
        _footerButton(icon, label, label: data.count(action), color: color, onPressed: _actionCallback(action, data)),
      TweetAction.like => _buildLikeButton(data),
      TweetAction.bookmark => _buildBookmarkButton(data.tweet),
      TweetAction.translate => _buildTranslateButton(data),
      _ => _footerButton(icon, label, color: color, onPressed: _actionCallback(action, data)),
    };
  }

  VoidCallback? _actionCallback(TweetAction action, _PostData data) => switch (action) {
        TweetAction.reply => () => onClickOpenTweet(data.tweet),
        TweetAction.retweet => switch ((data.network, data.network?.search?.quotesOf(data.tweet))) {
          (final network?, final quotes?) => () => openSearch(
            context,
            SearchArguments(network, SearchTab.top, query: quotes),
          ),
          _ => null,
        },
        TweetAction.views => null,
        TweetAction.like => () => _toggleLike(data.tweet),
        TweetAction.bookmark => () => _toggleSave(data.tweet),
        TweetAction.share => () => _showShareSheet(data),
        TweetAction.translate => () => _translationStatus == TranslationStatus.translated
            ? onClickShowOriginal()
            : _translate(data),
        TweetAction.copyLink => () => copyToClipboard(context, data.link, L10n.of(context).link_copied),
        TweetAction.copyText => () => copyToClipboard(context, data.text, L10n.of(context).text_copied),
        TweetAction.download => () => _downloadCurrentMedia(data.tweet),
        TweetAction.downloadAll => () => downloadAllTweetMedia(context, data.tweet.media, data.tweet.author.handle),
      };

  /// Opens the community the post was posted in. Hidden in that community, where every post would show it.
  Widget? _communityBadge(String? communityId) {
    if (communityId == null) return null;
    final opened = ModalRoute.of(context)?.settings.arguments;
    if (opened is CommunityScreenArguments && opened.id == communityId) return null;

    return PostBanner(
      onTap: () => openCommunity(context, communityId),
      icon: Icons.groups,
      children: [TextSpan(text: L10n.of(context).community)],
    );
  }

  IconData _menuIcon(TweetAction action, Post tweet) => switch (action) {
        TweetAction.like when context.read<LikedTweetModel>().isLiked(tweet.id) => Icons.favorite,
        TweetAction.bookmark when context.read<SavedTweetModel>().isSaved(tweet.id) => Icons.bookmark,
        _ => tweetActionIcon(action),
      };

  void _showMoreActions(_PostData data, List<TweetAction> actions) {
    showMoreActionsSheet(
        context,
        actions
            .map((a) => MoreActionsEntry(
                icon: _menuIcon(a, data.tweet),
                label: tweetActionLabel(context, a),
                count: data.count(a),
                onTap: _actionCallback(a, data)))
            .toList());
  }

  Widget _buildLikeButton(_PostData data) {
    final likedModel = context.read<LikedTweetModel>();
    return ScopedBuilder<LikedTweetModel, List<LikedTweet>>(store: likedModel, onState: (context, _) {
      var isLiked = likedModel.isLiked(data.tweet.id);

      return LikeButton(
        isLiked: isLiked,
        label: data.count(TweetAction.like) ?? '',
        color: isLiked ? Theme.of(context).colorScheme.liked : buttonsColor(context),
        onPressed: () => _toggleLike(data.tweet),
      );
    });
  }

  Future<void> _toggleLike(Post tweet) async {
    final likedModel = context.read<LikedTweetModel>();
    final isLiked = likedModel.isLiked(tweet.id);
    if (isLiked) {
      await likedModel.unlikeTweet(tweet.id);
    } else {
      await likedModel.likeTweet(tweet);
    }
    if (!isLiked && mounted) {
      _maybeShowLikeToast(context);
    }
  }

  Widget _buildBookmarkButton(Post tweet) {
    final model = context.read<SavedTweetModel>();
    return ScopedBuilder<SavedTweetModel, List<SavedTweet>>(store: model, onState: (context, _) {
      var isSaved = model.isSaved(tweet.id);
      final button = _footerButton(
        isSaved ? Icons.bookmark : Icons.bookmark_border,
        isSaved ? L10n.of(context).remove_from_saved : L10n.of(context).save,
        color: isSaved ? Theme.of(context).colorScheme.primary : buttonsColor(context),
        onPressed: () => _toggleSave(tweet),
      );

      return MergeSemantics(
        child: GestureDetector(
          onLongPress: () => showSaveToFolderSheet(context, tweet),
          child: button,
        ),
      );
    });
  }

  Future<void> _toggleSave(Post tweet) async {
    final model = context.read<SavedTweetModel>();
    final isSaved = model.isSaved(tweet.id);
    if (isSaved) {
      await model.deleteSavedTweet(tweet.id);
    } else {
      await model.saveTweet(tweet);
    }
    if (!mounted) {
      return;
    }
    setState(() {});
    if (!isSaved) {
      _maybeShowFolderHint(context);
    }
  }

  Future<void> _downloadCurrentMedia(Post tweet) {
    final media = tweet.media;
    return downloadTweetMedia(context, media[_mediaIndex.clamp(0, media.length - 1)], tweet.author.handle);
  }

  void _showShareSheet(_PostData data) {
    createSheetButton(title, icon, onTap) => ListTile(
          onTap: onTap,
          leading: Icon(icon),
          title: Text(title),
        );

    showModalBottomSheet(
        context: context,
        builder: (context) {
          return SafeArea(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (data.hasText)
                createSheetButton(
                  L10n.of(context).share_tweet_content,
                  Icons.text_snippet,
                  () async {
                    SharePlus.instance.share(ShareParams(text: data.text));
                    Navigator.pop(context);
                  },
                ),
              createSheetButton(
                  data.isArticle ? L10n.of(context).share_article_link : L10n.of(context).share_tweet_link, Icons.link,
                  () async {
                SharePlus.instance.share(ShareParams(text: data.link));
                Navigator.pop(context);
              }),
              if (data.hasText)
                createSheetButton(L10n.of(context).share_tweet_content_and_link, Icons.add_link, () async {
                  SharePlus.instance.share(ShareParams(text: '${data.text}\n\n${data.link}'));
                  Navigator.pop(context);
                }),
              createSheetButton(
                  data.isArticle ? L10n.of(context).share_article_as_image : L10n.of(context).share_tweet_as_image,
                  Icons.screenshot, () async {
                Uint8List? imgBytes = await captureWidget();
                if (imgBytes != null) {
                  SharePlus.instance.share(ShareParams(files: [XFile.fromData(imgBytes, mimeType: 'image/png')]));
                }
                if (context.mounted) {
                  Navigator.pop(context);
                }
              }),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Divider(
                  thickness: 1.0,
                ),
              ),
              createSheetButton(
                L10n.of(context).cancel,
                Icons.close,
                () => Navigator.pop(context),
              )
            ],
          ));
        });
  }

  Color buttonsColor(BuildContext c) => Theme.of(c).colorScheme.onSurfaceVariant;

  Future<Uint8List?> captureWidget() async {
    if (_globalKey.currentContext == null) {
      return null;
    }
    final RenderRepaintBoundary boundary = _globalKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      return null;
    }
    final Uint8List pngBytes = byteData.buffer.asUint8List();

    return pngBytes;
  }

  bool _isOfProfile(Post tweet) => widget.profileId != null && widget.profileId == tweet.author.id;

  // On a profile, all the posts are from its account, so it makes no sense to hide it
  bool _hidesAuthor(Post tweet) =>
      !_isOfProfile(tweet) && PrefService.of(context, listen: false).get(optionNonConfirmationBiasMode);

  void _openProfile(Post tweet) {
    if (!_isOfProfile(tweet)) openProfile(context, ProfileScreenArguments.of(tweet.author));
  }

  @override
  Widget build(BuildContext context) {
    final tweet = this.tweet.shown;
    if (tweet.isUnavailable) return UnavailableTweetCard(post: tweet);

    final prefs = PrefService.of(context);
    final network = networkOf(tweet.id);
    final data = _PostData(
      tweet: tweet,
      network: network,
      shownText: shownTextOf(tweet, _translationStatus == TranslationStatus.translated ? _translation : null),
      link: network == null ? '' : sharedLink(prefs, network.postUrl(tweet)),
      locale: _translationLocale(prefs.get<String>(optionLocale)),
      numberFormat: NumberFormat.compact(locale: formattingLocale()),
    );
    return isQuotedTweet ? _buildQuoted(data) : _buildPost(data);
  }

  Widget _buildQuoted(_PostData data) {
    final tweet = data.tweet;
    final hideAuthor = _hidesAuthor(tweet);
    return AttachmentBlock(
      padding: const EdgeInsets.all(12),
      onTap: () => onClickOpenTweet(tweet),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AuthorAvatar(author: tweet.author, hidden: hideAuthor, size: _quotedAvatarSize),
              const SizedBox(width: 8),
              Expanded(child: AuthorLine(post: tweet, hidden: hideAuthor)),
            ],
          ),
          const SizedBox(height: 4),
          ..._buildContent(data),
        ],
      ),
    );
  }

  Widget _buildPost(_PostData data) {
    final theme = Theme.of(context);
    final tweet = data.tweet;
    final hideAuthor = _hidesAuthor(tweet);
    final avatar = Semantics(
      button: true,
      label: L10n.of(context).profile_picture,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openProfile(tweet),
        child: AuthorAvatar(author: tweet.author, hidden: hideAuthor, size: postAvatarSize),
      ),
    );
    final header = Row(children: [
      Expanded(
        child: InkWell(
          onTap: () => _openProfile(tweet),
          child: AuthorLine(post: tweet, hidden: hideAuthor, handleBelow: widget.large),
        ),
      ),
      ?_buildMoreButton(data),
    ]);
    final content = _buildContent(data);

    return RepaintBoundary(
      key: _globalKey,
      child: Material(
        color: theme.colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._buildBanners(tweet),
            if (widget.large)
              _underAvatar(
                Row(children: [avatar, const SizedBox(width: postAvatarGap), Expanded(child: header)]),
                content,
              )
            else
              _besideAvatar(theme, avatar, [header, ...content]),
          ],
        ),
      ),
    );
  }

  /// The lines above a post, which say why it is there.
  List<Widget> _buildBanners(Post tweet) => [
    if (this.tweet.repostOf != null) RepostBanner(repost: this.tweet),
    if (!widget.threadConnectTop && tweet.replyTo?.handle != null) ReplyBanner(reply: tweet),
    if (isPinned) PostBanner(icon: Icons.push_pin, children: [TextSpan(text: L10n.of(context).pinned_tweet)]),
    ?_communityBadge(tweet.communityId),
  ];

  /// What a post holds under the name of its author.
  List<Widget> _buildContent(_PostData data) {
    final tweet = data.tweet;
    final footerBar = isQuotedTweet ? null : _buildFooterBar(data);
    return [
      if (!data.isArticle && !data.shownText.isBlank) _buildText(data),
      if (tweet.isPreview) _SubscriberPreviewNotice(screenName: tweet.author.handle),
      if (tweet.media.isNotEmpty)
        TweetMedia(
          sensitive: tweet.sensitive,
          media: tweet.media,
          username: tweet.author.handle,
          initialMediaIndex: widget.initialMediaIndex,
          tweetId: tweet.id,
          onPageChanged: (index) => _mediaIndex = index,
        ),
      for (final attachment in tweet.attachments)
        // Quotes never nest
        if (!isQuotedTweet || attachment is! Quote)
          PostAttachment(attachment, post: tweet, profileId: widget.profileId),
      if (tweet.article case final article?)
        ArticleWidget(
          article: article,
          network: data.network,
          username: tweet.author.handle,
          expand: widget.tweetOpened,
          loading: widget.articleLoading,
          onTap: () => onClickOpenTweet(tweet),
          bottomBar: widget.tweetOpened ? footerBar : null,
        ),
      ?footerBar,
    ];
  }

  Widget _buildText(_PostData data) => Container(
    // Fill the width so both RTL and LTR text are displayed correctly
    width: double.infinity,
    padding: EdgeInsets.only(top: widget.large ? 10 : 2),
    child: DefaultTextStyle.merge(
      style: widget.large ? const TextStyle(fontSize: largePostTextSize, height: 1.4) : postTextStyle,
      child: AutoDirection(
        text: data.shownText.plain,
        child: PostTextSpans(
          text: data.shownText,
          network: data.network,
          builder: (context, spans) => ExpandableTweetText(
            textSpans: spans,
            onTap: () => !widget.tweetOpened ? onClickOpenTweet(data.tweet) : null,
            maxLines: widget.tweetOpened || PrefService.of(context).get(alwaysShowFullTweetContents) ? null : 8,
          ),
        ),
      ),
    ),
  );

  /// The layout of a large post, which takes the whole width.
  Widget _underAvatar(Widget header, List<Widget> children) => Padding(
    padding: const EdgeInsets.fromLTRB(postSideGap, postTopGap, postSideGap, 4),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, ...children]),
  );

  Widget _threadLine(ThemeData theme) => Container(width: _threadLineWidth, color: theme.colorScheme.outlineVariant);

  /// Lines everything up under the name, next to the avatar and to the line that joins the posts of a thread.
  Widget _besideAvatar(ThemeData theme, Widget avatar, List<Widget> children) {
    return Stack(
      children: [
        if (widget.threadConnectTop)
          PositionedDirectional(start: _threadLineX, top: 0, height: postTopGap, child: _threadLine(theme)),
        if (widget.threadConnectBottom)
          PositionedDirectional(start: _threadLineX, top: postTopGap, bottom: 0, child: _threadLine(theme)),
        PositionedDirectional(start: postSideGap, top: postTopGap, child: avatar),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(postTextStart, postTopGap - 2, postSideGap, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ],
    );
  }
}

const _quotedAvatarSize = 22.0;
const _threadLineWidth = 2.0;
const _threadLineX = postSideGap + (postAvatarSize - _threadLineWidth) / 2;

/// The language set in the app, which is the one posts are translated to.
Locale _translationLocale(String? preference) {
  final isSystemLocale = (preference ?? optionLocaleDefault) == optionLocaleDefault;
  final parts = (isSystemLocale ? Platform.localeName : preference!).split(RegExp(r'[-_]'));
  return Locale(parts[0], parts.elementAtOrNull(1));
}

/// Says why a post reserved to the subscribers of its author stops short
class _SubscriberPreviewNotice extends StatelessWidget {
  final String screenName;

  const _SubscriberPreviewNotice({required this.screenName});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).hintColor);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        Icon(Icons.lock_outline, size: 14, color: style?.color),
        const SizedBox(width: 8),
        Flexible(child: Text(L10n.of(context).subscribers_only_post(screenName), style: style)),
      ]),
    );
  }
}

enum TranslationStatus { original, translating, translationFailed, translated }

class _PostData {
  final Post tweet;
  final SocialNetwork? network;

  /// The text as it shows, translated or not.
  final PostText shownText;
  final String link;
  final Locale locale;
  final NumberFormat numberFormat;

  const _PostData({
    required this.tweet,
    required this.network,
    required this.shownText,
    required this.link,
    required this.locale,
    required this.numberFormat,
  });

  /// The text to copy and to share.
  String get text => tweet.text.withWholeLinks.trim();

  bool get isArticle => tweet.article != null;

  bool get hasText => !isArticle && text.isNotEmpty;

  bool isAvailable(TweetAction action) => switch (action) {
    TweetAction.retweet => _shares != null,
    TweetAction.views => tweet.counts.views != null,
    TweetAction.translate => !isArticle && network?.translate != null,
    TweetAction.copyText => hasText,
    TweetAction.download => tweet.media.isNotEmpty,
    TweetAction.downloadAll => tweet.media.length > 1,
    _ => true,
  };

  String? count(TweetAction action) {
    final value = switch (action) {
      TweetAction.reply => tweet.counts.replies,
      TweetAction.retweet => _shares,
      TweetAction.like => tweet.counts.likes,
      TweetAction.views => tweet.counts.views,
      _ => null,
    };
    return value == null ? null : numberFormat.format(value);
  }

  int? get _shares => switch (tweet.counts) {
    PostCounts(reposts: null, quotes: null) => null,
    PostCounts(:final reposts, :final quotes) => (reposts ?? 0) + (quotes ?? 0),
  };
}

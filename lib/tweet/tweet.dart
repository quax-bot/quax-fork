import 'dart:ui' as ui;
import 'dart:io' show Platform;
import 'package:auto_direction/auto_direction.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/client/client.dart';
import 'package:quax/community/community_screen.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/saved/folder_picker.dart';
import 'package:quax/search/search.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/tweet/_footer_button.dart';
import 'package:quax/tweet/_like_button.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/status.dart';
import 'package:quax/tweet/_expandable_tweet_text.dart';
import 'package:quax/tweet/_card.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/_more_actions_sheet.dart';
import 'package:quax/tweet/tweet_action_display.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/unavailable_tweet.dart';
import 'package:quax/article/article.dart';
import 'package:quax/ui/dates.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/user.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/utils/rich_text.dart';
import 'package:quax/utils/clipboard.dart';
import 'package:quax/utils/urls.dart';
import 'package:quax/utils/translation.dart';
import 'package:intl/intl.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:logging/logging.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/tweet/_card_frame.dart';
import 'package:share_plus/share_plus.dart';

class TweetTile extends StatefulWidget {
  final String? currentUsername;
  final TweetWithCard tweet;
  final bool isPinned;
  final bool isQuotedTweet;

  // Whether to draw a connector line above/below the avatar, linking this tile to the
  // previous/next tweet of the same thread.
  final bool threadConnectTop;
  final bool threadConnectBottom;

  final bool tweetOpened;
  final bool articleLoading;
  final bool addSeparator;
  final bool isBirdwatchQuote;
  final int initialMediaIndex;

  const TweetTile(
      {super.key,
      this.currentUsername,
      required this.tweet,
      this.isPinned = false,
      this.tweetOpened = false,
      this.articleLoading = false,
      this.addSeparator = true,
      this.isQuotedTweet = false,
      this.isBirdwatchQuote = false,
      this.threadConnectTop = false,
      this.threadConnectBottom = false,
      this.initialMediaIndex = 0});

  @override
  TweetTileState createState() => TweetTileState();
}

class TweetTileState extends State<TweetTile> with SingleTickerProviderStateMixin {
  static final log = Logger('TweetTile');

  String? get currentUsername => widget.currentUsername;
  TweetWithCard get tweet => widget.tweet;
  bool get isPinned => widget.isPinned;
  bool get isQuotedTweet => widget.isQuotedTweet;
  bool get addSeparator => widget.addSeparator;
  bool get isBirdwatchQuote => widget.isBirdwatchQuote;

  TranslationStatus _translationStatus = TranslationStatus.original;

  List<RichTextPart> _originalParts = [];
  List<RichTextPart> _displayParts = [];
  List<RichTextPart> _translatedParts = [];

  bool _isInitialized = false;

  final GlobalKey _globalKey = GlobalKey(); // needed for "share tweet as image"

  late int _mediaIndex = widget.initialMediaIndex;

  @override
  void didUpdateWidget(TweetTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A list can give this tile another tweet when it reuses it
    if (oldWidget.tweet.idStr != widget.tweet.idStr) {
      _translationStatus = TranslationStatus.original;
      _translatedParts = [];
      _mediaIndex = widget.initialMediaIndex;
      _originalParts = _displayParts = _tweetParts();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_isInitialized) {
      _originalParts = _displayParts = _tweetParts();
      _isInitialized = true;
    }
  }

  List<RichTextPart> _tweetParts() {
    // An unavailable post is drawn as such, often without any text to prepare
    if (tweet.isTombstone ?? false) {
      return [];
    }

    // Get the text to display from the actual tweet, i.e. the retweet if there is one, otherwise we end up with "RT @" crap in our text
    var actualTweet = tweet.retweetedStatusWithCard ?? tweet;
    // get the longest tweet between legacy (still used most of the time) and noteText (mostly ny premium users?)
    var tweetTextFinal = actualTweet.noteText ?? actualTweet.fullText ?? actualTweet.text!;
    var entitiesFinal = actualTweet.noteEntities ?? actualTweet.entities;

    return _richText(tweetTextFinal, entitiesFinal);
  }

  /// Leaves out the link that the card of the post already shows.
  List<RichTextPart> _richText(String text, dynamic entities) {
    final card = (tweet.retweetedStatusWithCard ?? tweet).card;
    return buildRichText(
      context,
      text,
      entities,
      cardUrl: card?['url'] as String?,
      cardPreviewsLink: const {'summary', 'summary_large_image', 'player'}.contains(card?['name']),
    );
  }

  Future<void> onClickTranslate(BuildContext context, Locale locale) async {
    // If we've already translated this text before, use those results instead of translating again
    if (_translatedParts.isNotEmpty) {
      return setState(() {
        _displayParts = _translatedParts;
        _translationStatus = TranslationStatus.translated;
      });
    }

    setState(() {
      _translationStatus = TranslationStatus.translating;
    });

    var originalText = _originalParts.map((e) => e.toString()).toList();
    var res = await TranslationAPI.translate(locale, tweet.idStr!, originalText, tweet.lang ?? "");
    if (res.success) {
      if (!context.mounted) return;
      final translatedParts = _richText(res.body['result']['text'], res.body['result']['entities']);

      // We cache the translated parts in a property in case the user swaps back and forth
      return setState(() {
        _displayParts = translatedParts;
        _translatedParts = translatedParts;
        _translationStatus = TranslationStatus.translated;
      });
    } else {
      return showTranslationError(res.errorMessage ?? 'An unknown error occurred while translating');
    }
  }

  void showTranslationError(String message) {
    setState(() {
      _translationStatus = TranslationStatus.translationFailed;
    });

    showSnackBar(context, icon: '💥', message: message);
  }

  Future<void> onClickShowOriginal() async {
    setState(() {
      _displayParts = _originalParts;
      _translationStatus = TranslationStatus.original;
    });
  }

  bool _hasVisibleText() => _displayParts.any((part) => (part.plainText ?? part.entity!.toPlainText()).trim().isNotEmpty);

  void onClickOpenTweet(TweetWithCard tweet) {
    Navigator.pushNamed(context, routeStatus,
        arguments: StatusScreenArguments(
            id: tweet.idStr!, username: tweet.user!.screenName!, initialTweet: tweet));
  }

  void _openQuotes(TweetWithCard tweet) {
    Navigator.pushNamed(context, routeSearch,
        arguments: SearchArguments(SearchTab.top, filters: SearchFilters(quotedTweetId: tweet.idStr)));
  }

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
        icon: Icon(icon, size: _footerIconSize, color: color, semanticLabel: name),
        label: label,
        color: color,
        onPressed: onPressed,
      );

  Widget _buildTranslateButton(Locale locale) {
    final l10n = L10n.of(context);
    Widget translate(Color color) => _footerButton(
      Icons.translate,
      l10n.translate,
      color: color,
      onPressed: () => onClickTranslate(context, locale),
    );
    return switch (_translationStatus) {
      TranslationStatus.original => translate(buttonsColor(context)),
      TranslationStatus.translating => const FooterButton(
        icon: SizedBox.square(dimension: _footerIconSize, child: CircularProgressIndicator(strokeWidth: 2)),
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

  TweetActionsConfig get _actionsConfig =>
      parseTweetActions(PrefService.of(context).get<String>(optionTweetActions));

  /// Opens the actions left out of the bar.
  Widget? _buildMoreButton(_FooterData data) {
    final actions = _actionsConfig.disabled.where(data.isAvailable).toList();
    if (actions.isEmpty) return null;
    return FooterButton(
      icon: Icon(Icons.more_horiz, size: 20, color: buttonsColor(context), semanticLabel: L10n.of(context).more),
      padding: const EdgeInsetsDirectional.only(start: 12, top: 2, bottom: 2),
      onPressed: () => _showMoreActions(data, actions),
    );
  }

  Widget _buildFooterBar(_FooterData data) {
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

  Widget _buildFooterAction(TweetAction action, _FooterData data) {
    final color = buttonsColor(context);
    final icon = tweetActionIcon(action);
    final label = tweetActionLabel(context, action);

    return switch (action) {
      TweetAction.reply || TweetAction.retweet || TweetAction.views =>
        _footerButton(icon, label, label: data.count(action), color: color, onPressed: _actionCallback(action, data)),
      TweetAction.like => _buildLikeButton(data),
      TweetAction.bookmark => _buildBookmarkButton(data.tweet),
      TweetAction.translate => _buildTranslateButton(data.locale),
      _ => _footerButton(icon, label, color: color, onPressed: _actionCallback(action, data)),
    };
  }

  VoidCallback? _actionCallback(TweetAction action, _FooterData data) => switch (action) {
        TweetAction.reply => () => onClickOpenTweet(data.tweet),
        TweetAction.retweet => () => _openQuotes(data.tweet),
        TweetAction.views => null,
        TweetAction.like => () => _toggleLike(data.tweet),
        TweetAction.bookmark => () => _toggleSave(data.tweet),
        TweetAction.share => () => _showShareSheet(data),
        TweetAction.translate => () => _translationStatus == TranslationStatus.translated
            ? onClickShowOriginal()
            : onClickTranslate(context, data.locale),
        TweetAction.copyLink => () => copyToClipboard(context, data.link, L10n.of(context).link_copied),
        TweetAction.copyText => () => copyToClipboard(context, data.tweetText, L10n.of(context).text_copied),
        TweetAction.download => () => _downloadCurrentMedia(data.tweet),
        TweetAction.downloadAll => () => downloadAllTweetMedia(context, data.media, data.tweet.user!.screenName!),
      };

  /// Opens the community the post was posted in. Hidden in that community, where every post would show it.
  Widget? _communityBadge(String? communityId) {
    if (communityId == null) return null;
    final opened = ModalRoute.of(context)?.settings.arguments;
    if (opened is CommunityScreenArguments && opened.id == communityId) return null;

    return _TweetTileLeading(
      onTap: () => openCommunity(context, communityId),
      icon: Icons.groups,
      children: [TextSpan(text: L10n.of(context).community)],
    );
  }

  IconData _menuIcon(TweetAction action, TweetWithCard tweet) => switch (action) {
        TweetAction.like when context.read<LikedTweetModel>().isLiked(tweet.idStr!) => Icons.favorite,
        TweetAction.bookmark when context.read<SavedTweetModel>().isSaved(tweet.idStr!) => Icons.bookmark,
        _ => tweetActionIcon(action),
      };

  void _showMoreActions(_FooterData data, List<TweetAction> actions) {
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

  Widget _buildLikeButton(_FooterData data) {
    return Consumer<LikedTweetModel>(builder: (context, likedModel, child) {
      var isLiked = likedModel.isLiked(data.tweet.idStr!);

      return LikeButton(
        isLiked: isLiked,
        label: data.count(TweetAction.like) ?? '',
        color: isLiked ? _likedColor : buttonsColor(context),
        onPressed: () => _toggleLike(data.tweet),
      );
    });
  }

  Future<void> _toggleLike(TweetWithCard tweet) async {
    final likedModel = context.read<LikedTweetModel>();
    final isLiked = likedModel.isLiked(tweet.idStr!);
    if (isLiked) {
      await likedModel.unlikeTweet(tweet.idStr!);
    } else {
      await likedModel.likeTweet(tweet.idStr!, tweet.user?.idStr, tweet.toJson());
    }
    if (!mounted) {
      return;
    }
    setState(() {});
    if (!isLiked) {
      _maybeShowLikeToast(context);
    }
  }

  Widget _buildBookmarkButton(TweetWithCard tweet) {
    return Consumer<SavedTweetModel>(builder: (context, model, child) {
      var isSaved = model.isSaved(tweet.idStr!);
      final button = _footerButton(
        isSaved ? Icons.bookmark : Icons.bookmark_border,
        isSaved ? L10n.of(context).remove_from_saved : L10n.of(context).save,
        color: isSaved ? Theme.of(context).colorScheme.primary : buttonsColor(context),
        onPressed: () => _toggleSave(tweet),
      );

      return MergeSemantics(
        child: GestureDetector(
          onLongPress: () async {
            await showSaveToFolderSheet(context,
                tweetId: tweet.idStr!, userId: tweet.user?.idStr, content: tweet.toJson());
            if (mounted) {
              setState(() {});
            }
          },
          child: button,
        ),
      );
    });
  }

  Future<void> _toggleSave(TweetWithCard tweet) async {
    final model = context.read<SavedTweetModel>();
    final isSaved = model.isSaved(tweet.idStr!);
    if (isSaved) {
      await model.deleteSavedTweet(tweet.idStr!);
    } else {
      await model.saveTweet(tweet.idStr!, tweet.user?.idStr, tweet.toJson());
    }
    if (!mounted) {
      return;
    }
    setState(() {});
    if (!isSaved) {
      _maybeShowFolderHint(context);
    }
  }

  Future<void> _downloadCurrentMedia(TweetWithCard tweet) {
    final media = tweet.extendedEntities!.media!;
    return downloadTweetMedia(context, media[_mediaIndex.clamp(0, media.length - 1)], tweet.user!.screenName!);
  }

  void _showShareSheet(_FooterData data) {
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
              if (!data.isArticle)
                createSheetButton(
                  L10n.of(context).share_tweet_content,
                  Icons.text_snippet,
                  () async {
                    SharePlus.instance.share(ShareParams(text: data.tweetText));
                    Navigator.pop(context);
                  },
                ),
              createSheetButton(
                  data.isArticle ? L10n.of(context).share_article_link : L10n.of(context).share_tweet_link, Icons.link,
                  () async {
                SharePlus.instance.share(ShareParams(text: data.link));
                Navigator.pop(context);
              }),
              if (!data.isArticle)
                createSheetButton(L10n.of(context).share_tweet_content_and_link, Icons.add_link, () async {
                  SharePlus.instance.share(ShareParams(text: '${data.tweetText}\n\n${data.link}'));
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

  Widget _buildUnavailableQuote(TweetWithCard tweet) {
    final permalink = Uri.tryParse(tweet.quotedStatusPermalink?.expanded ?? '');
    final screenName = permalink == null ? null : parsePostLink(permalink)?.screenName;
    return UnavailableTweetCard(
      reason: tweet.quotedStatusWithCard?.text,
      screenName: screenName,
      id: tweet.quotedStatusIdStr,
      margin: attachmentMargin,
    );
  }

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

  @override
  Widget build(BuildContext context) {
    final prefs = PrefService.of(context, listen: false);

    var shareBaseUrl = shareBaseUrlOf(prefs);

    TweetWithCard tweet = this.tweet.retweetedStatusWithCard == null ? this.tweet : this.tweet.retweetedStatusWithCard!;

    // If the user is on a profile, all the shown tweets are from that profile, so it makes no sense to hide it
    final isTweetOnSameProfile =
        currentUsername != null && tweet.user != null && currentUsername == tweet.user!.screenName;
    final hideAuthorInformation = !isTweetOnSameProfile && prefs.get(optionNonConfirmationBiasMode);

    var numberFormat = NumberFormat.compact(locale: formattingLocale());
    var theme = Theme.of(context);

    if (tweet.isTombstone ?? false) {
      return UnavailableTweetCard(reason: tweet.text);
    }

    Widget media = Container();
    if (tweet.extendedEntities?.media != null && tweet.extendedEntities!.media!.isNotEmpty) {
      media = TweetMedia(
        sensitive: tweet.possiblySensitive,
        media: tweet.extendedEntities!.media!,
        username: tweet.user!.screenName!,
        initialMediaIndex: widget.initialMediaIndex,
        tweetId: tweet.idStr,
        onPageChanged: (index) => _mediaIndex = index,
      );
    }

    Widget retweetBanner = Container();
    if (this.tweet.retweetedStatusWithCard != null) {
      retweetBanner = _TweetTileLeading(
        icon: Icons.repeat,
        onTap: () => Navigator.pushNamed(context, routeProfile,
            arguments: ProfileScreenArguments.fromScreenName(this.tweet.user!.screenName!, null)),
        children: [
          TextSpan(
              text: L10n.of(context)
                  .this_tweet_user_name_retweeted(this.tweet.user!.name!, createRelativeDate(this.tweet.createdAt!)))
        ],
      );
    }

    Widget replyToTile = Container();
    var replyTo = tweet.inReplyToScreenName;
    if (replyTo != null) {
      replyToTile = _TweetTileLeading(
        onTap: () {
          var replyToId = tweet.inReplyToStatusIdStr;
          if (replyToId == null) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                L10n.of(context).sorry_the_replied_tweet_could_not_be_found,
              ),
            ));
          } else {
            Navigator.pushNamed(context, routeStatus,
                arguments: StatusScreenArguments(id: replyToId, username: replyTo));
          }
        },
        icon: Icons.reply,
        children: [
          TextSpan(text: '${L10n.of(context).replying_to} '),
          TextSpan(text: '@$replyTo', style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      );
    }

    var tweetText = tweet.fullText ?? tweet.text;
    if (tweetText == null) {
      return Text(L10n.of(context).the_tweet_did_not_contain_any_text_this_is_unexpected);
    }

    if (isBirdwatchQuote) {
      final color = theme.colorScheme.onSurfaceVariant;
      return AttachmentBlock(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.group_rounded, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    L10n.of(context).community_notes_header,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            AutoDirection(
              text: tweetText,
              child: SelectableText.rich(
                TextSpan(
                  children: displayRichText(_displayParts, linkStyle(context)),
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget birdwatchQuoted = Container();
    if (tweet.birdwatchQuotedStatus != null) {
      birdwatchQuoted = TweetTile(tweet: tweet.birdwatchQuotedStatus!, addSeparator: false, isBirdwatchQuote: true);
    }

    Widget quotedTweet = Container();

    // don't display a nested quoted tweet if we are already building a quoted tweet
    if (!isQuotedTweet && (tweet.isQuoteStatus ?? false)) {
      final quoted = tweet.quotedStatusWithCard;
      quotedTweet = quoted != null && !(quoted.isTombstone ?? false)
          ? TweetTile(
              tweet: quoted,
              currentUsername: currentUsername,
              addSeparator: false,
              isQuotedTweet: true,
            )
          : _buildUnavailableQuote(tweet);
    }

    // Only create the tweet content if the tweet contains text
    Widget content = Container();

    if (tweet.displayTextRange![1] != 0 && _hasVisibleText()) {
      content = Container(
        // Fill the width so both RTL and LTR text are displayed correctly
        width: double.infinity,
        padding: EdgeInsets.only(top: widget.tweetOpened ? 10 : 2),
        child: DefaultTextStyle.merge(
          style: widget.tweetOpened
              ? const TextStyle(fontSize: 18, height: 1.4)
              : const TextStyle(fontSize: 15, height: 1.5),
          child: AutoDirection(
            text: tweetText,
            child: ExpandableTweetText(
              textSpans: displayRichText(_displayParts, linkStyle(context)),
              onTap: () => !widget.tweetOpened ? onClickOpenTweet(tweet) : null,
              maxLines: widget.tweetOpened || PrefService.of(context).get(alwaysShowFullTweetContents) ? null : 8,
            ),
          ),
        ),
      );
    }

    var localeStr = PrefService.of(context).get<String>(optionLocale);
    final isSystemLocale = (localeStr ?? optionLocaleDefault) == optionLocaleDefault;
    if (isSystemLocale) {
      localeStr = Platform.localeName;
    }

    final splitLocale = localeStr!.split(RegExp(r'[-_]'));
    late Locale locale;
    if (splitLocale.length == 1) {
      locale = Locale(splitLocale[0]);
    } else {
      locale = Locale(splitLocale[0], splitLocale[1]);
    }

    final footerData = _FooterData(
        tweet: tweet,
        tweetText: tweetText,
        shareBaseUrl: shareBaseUrl,
        locale: locale,
        numberFormat: numberFormat,
        isArticle: tweet.article != null);
    final footerBar = isQuotedTweet ? const SizedBox.shrink() : _buildFooterBar(footerData);

    Widget article = Container();
    if (tweet.article != null) {
      article = ArticleWidget(
        article: tweet.article!,
        username: tweet.user?.screenName ?? '',
        expand: widget.tweetOpened,
        loading: widget.articleLoading,
        onTap: () => onClickOpenTweet(tweet),
        bottomBar: widget.tweetOpened ? footerBar : null,
      );
    }

    DateTime? createdAt;
    if (tweet.createdAt != null) {
      createdAt = tweet.createdAt;
    }

    Widget avatarOf(double size) => hideAuthorInformation
        ? Icon(Icons.account_circle, size: size)
        : ClipRRect(
            borderRadius: BorderRadius.circular(64),
            child: UserAvatar(uri: tweet.user!.profileImageUrlHttps, size: size),
          );

    void onTapProfile() {
      // If the tweet is by the currently-viewed profile, don't allow clicks as it doesn't make sense
      if (currentUsername != null && tweet.user!.screenName!.endsWith(currentUsername!)) {
        return;
      }
      Navigator.pushNamed(context, routeProfile,
          arguments: ProfileScreenArguments(tweet.user!.idStr, tweet.user!.screenName, null));
    }

    final titleRow = Row(mainAxisSize: MainAxisSize.min, children: [
      // Username
      if (!hideAuthorInformation)
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                  child: Text(tweet.user!.name!,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
              if (tweet.user!.verified ?? false) const SizedBox(width: 4),
              if (tweet.user!.verified ?? false)
                Icon(Icons.verified, size: 16, color: Theme.of(context).colorScheme.primary)
            ],
          ),
        ),
    ]);

    final muted = TextStyle(fontSize: 13, color: theme.colorScheme.onSurfaceVariant);
    final subtitleRow = DefaultTextStyle.merge(
      style: muted,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!hideAuthorInformation)
            Flexible(child: Text('@${tweet.user!.screenName!}', maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (!hideAuthorInformation && createdAt != null) const Text(' · '),
          if (createdAt != null)
            Timestamp(timestamp: createdAt, absoluteTimestamp: prefs.get(optionUseAbsoluteTimestamp)),
        ],
      ),
    );

    final moreButton = isQuotedTweet ? null : _buildMoreButton(footerData);

    final pinnedBadge = isPinned
        ? _TweetTileLeading(icon: Icons.push_pin, children: [
            TextSpan(text: L10n.of(context).pinned_tweet)
          ])
        : null;
    final communityBadge = _communityBadge(tweet.communityId);
    final bodyChildren = <Widget>[
      if (tweet.article == null) content,
      if (tweet.isSubscriberPreview) _SubscriberPreviewNotice(screenName: tweet.user?.screenName ?? ''),
      media,
      quotedTweet,
      TweetCard(tweet: tweet, card: tweet.card),
      birdwatchQuoted,
      article,
      footerBar,
    ];

    if (isQuotedTweet) {
      return AttachmentBlock(
        padding: const EdgeInsets.all(12),
        onTap: () => onClickOpenTweet(tweet),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                avatarOf(_quotedAvatarSize),
                const SizedBox(width: 8),
                Expanded(child: _nameLine(titleRow, subtitleRow)),
              ],
            ),
            const SizedBox(height: 4),
            ...bodyChildren,
          ],
        ),
      );
    }

    final avatarButton = Semantics(
      button: true,
      label: L10n.of(context).profile_picture,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTapProfile, child: avatarOf(_avatarSize)),
    );
    final names = InkWell(
      onTap: onTapProfile,
      child: widget.tweetOpened
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [titleRow, subtitleRow])
          : _nameLine(titleRow, subtitleRow),
    );
    final header = Row(children: [Expanded(child: names), ?moreButton]);

    return Consumer<ImportDataModel>(
      builder: (context, model, child) => RepaintBoundary(
        key: _globalKey,
        child: Material(
          color: theme.colorScheme.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              retweetBanner,
              if (!widget.threadConnectTop) replyToTile,
              ?pinnedBadge,
              ?communityBadge,
              if (widget.tweetOpened)
                _underAvatar(
                  theme,
                  Row(children: [avatarButton, const SizedBox(width: _avatarGap), Expanded(child: header)]),
                  bodyChildren,
                )
              else
                _besideAvatar(theme, avatarButton, [header, ...bodyChildren]),
              if (addSeparator) const TweetSeparator(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nameLine(Widget name, Widget handleAndDate) => Row(
    children: [
      Flexible(child: name),
      const SizedBox(width: 6),
      Flexible(child: handleAndDate),
    ],
  );

  /// The layout of the opened post, which takes the whole width.
  Widget _underAvatar(ThemeData theme, Widget header, List<Widget> children) => Stack(
    children: [
      if (widget.threadConnectTop) _lineAbove(theme),
      Padding(
        padding: const EdgeInsets.fromLTRB(_sideGap, _avatarTop, _sideGap, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, ...children]),
      ),
    ],
  );

  Widget _lineAbove(ThemeData theme) =>
      PositionedDirectional(start: _threadLineX, top: 0, height: _avatarTop, child: _threadLine(theme));

  Widget _threadLine(ThemeData theme) => Container(width: _threadLineWidth, color: theme.colorScheme.outlineVariant);

  /// Lines everything up under the name, next to the avatar and to the line that joins the posts of a thread.
  Widget _besideAvatar(ThemeData theme, Widget avatar, List<Widget> children) {
    return Stack(
      children: [
        if (widget.threadConnectTop) _lineAbove(theme),
        if (widget.threadConnectBottom)
          PositionedDirectional(start: _threadLineX, top: _avatarTop, bottom: 0, child: _threadLine(theme)),
        PositionedDirectional(start: _sideGap, top: _avatarTop, child: avatar),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(_textStart, _avatarTop - 2, _sideGap, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ],
    );
  }
}

const _likedColor = Color(0xFFFF4D67);

const _sideGap = 16.0;
const _avatarSize = 40.0;
const _quotedAvatarSize = 22.0;
const _avatarGap = 12.0;
const _avatarTop = 12.0;
const _threadLineWidth = 2.0;
const _threadLineX = _sideGap + (_avatarSize - _threadLineWidth) / 2;
const _textStart = _sideGap + _avatarSize + _avatarGap;
const _badgeIconSize = 14.0;
const _footerIconSize = 18.0;

class TweetHasNoContentException {
  final String? id;

  TweetHasNoContentException(this.id);

  @override
  String toString() {
    return 'The tweet has no content {id: $id}';
  }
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

class _TweetTileLeading extends StatelessWidget {
  final Function()? onTap;
  final IconData icon;
  final Iterable<InlineSpan> children;

  const _TweetTileLeading({this.onTap, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      child: InkWell(
        onTap: onTap,
        child: Container(
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsetsDirectional.only(start: _textStart - _avatarGap - _badgeIconSize, end: _sideGap),
          child: RichText(
            text: TextSpan(style: theme.textTheme.bodySmall!.copyWith(color: color), children: [
              WidgetSpan(
                  child: Icon(icon, size: _badgeIconSize, color: color),
                  alignment: PlaceholderAlignment.middle),
              const WidgetSpan(child: SizedBox(width: _avatarGap)),
              ...children
            ]),
          ),
        ),
      ),
    );
  }
}

enum TranslationStatus { original, translating, translationFailed, translated }

class _FooterData {
  final TweetWithCard tweet;
  final String tweetText;
  final String shareBaseUrl;
  final Locale locale;
  final NumberFormat numberFormat;
  final bool isArticle;

  const _FooterData(
      {required this.tweet,
      required this.tweetText,
      required this.shareBaseUrl,
      required this.locale,
      required this.numberFormat,
      required this.isArticle});

  String get link => '$shareBaseUrl/${tweet.user!.screenName}/status/${tweet.idStr}';

  List<Media> get media => tweet.extendedEntities?.media ?? const [];

  bool get hasMedia => media.isNotEmpty;

  bool isAvailable(TweetAction action) => switch (action) {
        TweetAction.retweet => tweet.retweetCount != null && tweet.quoteCount != null,
        TweetAction.views => tweet.viewCount != null,
        TweetAction.translate || TweetAction.copyText => !isArticle,
        TweetAction.download => hasMedia,
        TweetAction.downloadAll => media.length > 1,
        _ => true,
      };

  String? count(TweetAction action) {
    final value = switch (action) {
      TweetAction.reply => tweet.replyCount,
      TweetAction.retweet => isAvailable(action) ? tweet.retweetCount! + tweet.quoteCount! : null,
      TweetAction.like => tweet.favoriteCount,
      TweetAction.views => tweet.viewCount,
      _ => null,
    };
    return value == null ? null : numberFormat.format(value);
  }
}

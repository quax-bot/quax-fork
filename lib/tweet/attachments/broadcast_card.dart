import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/attachments/link_preview_card.dart';
import 'package:quax/ui/sized_image.dart';
import 'package:quax/utils/json.dart';

/// A live video of X, eg https://twitter.com/KwasiKwarteng/status/1573229010779516929
class BroadcastCard extends StatelessWidget {
  final String url;
  final String mediaKey;
  final String title;
  final String username;
  final String? pictureUrl;
  final double aspectRatio;

  const BroadcastCard._({
    required this.url,
    required this.mediaKey,
    required this.title,
    required this.username,
    required this.pictureUrl,
    required this.aspectRatio,
  });

  /// Null when [values] lack what it takes to play it.
  static BroadcastCard? of(Json values) {
    String? text(String key) => values[key]?['string_value'] as String?;
    final url = text('card_url');
    final mediaKey = text('broadcast_media_key');
    if (url == null || mediaKey == null) return null;
    final width = double.tryParse(text('broadcast_width') ?? '');
    final height = double.tryParse(text('broadcast_height') ?? '');
    return BroadcastCard._(
      url: url,
      mediaKey: mediaKey,
      title: text('broadcast_title') ?? '',
      username: text('broadcaster_username') ?? '',
      pictureUrl: values['broadcast_thumbnail_large']?['image_value']?['url'] as String?,
      aspectRatio: width == null || height == null || height == 0 ? 16 / 9 : width / height,
    );
  }

  Future<TweetVideoUrls> _stream() async =>
      TweetVideoUrls((await Twitter.getBroadcastDetails(mediaKey))['source']['noRedirectPlaybackUrl'], null);

  Widget? _media(BuildContext context) {
    final pictureUrl = this.pictureUrl;
    if (!AttachmentBlock.isIn(context)) {
      return TweetVideo(username: username, loop: false, metadata: TweetVideoMetadata(aspectRatio, pictureUrl, _stream));
    }
    // A quote shows a small link, where a player would not fit
    return pictureUrl == null || !showsCardPictures(context)
        ? null
        : AspectRatio(aspectRatio: 1, child: SizedImage(pictureUrl));
  }

  @override
  Widget build(BuildContext context) =>
      LinkCard(url: url, media: _media(context), title: title, site: '@$username');
}

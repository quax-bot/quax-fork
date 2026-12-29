import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/ui/sized_image.dart';
import 'package:quax/utils/image_urls.dart';

/// The page that a post links to.
class LinkPreviewCard extends StatelessWidget {
  final LinkPreview preview;

  /// The handle of the author of the post, which names the files the user downloads.
  final String username;

  const LinkPreviewCard({super.key, required this.preview, required this.username});

  Widget? _media(BuildContext context) => switch (preview.media) {
    [] => null,
    // The user can do without pictures, not without what plays
    [Photo()] when !showsCardPictures(context) => null,
    [final Photo photo] => _LinkPicture(photo, aspectRatio: preview.isSmall ? 1 : photo.aspectRatio),
    // A quote shows a small link, where a player would not fit
    [final first, ...] when AttachmentBlock.isIn(context) => switch (first.pictureUrl) {
      _ when !showsCardPictures(context) => null,
      final url? => _LinkPicture(Photo(url), aspectRatio: 1),
      null => null,
    },
    final media => TweetMedia(
      sensitive: false,
      media: media,
      username: username,
      margin: EdgeInsets.zero,
      borderRadius: BorderRadius.zero,
    ),
  };

  @override
  Widget build(BuildContext context) => LinkCard(
    url: preview.url,
    media: _media(context),
    small: preview.isSmall,
    title: preview.title,
    description: preview.description,
    site: preview.site,
  );
}

/// Whether the cards show their pictures, as the user can do without.
bool showsCardPictures(BuildContext context) => _imageSizeOf(context) != 'disabled';

String _imageSizeOf(BuildContext context) => PrefService.of(context, listen: false).get<String>(optionImageQuality) ?? 'medium';

/// The address of [photo] in the size of the settings.
String cardPictureUrl(BuildContext context, Photo photo) => photoUrl(photo, _imageSizeOf(context));

class _LinkPicture extends StatelessWidget {
  final Photo photo;
  final double? aspectRatio;

  const _LinkPicture(this.photo, {required this.aspectRatio});

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspectRatio ?? 16 / 9,
    child: SizedImage(cardPictureUrl(context, photo)),
  );
}

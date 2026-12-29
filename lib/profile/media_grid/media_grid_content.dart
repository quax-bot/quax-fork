import 'package:extended_image/extended_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/post/media.dart';
import 'package:quax/profile/media_grid/media_grid_item.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/tweet/_video_controls.dart';
import 'package:quax/utils/image_urls.dart';

/// The picture of [item], with the button or the badge that tells the videos. A GIF plays when [playsGif] is true.
class MediaGridContent extends StatelessWidget {
  final MediaGridItem item;
  final bool playsGif;

  const MediaGridContent(this.item, {super.key, this.playsGif = false});

  @override
  Widget build(BuildContext context) => switch (item.media) {
    final Photo photo => _picture(photoUrl(photo, 'medium')),
    final Video video when video.isGif && playsGif => _gif(video),
    Video(:final isGif, :final pictureUrl) => Stack(
      fit: StackFit.expand,
      alignment: Alignment.center,
      children: [
        _picture(pictureUrl!),
        if (isGif) const Positioned(left: 6, bottom: 6, child: GifBadge()) else const PosterPlayButton(size: 40),
      ],
    ),
  };

  Widget _picture(String url) => ExtendedImage.network(url, cache: true, fit: BoxFit.cover);

  Widget _gif(Video video) => IgnorePointer(
    child: TweetVideo(
      metadata: TweetVideoMetadata.of(video),
      loop: true,
      alwaysPlay: true,
      disableControls: true,
      username: item.handle,
      tweetId: item.postId,
      mediaIndex: item.mediaIndex,
    ),
  );
}

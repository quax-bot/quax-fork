import 'package:extended_image/extended_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/image_skeleton.dart';
import 'package:quax/utils/image_urls.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// The round picture of an account.
class UserAvatar extends StatelessWidget {
  final String? uri;
  final double size;

  const UserAvatar({super.key, required this.uri, this.size = 48});

  @override
  Widget build(BuildContext context) => Skeleton.replace(
    replacement: Bone.circle(size: size),
    child: ClipRRect(borderRadius: BorderRadius.circular(size), child: _picture()),
  );

  Widget _picture() {
    final uri = this.uri;
    if (uri == null) return SizedBox.square(dimension: size);
    if (uri.startsWith('assets/')) return Image.asset(uri, width: size, height: size);
    return ExtendedImage.network(
      // TODO: This can error if the profile image has changed... use SWR-like
      avatarUrl(uri),
      width: size,
      height: size,
      loadStateChanged: (state) => switch (state.extendedImageLoadState) {
        LoadState.loading => const ImageSkeleton(),
        LoadState.failed => const Icon(Icons.error_outline),
        LoadState.completed => state.completedWidget,
      },
    );
  }
}

import 'package:extended_image/extended_image.dart';
import 'package:flutter/widgets.dart';
import 'package:quax/ui/skeleton.dart';

/// Shows a gray block instead of a spinner in every image that loads, except in a photo opened full screen.
void useSkeletonsForImages() {
  final fallback = ExtendedImage.globalStateWidgetBuilder;
  ExtendedImage.globalStateWidgetBuilder = (context, state) =>
      state.extendedImageLoadState == LoadState.loading && !state.imageWidget.enableSlideOutPage
      ? const ImageSkeleton()
      : fallback(context, state);
}

/// An image that loads. It does not move: a feed shows many at once, and animating them all makes the scroll jerky.
class ImageSkeleton extends StatelessWidget {
  const ImageSkeleton({super.key});

  @override
  Widget build(BuildContext context) => LimitedBox(
    // Some images only know their height once loaded
    maxHeight: 200,
    child: ColoredBox(color: skeletonColor(context), child: const SizedBox.expand()),
  );
}

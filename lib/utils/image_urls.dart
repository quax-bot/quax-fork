const _blueskyCdn = 'https://cdn.bsky.app/img/';

/// The address of the picture at [url] in a [size] of X, such as `medium` or `orig`.
String sizedImageUrl(String url, String size) {
  if (!url.startsWith(_blueskyCdn)) return '$url:$size';
  final isLarge = const {'large', 'orig'}.contains(size);
  // Bluesky only has two sizes, and sends the address of the large one
  return isLarge ? url : url.replaceFirst('/feed_fullsize/', '/feed_thumbnail/');
}

const _blueskyCdn = 'https://cdn.bsky.app/img/';
const _mastodonCdn = 'https://files.mastodon.social/';

bool _isLarge(String size) => const {'large', 'orig'}.contains(size);

/// The address of the picture at [url] in a [size] of X, such as `medium` or `orig`.
String sizedImageUrl(String url, String size) {
  if (url.startsWith(_mastodonCdn)) return _isLarge(size) ? url : url.replaceFirst('/original/', '/small/');
  if (!url.startsWith(_blueskyCdn)) return '$url:$size';
  // Bluesky only has two sizes, and sends the address of the large one
  return _isLarge(size) ? url : url.replaceFirst('/feed_fullsize/', '/feed_thumbnail/');
}

import 'package:quax/post/media.dart';

/// The pictures of the posts of X. It has no other size for the banners.
final _xMedia = RegExp(r'^https://pbs\.twimg\.com/(?:media|\w+_thumb)/[^?]+$');
final _xAvatars = RegExp(r'^https://(?:pbs\.twimg\.com/profile_images|abs\.twimg\.com/sticky/default_profile_images)/');
const _blueskyCdn = 'https://cdn.bsky.app/img/';
const _mastodonCdn = 'https://files.mastodon.social/';

bool _isLarge(String size) => const {'large', 'orig'}.contains(size);

/// The address of [photo] in one of the sizes of the quality setting, or `orig`. The original when there is no other.
String photoUrl(Photo photo, String size) =>
    photo.sizes.isEmpty ? sizedImageUrl(photo.url, size) : photo.sizes[size] ?? photo.url;

/// The address of the picture at [url] in a [size] of X, such as `medium` or `orig`. As it is on an unknown server.
String sizedImageUrl(String url, String size) {
  if (_xMedia.hasMatch(url)) return '$url:$size';
  if (url.startsWith(_mastodonCdn)) return _isLarge(size) ? url : url.replaceFirst('/original/', '/small/');
  // Bluesky only has two sizes, and sends the address of the large one
  if (url.startsWith(_blueskyCdn)) return _isLarge(size) ? url : url.replaceFirst('/feed_fullsize/', '/feed_thumbnail/');
  return url;
}

/// The address of the avatar at [url] for a picture [large] or not. X makes them in a few sizes, and names a tiny one.
String avatarUrl(String url, {bool large = false}) =>
    _xAvatars.hasMatch(url) ? url.replaceFirst('_normal', large ? '_400x400' : '_200x200') : url;

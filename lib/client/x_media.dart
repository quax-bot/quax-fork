import 'package:quax/post/media.dart';
import 'package:quax/utils/json.dart';

/// Reads a photo or a video of a post. Null without a picture.
Media? mediaOfX(Json media) {
  final picture = media['media_url_https'] as String?;
  if (picture == null) return null;
  final size = media['sizes']?['large'];
  final [width, height] = switch (media['video_info']?['aspect_ratio']) {
    [final int width, final int height] => [width, height],
    _ => [size?['w'] as int?, size?['h'] as int?],
  };
  final description = media['ext_alt_text'] as String?;
  final video = media['video_info'];
  if (video is! Json) return Photo(picture, width: width, height: height, description: description);
  return Video(
    picture,
    width: width,
    height: height,
    sources: _sourcesOf(video['variants'], bitrateKey: 'bitrate'),
    duration: _duration(video['duration_millis']),
    isGif: media['type'] == 'animated_gif',
    id: media['id_str'] as String?,
    description: description,
  );
}

/// Reads a photo or a video of an article.
Media? articleMediaOfX(Json? entity) {
  final info = entity?['media_info'] as Json?;
  final variants = info?['variants'] as List<dynamic>?;
  final picture = variants == null ? info : info?['preview_image'] as Json?;
  final url = picture?['original_img_url'] as String?;
  if (url == null) return null;
  final width = picture?['original_img_width'] as int?;
  final height = picture?['original_img_height'] as int?;
  if (variants == null) return Photo(url, width: width, height: height);
  return Video(
    url,
    width: info?['aspect_ratio']?['numerator'] as int? ?? width,
    height: info?['aspect_ratio']?['denominator'] as int? ?? height,
    sources: _sourcesOf(variants, bitrateKey: 'bit_rate'),
    duration: _duration(info?['duration_millis']),
    id: entity?['media_id'] as String?,
  );
}

List<MediaSource> _sourcesOf(dynamic variants, {required String bitrateKey}) => [
  for (final variant in jsonObjects(variants))
    if (variant['url'] case final String url)
      MediaSource(url, contentType: variant['content_type'] as String?, bitrate: variant[bitrateKey] as int?),
];

Duration? _duration(dynamic milliseconds) => milliseconds is int ? Duration(milliseconds: milliseconds) : null;

part of 'entity_value.dart';

/// Photos and videos shown together, with an optional caption.
class ArticleMediaEntity extends EntityValue {
  final List<Media> media;
  final String? caption;

  const ArticleMediaEntity(this.media, {this.caption});
}

/// Reads a photo or a video of an article the way those of a post are.
Media? parseArticleMedia(Map<String, dynamic>? info) {
  final variants = info?['variants'] as List<dynamic>?;
  final picture = variants == null ? info : info?['preview_image'] as Map<String, dynamic>?;
  final url = picture?['original_img_url'] as String?;
  if (url == null) return null;

  final media = createMediaFromUrl(url, null)
    ..sizes = _sizeOf(picture?['original_img_width'] as int? ?? 1, picture?['original_img_height'] as int? ?? 1);
  if (variants == null) return media;

  final ratio = info?['aspect_ratio'] as Map<String, dynamic>?;
  return media
    ..type = 'video'
    ..videoInfo = (VideoInfo()
      ..aspectRatio = [ratio?['numerator'] as int? ?? 1, ratio?['denominator'] as int? ?? 1]
      ..durationMillis = info?['duration_millis'] as int?
      ..variants = [
        for (final variant in variants)
          Variant()
            ..bitrate = variant['bit_rate'] as int?
            ..contentType = variant['content_type'] as String?
            ..url = variant['url'] as String?,
      ]);
}

/// The cover of an article, which X always cuts to 5:2.
Media articleCover(String url) => createMediaFromUrl(url, null)..sizes = _sizeOf(5, 2);

Sizes _sizeOf(int width, int height) => Sizes()
  ..large = (Size()
    ..w = width
    ..h = height);

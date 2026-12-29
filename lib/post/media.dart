import 'package:quax/utils/json.dart';

/// A photo or a video.
sealed class Media {
  /// Null when the network does not tell it. It may only give the shape.
  final int? width;
  final int? height;

  /// What it shows, for those who cannot see it.
  final String? description;

  const Media({this.width, this.height, this.description});

  /// The photo itself, or the picture shown before a video plays.
  String? get pictureUrl;

  double? get aspectRatio => switch ((width, height)) {
    (final width?, final height?) when width > 0 && height > 0 => width / height,
    _ => null,
  };

  Json toJson();

  static Media? fromJson(dynamic json) => switch (json) {
    {'type': 'photo', 'url': final String url} => Photo(
      url,
      width: json['width'] as int?,
      height: json['height'] as int?,
      sizes: Map<String, String>.from(json['sizes'] as Map? ?? const {}),
      description: json['description'] as String?,
    ),
    {'type': 'video'} => Video(
      json['poster'] as String?,
      width: json['width'] as int?,
      height: json['height'] as int?,
      sources: _sourcesFrom(json['sources']),
      duration: _durationFrom(json['duration']),
      isGif: json['gif'] as bool? ?? false,
      id: json['id'] as String?,
      description: json['description'] as String?,
    ),
    _ => null,
  };

  static List<Media> listFromJson(dynamic json) => (json as List<dynamic>? ?? const []).map(fromJson).nonNulls.toList();
}

class Photo extends Media {
  final String url;

  /// The addresses of its other sizes, by the names of the quality setting, when its network lists them.
  final Map<String, String> sizes;

  const Photo(this.url, {super.width, super.height, this.sizes = const {}, super.description});

  @override
  String get pictureUrl => url;

  @override
  Json toJson() => withoutNulls({
    'type': 'photo',
    'url': url,
    'width': width,
    'height': height,
    if (sizes.isNotEmpty) 'sizes': sizes,
    'description': description,
  });
}

class Video extends Media {
  @override
  final String? pictureUrl;
  final List<MediaSource> sources;
  final Duration? duration;

  /// Whether it plays on its own, silently and on a loop.
  final bool isGif;

  /// Tells apart the videos that no post holds, such as those of an article.
  final String? id;

  const Video(
    this.pictureUrl, {
    super.width,
    super.height,
    required this.sources,
    this.duration,
    this.isGif = false,
    this.id,
    super.description,
  });

  @override
  Json toJson() => withoutNulls({
    'type': 'video',
    'poster': pictureUrl,
    'width': width,
    'height': height,
    'sources': sources.map((source) => source.toJson()).toList(),
    'duration': duration?.inMilliseconds,
    if (isGif) 'gif': true,
    'id': id,
    'description': description,
  });
}

/// A file or a stream of a video.
class MediaSource {
  final String url;
  final String? contentType;
  final int? bitrate;

  const MediaSource(this.url, {this.contentType, this.bitrate});

  Json toJson() => withoutNulls({'url': url, 'contentType': contentType, 'bitrate': bitrate});
}

List<MediaSource> _sourcesFrom(dynamic json) => [
  for (final source in jsonObjects(json))
    if (source['url'] case final String url)
      MediaSource(url, contentType: source['contentType'] as String?, bitrate: source['bitrate'] as int?),
];

Duration? _durationFrom(dynamic milliseconds) => milliseconds is int ? Duration(milliseconds: milliseconds) : null;

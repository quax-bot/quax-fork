import 'package:dart_twitter_api/twitter_api.dart';

typedef Json = Map<String, dynamic>;

Iterable<Json> jsonObjects(dynamic list) => (list as List<dynamic>? ?? const []).whereType<Json>();

/// The size of a media, the same in every format of X.
Sizes sameSizes({int? width, int? height}) {
  final size = Size()
    ..w = width ?? 1
    ..h = height ?? 1;
  return Sizes()
    ..thumb = size
    ..small = size
    ..medium = size
    ..large = size;
}

/// A link in a text or a description, with the entity X uses for it.
Url linkEntity(String shown, String? url, List<int> indices) => Url()
  ..url = url
  ..expandedUrl = url
  ..displayUrl = shown
  ..indices = indices;

/// The card [name] of X for a link. X leaves the picture out when it has no url.
Json linkCard(String name, String url, {String? title, String? description, String? site, required Json picture}) {
  Json text(String? value) => {'string_value': value};
  return {
    'name': name,
    'url': url,
    'binding_values': {
      'title': text(title == null || title.isEmpty ? url : title),
      'description': text(description),
      'vanity_url': text(site),
      if (picture['url'] != null)
        for (final size in const ['', '_small', '_large', '_x_large'])
          'thumbnail_image$size': {'image_value': picture},
    },
  };
}

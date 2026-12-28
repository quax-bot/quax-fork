import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/client/client.dart';

/// Adds to [tweet] what comes with the text of a Bluesky post: photos, a video, a link or a quoted post.
void addBlueskyEmbed(TweetWithCard tweet, Json embed) {
  switch (embed[r'$type']) {
    case 'app.bsky.embed.images#view':
      _setMedia(tweet, jsonObjects(embed['images']).map(_photo));
    case 'app.bsky.embed.gallery#view':
      _setMedia(tweet, jsonObjects(embed['items']).map(_photo));
    case 'app.bsky.embed.video#view':
      _setMedia(tweet, [_video(embed)]);
    case 'app.bsky.embed.external#view':
      tweet.card = _linkCard(embed['external'] as Json? ?? const {});
    case 'app.bsky.embed.record#view':
      _setQuote(tweet, embed['record'] as Json? ?? const {});
    case 'app.bsky.embed.recordWithMedia#view':
      if (embed['media'] case final Json media) addBlueskyEmbed(tweet, media);
      _setQuote(tweet, embed['record']?['record'] as Json? ?? const {});
  }
}

void _setMedia(TweetWithCard tweet, Iterable<Media?> media) =>
    tweet.extendedEntities = Entities()..media = media.nonNulls.toList();

Sizes _sizes(Json? aspectRatio) {
  final size = Size()
    ..w = aspectRatio?['width'] as int? ?? 1
    ..h = aspectRatio?['height'] as int? ?? 1;
  return Sizes()
    ..thumb = size
    ..small = size
    ..medium = size
    ..large = size;
}

Media? _photo(Json image) {
  final url = image['fullsize'] as String?;
  if (url == null) return null;
  return Media()
    ..type = 'photo'
    ..mediaUrlHttps = url
    ..sizes = _sizes(image['aspectRatio'] as Json?);
}

Media? _video(Json video) {
  final playlist = video['playlist'] as String?;
  final thumbnail = video['thumbnail'] as String?;
  if (playlist == null) return null;
  final ratio = video['aspectRatio'] as Json?;
  return Media()
    ..type = video['presentation'] == 'gif' ? 'animated_gif' : 'video'
    ..mediaUrlHttps = thumbnail ?? ''
    ..sizes = _sizes(ratio)
    ..videoInfo = (VideoInfo()
      ..aspectRatio = [ratio?['width'] as int? ?? 1, ratio?['height'] as int? ?? 1]
      ..variants = [
        Variant()
          ..contentType = 'application/x-mpegURL'
          ..url = playlist,
        ?_originalVideo(playlist, video['cid'] as String?),
      ]);
}

/// The file the author uploaded. It has no bitrate, so it is only used for downloads.
Variant? _originalVideo(String playlist, String? cid) {
  final did = Uri.tryParse(playlist)?.pathSegments.where((part) => part.startsWith('did:')).firstOrNull;
  if (did == null || cid == null) return null;
  return Variant()
    ..contentType = 'video/mp4'
    ..url = Uri.https('bsky.social', '/xrpc/com.atproto.sync.getBlob', {'did': did, 'cid': cid}).toString();
}

/// The card X draws for a link, with or without its picture.
Json? _linkCard(Json external) {
  final uri = external['uri'] as String?;
  if (uri == null) return null;
  final title = external['title'] as String? ?? '';
  final thumb = external['thumb'] as String?;
  Json text(String? value) => {'string_value': value};
  return {
    'name': 'summary_large_image',
    'url': uri,
    'binding_values': {
      'title': text(title.isEmpty ? uri : title),
      'description': text(external['description'] as String?),
      'vanity_url': text(Uri.tryParse(uri)?.host),
      if (thumb != null)
        for (final size in const ['', '_small', '_large', '_x_large'])
          'thumbnail_image$size': {
            // Bluesky does not send the size of the picture: this is the ratio sites make theirs for
            'image_value': {'url': thumb, 'width': 1200, 'height': 630},
          },
    },
  };
}

void _setQuote(TweetWithCard tweet, Json record) {
  switch (record[r'$type']) {
    case 'app.bsky.embed.record#viewRecord':
      tweet
        ..isQuoteStatus = true
        ..quotedStatusIdStr = record['uri'] as String?
        ..quotedStatusWithCard = parseBlueskyPost(record);
    case 'app.bsky.embed.record#viewNotFound' ||
        'app.bsky.embed.record#viewBlocked' ||
        'app.bsky.embed.record#viewDetached':
      tweet.isQuoteStatus = true;
  }
}

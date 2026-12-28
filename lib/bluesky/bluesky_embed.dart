import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/bluesky/bluesky_ids.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/client/client.dart';

/// Adds to [tweet] what comes with the text of a Bluesky post: photos, a video, a link, a quoted post
/// or something else of Bluesky, like a feed.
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
  return _card(
    'summary_large_image',
    uri,
    title: external['title'] as String?,
    description: external['description'] as String?,
    site: Uri.tryParse(uri)?.host,
    // Bluesky does not send the size of the picture: this is the ratio sites make theirs for
    picture: {'url': external['thumb'], 'width': 1200, 'height': 630},
  );
}

/// A card named [name] by X, which leaves the picture out when it has no url.
Json _card(String name, String url, {String? title, String? description, String? site, required Json picture}) {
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
    case 'app.bsky.feed.defs#generatorView':
      _setSharedCard(tweet, record, 'feed', title: record['displayName'], picture: record['avatar']);
    case 'app.bsky.graph.defs#listView':
      _setSharedCard(tweet, record, 'lists', title: record['name'], picture: record['avatar']);
    case 'app.bsky.graph.defs#starterPackViewBasic':
      _setSharedCard(tweet, record, 'starter-pack', title: record['record']?['name']);
    case 'app.bsky.labeler.defs#labelerView':
      final creator = record['creator'] as Json? ?? const {};
      _setSharedCard(tweet, record, 'labeler', title: creator['displayName'], picture: creator['avatar']);
  }
}

/// Shows the feed, the list, the starter pack or the moderation service a post shares as a link to its page.
void _setSharedCard(TweetWithCard tweet, Json record, String kind, {dynamic title, dynamic picture}) {
  final url = blueskySharedUrl(record['uri'] as String? ?? '', kind);
  if (url == null) return;
  final handle = record['creator']?['handle'] as String?;
  // A post with a link of its own keeps the card of that link
  tweet.card ??= _card(
    'summary',
    url,
    title: title as String?,
    site: handle == null ? null : '@$handle',
    picture: {'url': picture, 'width': 1, 'height': 1},
  );
}

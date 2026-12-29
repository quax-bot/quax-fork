import 'package:quax/bluesky/bluesky_ids.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/json.dart';

/// What comes with the text of a Bluesky post: its media, and a link, a quoted post or something else of Bluesky.
typedef BlueskyEmbed = ({List<Media> media, List<Attachment> attachments});

const BlueskyEmbed _nothing = (media: [], attachments: []);

BlueskyEmbed readBlueskyEmbed(dynamic embed) => switch (embed is Json ? embed[r'$type'] : null) {
  'app.bsky.embed.images#view' => _mediaOnly(jsonObjects(embed['images']).map(_photo)),
  'app.bsky.embed.gallery#view' => _mediaOnly(jsonObjects(embed['items']).map(_photo)),
  'app.bsky.embed.video#view' => _mediaOnly([_video(embed as Json)]),
  'app.bsky.embed.external#view' => (media: const [], attachments: [?_linkPreview(embed['external'])]),
  'app.bsky.embed.record#view' => (media: const [], attachments: [?_recordOf(embed['record'])]),
  'app.bsky.embed.recordWithMedia#view' => _withRecord(readBlueskyEmbed(embed['media']), embed['record']?['record']),
  _ => _nothing,
};

BlueskyEmbed _mediaOnly(Iterable<Media?> media) => (media: media.nonNulls.toList(), attachments: const []);

BlueskyEmbed _withRecord(BlueskyEmbed embed, dynamic record) =>
    (media: embed.media, attachments: [...embed.attachments, ?_recordOf(record)]);

Photo? _photo(Json image) {
  final url = image['fullsize'] as String?;
  final ratio = image['aspectRatio'];
  return url == null
      ? null
      : Photo(
          url,
          width: ratio?['width'] as int?,
          height: ratio?['height'] as int?,
          description: filledText(image['alt']),
        );
}

Video? _video(Json video) {
  final playlist = video['playlist'] as String?;
  final ratio = video['aspectRatio'];
  if (playlist == null) return null;
  return Video(
    video['thumbnail'] as String?,
    width: ratio?['width'] as int?,
    height: ratio?['height'] as int?,
    sources: [
      MediaSource(playlist, contentType: 'application/x-mpegURL'),
      ?_originalVideo(playlist, video['cid'] as String?),
    ],
    isGif: video['presentation'] == 'gif',
    description: filledText(video['alt']),
  );
}

/// The file the author uploaded. It has no bitrate, so it is only used for downloads.
MediaSource? _originalVideo(String playlist, String? cid) {
  final did = Uri.tryParse(playlist)?.pathSegments.where((part) => part.startsWith('did:')).firstOrNull;
  if (did == null || cid == null) return null;
  final url = Uri.https('bsky.social', '/xrpc/com.atproto.sync.getBlob', {'did': did, 'cid': cid});
  return MediaSource('$url', contentType: 'video/mp4');
}

LinkPreview? _linkPreview(dynamic external) {
  final url = external?['uri'] as String?;
  if (url == null) return null;
  final picture = external['thumb'] as String?;
  return LinkPreview(
    url: url,
    title: filledText(external['title']) ?? url,
    description: external['description'] as String?,
    site: Uri.tryParse(url)?.host,
    media: [
      // Bluesky does not send the size of the picture: this is the ratio sites make theirs for
      if (picture != null) Photo(picture, width: 1200, height: 630),
    ],
  );
}

/// The record a post shares: another post, or a feed, a list, a starter pack or a moderation service, which open on the
/// website.
Attachment? _recordOf(dynamic record) => switch (record is Json ? record[r'$type'] : null) {
  'app.bsky.embed.record#viewRecord' => Quote(parseBlueskyPost(record as Json)),
  'app.bsky.embed.record#viewNotFound' ||
  'app.bsky.embed.record#viewBlocked' ||
  'app.bsky.embed.record#viewDetached' => Quote(Post.unavailable(record['uri'] as String? ?? '')),
  'app.bsky.feed.defs#generatorView' => _sharedPreview(record, 'feed', record['displayName'], record['avatar']),
  'app.bsky.graph.defs#listView' => _sharedPreview(record, 'lists', record['name'], record['avatar']),
  'app.bsky.graph.defs#starterPackViewBasic' => _sharedPreview(record, 'starter-pack', record['record']?['name']),
  'app.bsky.labeler.defs#labelerView' => _sharedPreview(
    record,
    'labeler',
    record['creator']?['displayName'],
    record['creator']?['avatar'],
  ),
  _ => null,
};

LinkPreview? _sharedPreview(dynamic record, String kind, dynamic title, [dynamic picture]) {
  final url = blueskySharedUrl(record['uri'] as String? ?? '', kind);
  if (url == null) return null;
  final handle = record['creator']?['handle'] as String?;
  return LinkPreview(
    url: url,
    title: filledText(title) ?? url,
    site: handle == null ? null : '@$handle',
    media: [if (picture is String) Photo(picture, width: 1, height: 1)],
    isSmall: true,
  );
}

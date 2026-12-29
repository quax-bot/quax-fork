import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/json.dart';

List<Media> mastodonMediaOf(Json status) =>
    jsonObjects(status['media_attachments']).map(_mediaOf).nonNulls.toList();

/// What comes with the text and the media of [status]: a poll, a link, a quoted post and the files it cannot show.
List<Attachment> mastodonAttachmentsOf(Json status) => [
  ?_quoteOf(status['quote']),
  ?_pollOf(status['poll']),
  ?_linkPreview(status['card']),
  ...jsonObjects(
    status['media_attachments'],
  ).where((attachment) => _mediaOf(attachment) == null).map(_filePreview).nonNulls,
];

Media? _mediaOf(Json attachment) {
  final url = attachment['url'] as String?;
  final type = attachment['type'];
  if (url == null || !const {'image', 'video', 'gifv'}.contains(type)) return null;
  final original = attachment['meta']?['original'];
  final size = original ?? attachment['meta']?['small'];
  final width = size?['width'] as int?;
  final height = size?['height'] as int?;
  final description = filledText(attachment['description']);
  return type == 'image'
      ? Photo(url, width: width, height: height, description: description)
      : Video(
          attachment['preview_url'] as String?,
          width: width,
          height: height,
          sources: [MediaSource(url, contentType: 'video/mp4', bitrate: original?['bitrate'] as int?)],
          isGif: type == 'gifv',
          description: description,
        );
}

Poll? _pollOf(dynamic poll) {
  final choices = jsonObjects(poll is Json ? poll['options'] : null);
  if (choices.isEmpty) return null;
  return Poll(
    [
      for (final choice in choices)
        (label: choice['title'] as String? ?? '', votes: choice['votes_count'] as int?, picture: null),
    ],
    endsAt: DateTime.tryParse(poll['expires_at'] as String? ?? ''),
    voters: poll['multiple'] == true ? poll['voters_count'] as int? : null,
  );
}

LinkPreview? _linkPreview(dynamic card) {
  final url = card is Json ? card['url'] as String? : null;
  if (url == null) return null;
  final picture = card['image'] as String?;
  return LinkPreview(
    url: url,
    title: filledText(card['title']) ?? url,
    description: card['description'] as String?,
    site: filledText(card['provider_name']) ?? Uri.tryParse(url)?.host,
    media: [
      if (picture != null) Photo(picture, width: _sizeOr(card['width'], 1200), height: _sizeOr(card['height'], 630)),
    ],
  );
}

int _sizeOr(dynamic size, int other) => size is int && size > 0 ? size : other;

/// A sound, or a file the server did not copy, opens as a link.
LinkPreview? _filePreview(Json file) {
  final url = file['url'] as String? ?? file['remote_url'] as String?;
  return url == null
      ? null
      : LinkPreview(
          url: url,
          title: filledText(file['description']) ?? url,
          site: Uri.tryParse(url)?.host,
          isSmall: true,
        );
}

/// A quoted post may be deleted, or its author may refuse the quote.
Quote? _quoteOf(dynamic quote) => switch (quote) {
  {'quoted_status': final Json quoted} => Quote(parseMastodonPost(quoted)),
  Json() => const Quote(Post.unavailable('')),
  _ => null,
};

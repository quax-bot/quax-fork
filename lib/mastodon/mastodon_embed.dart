import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/client/client.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/network_json.dart';

/// Adds to [tweet] what comes with the text of [status]: media, a poll, a link or a quoted post.
void addMastodonEmbeds(TweetWithCard tweet, Json status) {
  final attachments = jsonObjects(status['media_attachments']);
  final media = attachments.map(_mediaOf).nonNulls.toList();
  if (media.isNotEmpty) tweet.extendedEntities = Entities()..media = media;
  tweet.card = _pollCard(status) ?? _linkCard(status['card']) ?? _fileCard(attachments);
  _setQuote(tweet, status['quote']);
}

Media? _mediaOf(Json attachment) {
  final url = attachment['url'] as String?;
  final type = attachment['type'];
  if (url == null || !const {'image', 'video', 'gifv'}.contains(type)) return null;
  final size = attachment['meta']?['original'] ?? attachment['meta']?['small'];
  final width = size?['width'] as int?;
  final height = size?['height'] as int?;
  final media = Media()
    ..type = switch (type) {
      'gifv' => 'animated_gif',
      'video' => 'video',
      _ => 'photo',
    }
    ..mediaUrlHttps = type == 'image' ? url : attachment['preview_url'] as String? ?? ''
    ..sizes = sameSizes(width: width, height: height);
  if (type == 'image') return media;
  return media
    ..videoInfo = (VideoInfo()
      ..aspectRatio = [width ?? 1, height ?? 1]
      ..variants = [
        Variant()
          ..bitrate = attachment['meta']?['original']?['bitrate'] as int?
          ..contentType = 'video/mp4'
          ..url = url,
      ]);
}

Json? _pollCard(Json status) {
  final poll = status['poll'];
  if (poll is! Json) return null;
  final choices = jsonObjects(poll['options']).toList();
  if (choices.isEmpty) return null;
  Json text(Object? value) => {'string_value': '${value ?? ''}'};
  return {
    'name': 'poll${choices.length}choice_text_only',
    'url': status['url'],
    'binding_values': {
      for (final (index, choice) in choices.indexed) ...{
        'choice${index + 1}_label': text(choice['title']),
        // A server can hide the votes until the end
        'choice${index + 1}_count': text(choice['votes_count'] ?? 0),
      },
      // A poll can stay open forever
      if (poll['expires_at'] != null) 'end_datetime_utc': text(poll['expires_at']),
    },
  };
}

Json? _linkCard(dynamic card) {
  final url = card is Json ? card['url'] as String? : null;
  if (url == null) return null;
  final site = card['provider_name'] as String?;
  return linkCard(
    'summary_large_image',
    url,
    title: card['title'] as String?,
    description: card['description'] as String?,
    site: site == null || site.isEmpty ? Uri.tryParse(url)?.host : site,
    picture: {'url': card['image'], 'width': _sizeOr(card['width'], 1200), 'height': _sizeOr(card['height'], 630)},
  );
}

int _sizeOr(dynamic size, int other) => size is int && size > 0 ? size : other;

/// A sound, or a file the server did not copy, opens as a link.
Json? _fileCard(Iterable<Json> attachments) {
  final file = attachments.where((attachment) => _mediaOf(attachment) == null).firstOrNull;
  final url = file?['url'] as String? ?? file?['remote_url'] as String?;
  if (url == null) return null;
  return linkCard(
    'summary',
    url,
    title: file?['description'] as String?,
    site: Uri.tryParse(url)?.host,
    picture: const {},
  );
}

void _setQuote(TweetWithCard tweet, dynamic quote) {
  if (quote is! Json) return;
  tweet.isQuoteStatus = true;
  final quoted = quote['quoted_status'];
  // A quoted post may be deleted, or its author may refuse the quote
  if (quoted is! Json) return;
  tweet
    ..quotedStatusIdStr = mastodonPostId('${quoted['id']}')
    ..quotedStatusWithCard = parseMastodonPost(quoted);
}

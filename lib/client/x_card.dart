import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:quax/client/x_media.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/utils/json.dart';

/// The cards only X has, which it draws itself. Any other card it cannot read keeps the name X gives it.
abstract final class XAttachment {
  static const broadcast = 'broadcast';
  static const space = 'audiospace';
  static const grokShare = 'grok_share';
  static const community = 'community_details';
}

final _log = Logger('x_card');

final _pollName = RegExp(r'^poll\d+choice_|:poll_choice_images$');

/// Reads the [card] of a post. [expand] gives the page a link of the post leads to. Null when there is nothing to show.
Attachment? cardOfX(Json card, String? Function(String? link) expand) {
  try {
    return _cardOf(card, expand);
  } catch (error, stackTrace) {
    // The post and the ones around it can still be read
    _log.warning('Could not read the card ${card['name']}', error, stackTrace);
    return NativeAttachment('${card['name']}', const {});
  }
}

Attachment? _cardOf(Json card, String? Function(String? link) expand) {
  final name = card['name'] as String? ?? '';
  final values = _valuesOf(card['binding_values']);
  final url = expand(card['url'] as String?);
  return switch (name) {
        'summary' || 'player' => _preview(values, url, ['thumbnail_image', 'player_image'], isSmall: true),
        'summary_large_image' => _preview(values, url, ['thumbnail_image']),
        // https://twitter.com/CMEGroup/status/1573288572647612416
        'promo_website' => _preview(values, _text(values, 'website_url'), ['promo_image']),
        // https://twitter.com/Erdoanz11/status/1573765738032152577
        '745291183405076480:live_event' => _eventPreview(values),
        // https://twitter.com/KwasiKwarteng/status/1573229010779516929
        '745291183405076480:broadcast' => NativeAttachment(XAttachment.broadcast, values),
        '3691233323:audiospace' => NativeAttachment(XAttachment.space, values, url: url),
        'unified_card' => _unifiedCard(values, url),
        _ when _pollName.hasMatch(name) => _poll(values),
        _ => null,
      } ??
      (_isAppAd(values) ? null : NativeAttachment(name, values));
}

/// X sends the values as a list, and the posts saved by QuaX hold them by key.
Json _valuesOf(dynamic values) => values is Json
    ? values
    : {for (final entry in jsonObjects(values)) entry['key'] as String? ?? '': entry['value']};

String? _text(Json values, String key) => values[key]?['string_value'] as String?;

LinkPreview? _preview(Json values, String? url, List<String> pictureKeys, {bool isSmall = false}) {
  final title = _text(values, 'title');
  if (url == null || title == null) return null;
  return LinkPreview(
    url: url,
    title: title,
    description: isSmall ? null : _text(values, 'description'),
    site: _text(values, 'vanity_url'),
    media: [?pictureKeys.map((key) => _picture(values, key)).nonNulls.firstOrNull],
    isSmall: isSmall,
  );
}

LinkPreview? _eventPreview(Json values) => switch ((_text(values, 'card_url'), _text(values, 'event_title'))) {
  (final url?, final title?) => LinkPreview(
    url: url,
    title: title,
    site: _text(values, 'event_subtitle'),
    media: [?_picture(values, 'event_thumbnail')],
  ),
  _ => null,
};

/// The picture of [key]. X names its sizes apart from those of the photos.
Photo? _picture(Json values, String key) {
  final images = {
    for (final (size, suffix) in const [
      ('thumb', '_small'),
      ('medium', '_large'),
      ('large', '_x_large'),
      ('orig', ''),
    ])
      if (values['$key$suffix']?['image_value'] case final Json image when image['url'] is String) size: image,
  };
  final shown = images['medium'] ?? images.values.firstOrNull;
  if (shown == null) return null;
  return Photo(
    shown['url'] as String,
    width: shown['width'] as int?,
    height: shown['height'] as int?,
    sizes: images.map((size, image) => MapEntry(size, image['url'] as String)),
  );
}

Poll? _poll(Json values) {
  final choices = <PollChoice>[];
  for (var number = 1; _text(values, 'choice${number}_label') != null; number++) {
    choices.add((
      label: _text(values, 'choice${number}_label')!,
      votes: int.tryParse(_text(values, 'choice${number}_count') ?? ''),
      picture: _choicePicture(values, 'choice${number}_image'),
    ));
  }
  if (choices.isEmpty) return null;
  return Poll(choices, endsAt: DateTime.tryParse(_text(values, 'end_datetime_utc') ?? ''));
}

/// Unlike the other pictures, those of a poll open full screen.
Photo? _choicePicture(Json values, String key) {
  final picture = _picture(values, key);
  final original = values['${key}_original']?['image_value']?['url'] as String?;
  if (picture == null || original == null) return picture;
  return Photo(
    picture.url,
    width: picture.width,
    height: picture.height,
    sizes: {...picture.sizes, 'orig': original},
  );
}

Json? _unified(Json values) {
  final json = _text(values, 'unified_card');
  final card = json == null ? null : jsonDecode(json);
  return card is Json ? card : null;
}

/// Ad to install an app, eg https://x.com/grok/status/2114225197637070993
bool _isAppAd(Json values) => _unified(values)?['type'] == 'video_app';

Attachment? _unifiedCard(Json values, String? url) {
  final card = _unified(values);
  final objects = card?['component_objects'];
  return switch (card?['type']) {
    'image_website' => _websitePreview(card!, 'browser_1', [objects?['media_1']?['data']]),
    // https://twitter.com/yenisafak/status/1560244349451096064
    'video_website' => _websitePreview(card!, 'browser_with_docked_media_1', [objects?['media_1']?['data']]),
    // https://x.com/UEFA/status/2082854732020760880
    'image_carousel_website' => _websitePreview(
      card!,
      'browser_1',
      jsonObjects(objects?['swipeable_media_1']?['data']?['media_list']),
    ),
    // Some cards have no type of their own, but that of what they hold
    null => switch (objects?['details_1']?['type']) {
      final String kind when const {XAttachment.grokShare, XAttachment.community}.contains(kind) => NativeAttachment(
        kind,
        card!,
        url: url,
      ),
      _ => null,
    },
    _ => null,
  };
}

/// The ad of a website.
LinkPreview? _websitePreview(Json card, String destination, Iterable<dynamic> mediaRefs) {
  final url = card['destination_objects']?[destination]?['data']?['url_data']?['url'] as String?;
  final details = card['component_objects']?['details_1']?['data'];
  final title = details?['title']?['content'] as String?;
  final media = [
    for (final ref in mediaRefs)
      if (card['media_entities']?[ref?['id']] case final Json entity) ?mediaOfX(entity),
  ];
  if (url == null || title == null || media.isEmpty) return null;
  return LinkPreview(
    url: url,
    title: title,
    site: details?['subtitle']?['content'] as String?,
    media: media,
  );
}

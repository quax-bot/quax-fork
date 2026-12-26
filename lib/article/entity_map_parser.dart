import 'dart:convert';

import 'package:dart_twitter_api/twitter_api.dart';

import 'package:quax/article/article_entities.dart';
import 'package:quax/utils/iterables.dart';

class EntityMapParser {
  static Map<int, EntityValue> parse(dynamic json, List<dynamic> mediaEntitiesJson) {
    final List<dynamic> entityList;

    if (json is String) {
      final decoded = jsonDecode(json);
      if (decoded is Map<String, dynamic>) {
        entityList = (decoded['entityMap'] as List<dynamic>? ?? <dynamic>[]);
      } else if (decoded is List<dynamic>) {
        entityList = decoded;
      } else {
        return <int, EntityValue>{};
      }
    } else if (json is Map<String, dynamic>) {
      entityList = (json['entityMap'] as List<dynamic>? ?? <dynamic>[]);
    } else if (json is List<dynamic>) {
      entityList = json;
    } else {
      return <int, EntityValue>{};
    }

    final result = <int, EntityValue>{};

    for (final item in entityList) {
      if (item is! Map<String, dynamic>) continue;

      final keyRaw = item['key'];
      final key = int.tryParse('$keyRaw');
      if (key == null) continue;

      final value = item['value'];
      if (value is! Map<String, dynamic>) continue;

      final type = (value['type'] ?? '').toString();
      final data = value['data'];

      if (data is! Map<String, dynamic>) continue;

      switch (type) {
        case 'MARKDOWN':
          final markdown = data['markdown']?.toString();
          if (markdown != null) {
            result[key] = MarkdownEntity(markdown: markdown);
          }
          break;

        case 'MEDIA':
          final media = _mediaOf(data, mediaEntitiesJson);
          if (media.isNotEmpty) result[key] = ArticleMediaEntity(media, caption: data['caption'] as String?);
          break;

        case 'TWEET':
          final id = data['tweetId']?.toString();
          if (id != null) result[key] = TweetEntity(id);
          break;

        case 'LINK':
          final url = data['url']?.toString();
          if (url != null) {
            result[key] = LinkEntity(url: url);
          }
          break;

        case 'DIVIDER':
          result[key] = const DividerEntity();
      }
    }

    return result;
  }

  static List<Media> _mediaOf(Map<String, dynamic> data, List<dynamic> mediaEntitiesJson) {
    final items = data['mediaItems'];
    if (items is! List) return const [];
    return items
        .map((item) => mediaEntitiesJson.firstWhereOrNull((media) => media['media_id'] == item['mediaId']))
        .map((media) => parseArticleMedia(media?['media_info'] as Map<String, dynamic>?))
        .nonNulls
        .toList();
  }
}

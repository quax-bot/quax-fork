import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_article.dart';
import 'package:quax/post/article.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post_text.dart';

void main() {
  Map<String, dynamic> entity(String key, String type, Map<String, dynamic> data) => {
        'key': key,
        'value': {'type': type, 'data': data}
      };

  /// The article whose only text refers to the entity 0 with its first letter, to the entity 1 with its second one…
  Article parse(Object entityMap, {List<dynamic> media = const []}) => articleOfX({
        'content_state': {
          'blocks': [
            {
              'type': 'unstyled',
              'text': 'abc',
              'entityRanges': [
                for (var key = 0; key < 3; key++) {'key': key, 'offset': key, 'length': 1}
              ],
            }
          ],
          'entityMap': entityMap,
        },
        'media_entities': media,
      });

  List<LinkPart> linksOf(Article article) =>
      article.blocks.whereType<TextBlock>().single.text.parts.whereType<LinkPart>().toList();

  /// What the entities add to the article besides its text.
  List<ArticleBlock> blocksOf(Article article) => article.blocks.where((block) => block is! TextBlock).toList();

  group('The entities of an article', () {
    test('Should read the entity types that are not media, using their key as a number', () {
      final result = parse({
        'entityMap': [
          entity('0', 'MARKDOWN', {'markdown': '**bold**'}),
          entity('1', 'LINK', {'url': 'https://example.org'}),
          entity('2', 'DIVIDER', {}),
        ]
      });

      expect(blocksOf(result), [isA<CodeBlock>(), isA<DividerBlock>()],
          reason: 'The type field should decide which block is built: MARKDOWN holds a code block, and DIVIDER '
              'carries no data at all, so an empty data object should still build one');
      expect(linksOf(result).map((link) => (link.text, link.url)), [('b', 'https://example.org')],
          reason: 'A LINK entity is what makes the text tappable. Its key arrives as text but indexes into the '
              'article by number');
    });

    test('Should read an entity map that is still a JSON string', () {
      final result = parse(jsonEncode({
        'entityMap': [
          entity('0', 'MARKDOWN', {'markdown': 'hi'})
        ]
      }));

      expect(blocksOf(result), [isA<CodeBlock>()],
          reason: 'X sends this field as a JSON string for some articles and as a normal object '
              'for others, so both forms should be accepted');
    });

    test('Should give no entity when the value is neither a list nor an object', () {
      late final Article result;
      expect(() => result = parse('"just a string"'), returnsNormally,
          reason: 'An entity map we cannot read should not take the whole article screen down');
      expect([...blocksOf(result), ...linksOf(result)], isEmpty,
          reason: 'An entity map we cannot read should give an article with no entities, rather '
              'than take the whole article screen down');
    });

    test('Should skip a broken entry and keep the other ones', () {
      final result = parse({
        'entityMap': [
          {'key': 'not-a-number', 'value': {}},
          entity('1', 'LINK', {'url': 'https://example.org'}),
        ]
      });

      expect(linksOf(result).map((link) => link.text), ['b'],
          reason: 'One broken entity should not cost the reader every other entity of the '
              'article. Only the broken one should be dropped, and the good one should keep its '
              'own key');
    });

    test('Should skip a media entity whose id is not in the tweet media list', () {
      late final Article result;
      expect(
          () => result = parse({
                'entityMap': [
                  entity('0', 'MEDIA', {
                    'mediaItems': [
                      {'mediaId': 'absent'}
                    ]
                  }),
                  entity('1', 'LINK', {'url': 'https://example.org'}),
                ]
              }, media: [
                {'media_id': 'present', 'media_info': {}}
              ]),
          returnsNormally,
          reason: 'An article can name a media id the tweet does not carry, so that entity should '
              'be skipped like any other entry that cannot be read. Throwing stops the whole '
              'article from opening over one missing image');

      expect(blocksOf(result), isEmpty,
          reason: 'A media entity we cannot resolve should be left out of the result');
      expect(linksOf(result), hasLength(1),
          reason: 'The entities after the one we cannot read should still be parsed');
    });

    test('Should read every photo of a group, with its size and its caption', () {
      Map<String, dynamic> photo(String id, int width) => {
            'media_id': id,
            'media_info': {
              '__typename': 'ApiImage',
              'original_img_url': 'https://pbs.twimg.com/media/$id.jpg',
              'original_img_width': width,
              'original_img_height': 100,
            }
          };
      final result = parse([
        entity('0', 'MEDIA', {
          'caption': 'Two dogs',
          'mediaItems': [
            {'mediaId': 'a'},
            {'mediaId': 'b'}
          ]
        })
      ], media: [photo('b', 300), photo('a', 200)]);

      final group = blocksOf(result).single as MediaBlock;
      expect(group.media.map((media) => media.pictureUrl),
          ['https://pbs.twimg.com/media/a.jpg', 'https://pbs.twimg.com/media/b.jpg'],
          reason: 'No photo of the group should be lost, and they should keep their order');
      expect(group.media.map((media) => media.width), [200, 300],
          reason: 'The size X gives keeps the room of a photo while it loads');
      expect(group.caption, 'Two dogs', reason: 'The caption explains the photos');
    });

    test('Should read a video with its cover, its streams and its length', () {
      final result = parse([
        entity('0', 'MEDIA', {
          'mediaItems': [
            {'mediaId': 'v'}
          ]
        })
      ], media: [
        {
          'media_id': 'v',
          'media_info': {
            '__typename': 'ApiVideo',
            'aspect_ratio': {'numerator': 16, 'denominator': 9},
            'duration_millis': 16600,
            'preview_image': {
              'original_img_url': 'https://pbs.twimg.com/cover.jpg',
              'original_img_width': 1920,
              'original_img_height': 1080,
            },
            'variants': [
              {'bit_rate': 256000, 'content_type': 'video/mp4', 'url': 'https://video.twimg.com/v.mp4'}
            ],
          }
        }
      ]);

      final video = (blocksOf(result).single as MediaBlock).media.single;
      expect(video, isA<Video>(), reason: 'A video should be played, not shown as a photo');
      expect(video.pictureUrl, 'https://pbs.twimg.com/cover.jpg', reason: 'The cover shows before it plays');
      expect(video.aspectRatio, 16 / 9, reason: 'The player takes the shape of the video');
      expect((video as Video).duration, const Duration(milliseconds: 16600), reason: 'The player shows how long the video is');
      expect(video.sources.single.url, 'https://video.twimg.com/v.mp4', reason: 'The stream is what plays');
    });
  });

  group('articleOfX()', () {
    test('Should keep the size of a cover that is not 5:2', () {
      final cover = articleOfX({
        'cover_media': {
          'media_info': {
            'original_img_url': 'https://pbs.twimg.com/cover.jpg',
            'original_img_width': 1672,
            'original_img_height': 941,
          }
        }
      }).cover!;

      expect([cover.width, cover.height], [1672, 941],
          reason: 'A cover in a box of another shape has empty bands on its sides');
    });
  });
}

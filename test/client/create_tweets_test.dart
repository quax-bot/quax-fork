import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/utils/json.dart';

/// The answer of a profile whose timeline holds [entry].
Json _profileWith(Json entry) => {
      'data': {
        'user': {
          'result': {
            'timeline': {
              'timeline': {
                'instructions': [
                  {
                    'type': 'TimelineAddEntries',
                    'entries': [entry],
                  },
                ],
              },
            },
          },
        },
      },
    };

/// The result of a post X can show, or nothing.
Json _content({required bool isShown}) => {
      'itemContent': {
        'tweet_results': isShown
            ? {
                'result': {
                  'rest_id': '1',
                  'legacy': {'id_str': '1', 'full_text': 'Hello'},
                },
              }
            : <String, dynamic>{},
      },
    };

void main() {
  group('parseUserPosts()', () {
    List<String> read(Json entry) =>
        parseUserPosts(_profileWith(entry), withPinned: true).conversations.map((one) => one.id).toList();

    test('Should skip a photo grid item whose tweet_results is empty', () {
      Json grid({required bool isShown}) => {
            'entryId': 'profile-photo-grid-0',
            'content': {
              'items': [
                {'item': _content(isShown: isShown)},
              ],
            },
          };

      expect(read(grid(isShown: true)), ['1'], reason: 'A post of the grid should be read');
      expect(read(grid(isShown: false)), isEmpty,
          reason: 'X sends an empty tweet_results for a post it cannot show, which must not break the whole page');
    });

    test('Should skip a tweet entry whose tweet_results is empty', () {
      Json tweet({required bool isShown}) => {'entryId': 'tweet-1', 'content': _content(isShown: isShown)};

      expect(read(tweet(isShown: true)), ['1'], reason: 'A post of the timeline should be read');
      expect(read(tweet(isShown: false)), isEmpty,
          reason: 'An unavailable post in the timeline must be skipped rather than throw');
    });
  });
}

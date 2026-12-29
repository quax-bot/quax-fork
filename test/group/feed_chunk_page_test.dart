import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/x_feed_chunk.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/post/conversation.dart';

import '../fixture_client.dart';
import '../fixtures.dart';
import '../lists/pump_list.dart';
import '../subscriptions/fixtures.dart';

void main() {
  /// Asks a page of [chunk] after [cursor], answered with the recorded [page] of [operation]. Gives the requests
  /// sent and the page.
  Future<(List<Uri>, PostPage)> loadTimeline(FeedChunk chunk, String operation, String page, {String? cursor}) async {
    final sent = <Uri>[];
    Twitter.client = FixtureTwitterClient({operation: fixture(operation, page, unstable: true)}, requestedUris: sent);
    final answer = await chunk.load(cursor);
    return (sent, answer);
  }

  Map<String, dynamic> variablesOf(Uri uri) => jsonDecode(uri.queryParameters['variables']!);

  group('A community', () {
    final communityChunk = CommunityFeedChunk(followedCommunity('Flutter'));

    Future<(List<Uri>, PostPage)> load({String? cursor}) =>
        loadTimeline(communityChunk, 'CommunityTweetsTimeline', 'vars-a65415', cursor: cursor);

    test('Should load the latest posts of a community rather than search it', () async {
      final (sent, page) = await load();

      expect(
        sent.single.path,
        endsWith('/CommunityTweetsTimeline'),
        reason: 'X cannot search the posts of a community',
      );
      expect(
        variablesOf(sent.single)['communityId'],
        communityChunk.community.id,
        reason: 'The timeline should be the one of the community followed',
      );
      expect(
        variablesOf(sent.single)['rankingMode'],
        'Recency',
        reason: 'A feed shows the latest posts, not the top ones',
      );
      expect(page.conversations, isNotEmpty, reason: 'The posts of the community should fill the chunk');
    });

    test('Should end at a page that leads to itself', () async {
      final (_, first) = await load();

      final (_, again) = await load(cursor: first.nextCursor);

      expect(first.nextCursor, isNotNull, reason: 'The first page has a next one');
      expect(again.nextCursor, isNull, reason: 'The feed would ask X the same page without end');
    });

    test('Should go on with the next posts of the community', () async {
      final (_, first) = await load();

      final (sent, _) = await load(cursor: first.nextCursor);

      expect(
        sent.single.path,
        endsWith('/CommunityTweetsTimeline'),
        reason: 'The next page comes from the community too',
      );
      expect(variablesOf(sent.single)['cursor'], first.nextCursor,
          reason: 'The next page starts where the first one ended');
    });
  });

  group('A list', () {
    final listChunk = ListFeedChunk(
      ListSubscription.fromList(recordedList),
      (includeReplies: false, includeReposts: false),
    );

    test('Should give the posts X finds for a list', () async {
      final (sent, page) = await loadTimeline(
        listChunk,
        'SearchTimeline',
        'list-$recordedListId-filter-replies-filter-retweets',
      );

      expect(
        variablesOf(sent.single)['rawQuery'],
        listChunk.query,
        reason: 'The chunk should search the list with the filters of the group',
      );
      expect(page.conversations, isNotEmpty, reason: 'The posts of the list should fill the chunk');
    });

    test('Should end at an empty page, whatever cursor X sent', () async {
      final recorded = fixture('SearchTimeline', 'list-$recordedListId-filter-replies-filter-retweets', unstable: true);
      final empty = {
        'data': {
          'search_by_raw_query': {
            'search_timeline': {
              'timeline': {
                'instructions': [
                  {
                    'type': 'TimelineAddEntries',
                    'entries': [
                      {
                        'entryId': 'cursor-bottom-0',
                        'content': {'cursorType': 'Bottom', 'value': 'fresh'},
                      },
                    ],
                  },
                ],
              },
            },
          },
        },
      };
      Twitter.client = FixtureTwitterClient({'SearchTimeline': answering(recorded, empty)});

      expect((await Twitter.searchPosts(listChunk.query)).nextCursor, 'fresh', reason: 'X still sent a cursor');
      expect((await listChunk.load('previous')).nextCursor, isNull,
          reason: 'X answers the page after the last one with a new cursor, which would be asked forever');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_chunks.dart';
import 'package:quax/group/group_icon.dart';
import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_latest_posts.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/utils/json.dart';

import 'mastodon_fixtures.dart';

SubscriptionGroupGet _groupOf(int accounts, {bool includeRetweets = true}) => SubscriptionGroupGet(
  id: 'group',
  name: 'group',
  icon: defaultGroupIcon,
  subscriptions: [
    for (var i = 0; i < accounts; i++)
      UserSubscription(
        id: 'mastodon:$i',
        screenName: '$i@mastodon.social',
        name: '$i',
        profileImageUrlHttps: null,
        verified: false,
        createdAt: DateTime(2026),
        inFeed: true,
      ),
  ],
  includeReplies: false,
  includeRetweets: includeRetweets,
);

/// Plays the server, where each account has the number of posts of [counts], or 1.
class _Server {
  final counts = <String, int>{};
  late final List<Uri> sent = answerAsMastodon(_answer);

  Object _answer(Uri uri) {
    if (uri.path == '/api/v1/accounts') return uri.queryParametersAll['id[]']!.map(_account).toList();
    final id = uri.pathSegments[3];
    return [
      {...mastodonFixture('link') as Json, 'id': '9$id', 'account': _account(id)},
    ];
  }

  Json _account(String id) => {'id': id, 'acct': id, 'statuses_count': counts[id] ?? 1};
}

void main() {
  late _Server server;
  setUp(() {
    MastodonLatestPosts.forget();
    Mastodon.forgetQuota();
    addTearDown(Mastodon.forgetQuota);
    server = _Server()..sent;
  });

  Future<void> refresh(SubscriptionGroupGet group) =>
      Future.wait(feedChunksOf(group).map((chunk) => chunk.load(null)));

  test('Should only load again the accounts that posted since', () async {
    final group = _groupOf(50);
    await refresh(group);
    expect(server.sent, hasLength(50), reason: 'The first load has nothing to compare with');

    server.sent.clear();
    server.counts['3'] = 2;
    await refresh(group);

    expect(server.sent.where((uri) => uri.path == '/api/v1/accounts'), hasLength(2),
        reason: 'The server gives 40 accounts at a time');
    expect(server.sent.where((uri) => uri.path.endsWith('/statuses')).map((uri) => uri.pathSegments[3]), ['3'],
        reason: 'The others have nothing new');
  });

  test('Should stop before the server refuses, and leave requests to the pages the user opens', () async {
    final sent = answerAsMastodon(
      (uri) => server._answer(uri),
      headers: {'x-ratelimit-remaining': '40', 'x-ratelimit-reset': DateTime.now().add(const Duration(minutes: 5)).toUtc().toIso8601String()},
    );
    final [first, second] = feedChunksOf(_groupOf(2));
    await first.load(null);

    await expectLater(second.load(null), throwsA(isA<RateLimitedException>()), reason: 'The feeds used their part');
    await Mastodon.getThread('mastodon:post:3').then((_) {}, onError: (_) {});
    expect(sent.map((uri) => uri.path), contains('/api/v1/statuses/3'), reason: 'A post the user opens still loads');
  });

  test('Should follow the filters of the feed, and load the next pages', () async {
    final chunk = feedChunksOf(_groupOf(1, includeRetweets: false)).single;
    final page = await chunk.load(null);
    await chunk.load(page.nextCursor);

    expect(server.sent.first.queryParameters, containsPair('exclude_reblogs', 'true'), reason: 'The feed hides them');
    expect(server.sent.first.queryParameters, containsPair('exclude_replies', 'true'), reason: 'The feed hides them');
    expect(server.sent.last.queryParameters, containsPair('max_id', '90'), reason: 'The next page starts there');
  });

  test('Should search the posts by hashtag', () async {
    final sent = answerAsMastodon((_) => mastodonFixture('statuses'));
    await Mastodon.getTagPosts('#Climate change', onlyMedia: true);

    expect(sent.single.path, '/api/v1/timelines/tag/Climatechange', reason: 'Only the hashtags need no account');
    expect(sent.single.queryParameters, containsPair('only_media', 'true'), reason: 'The tab only shows media');
  });

  test('Should put the most popular posts of a hashtag first, two pages at a time', () async {
    Json post(int id, int likes, int boosts) => {
      ...(mastodonFixture('statuses') as List).first as Json,
      'id': '$id',
      'favourites_count': likes,
      'reblogs_count': boosts,
    };
    final sent = answerAsMastodon(
      (uri) => switch (uri.queryParameters['max_id']) {
        null => [post(9, 1, 0), post(8, 5, 0)],
        '8' => [post(7, 4, 4), post(6, 0, 0)],
        _ => [post(5, 99, 0)],
      },
    );
    final search = const MastodonNetwork().search;
    final page = await search.posts('#cats', SearchTab.top)(null);

    expect(search.tabs.first, SearchTab.top, reason: 'A search opens on the top posts, like on the other networks');
    expect(
      page.conversations.map((conversation) => mastodonNumber(conversation.id)),
      ['7', '8', '9', '6'],
      reason: 'The likes and the boosts count, over both pages',
    );
    expect(page.nextCursor, '6', reason: 'The next posts load once scrolled to');
    expect(sent, hasLength(2), reason: 'Each page takes the server seconds');
  });

  test('Should stop at the last posts of a hashtag', () async {
    final sent = answerAsMastodon(
      (uri) => uri.queryParameters.containsKey('max_id') ? const <Json>[] : mastodonFixture('statuses'),
    );
    final page = await const MastodonNetwork().search.posts('#cats', SearchTab.top)(null);

    expect(page.nextCursor, isNull, reason: 'Nothing is left to load');
    expect(sent, hasLength(2), reason: 'An empty page ends the hashtag');
  });

  test('Should read the next page of the follows in the links', () async {
    answerAsMastodon((_) => mastodonFixture('accounts'), headers: {
      'link': '<https://mastodon.social/api/v1/accounts/1/following?limit=40&max_id=12>; rel="next", '
          '<https://mastodon.social/api/v1/accounts/1/following?limit=40&since_id=99>; rel="prev"',
    });
    expect((await Mastodon.getFollows('mastodon:1', following: true)).nextCursor, '12', reason: 'The list goes on');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunk_page.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/utils/urls.dart';

import '../subscriptions/fixtures.dart';
import 'bluesky_fixtures.dart';

UserSubscription _onBluesky(String name) => UserSubscription(
  id: 'did:plc:$name',
  screenName: '$name.bsky.social',
  name: name,
  profileImageUrlHttps: null,
  verified: false,
  createdAt: DateTime(2026),
  inFeed: true,
);

SubscriptionGroupGet _group(List<Subscription> subscriptions, {bool includeRetweets = true}) => SubscriptionGroupGet(
  id: 'group',
  name: 'group',
  icon: defaultGroupIcon,
  subscriptions: subscriptions,
  includeReplies: true,
  includeRetweets: includeRetweets,
);

void main() {
  test('Should load X and Bluesky apart in the same group', () {
    final chunks = feedChunksOf(_group([account('alice'), _onBluesky('bob'), _onBluesky('carol')]));

    expect(chunks, hasLength(2), reason: 'X searches its account, and Bluesky sends its own');
    expect((chunks.first as SharedSearchFeedChunk).query, isNot(contains('bsky')),
        reason: 'X should not search for accounts it does not have');
    expect((chunks.last as BlueskyFeedChunk).accounts, hasLength(2), reason: 'Both Bluesky accounts load together');
  });

  test('Should go on from the cursor of Bluesky', () async {
    final sent = answerAsBluesky({'app.bsky.feed.getAuthorFeed': blueskyFixture('feed')});
    final chunk = feedChunksOf(_group([_onBluesky('bob')])).single;

    final page = await fetchChunkPage(chunk, null);
    await fetchChunkPage(chunk, page.cursorBottom);

    expect(page.chains, isNotEmpty, reason: 'The posts should show in the feed');
    expect(sent.last.queryParameters['cursor'], page.cursorBottom, reason: 'The next page starts where this one ends');
  });

  test('Should search the first page of all the accounts at once', () async {
    final sent = answerAsBluesky({
      'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts'),
      'app.bsky.feed.getAuthorFeed': blueskyFixture('feed'),
    });
    final chunk = feedChunksOf(_group([_onBluesky('bob'), _onBluesky('carol')], includeRetweets: false)).single;

    final page = await fetchChunkPage(chunk, null);

    expect(sent.single.queryParametersAll['authors'], hasLength(2), reason: 'One request should be enough');
    expect(page.chains, isNotEmpty, reason: 'The posts found should show in the feed');
    expect(page.cursorBottom, (blueskyFixture('search_posts')['posts'] as List).last['indexedAt'],
        reason: 'The next page starts where this one ends');
    sent.clear();
    await fetchChunkPage(chunk, page.cursorBottom);
    expect(sent.map((uri) => uri.pathSegments.last).toSet(), {'app.bsky.feed.getAuthorFeed'},
        reason: 'The next pages of a search need an account');
  });

  test('Should split the accounts that do not fit in one search', () async {
    final sent = answerAsBluesky({'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts')});
    final accounts = List.generate(450, (i) => 'did:plc:${'$i'.padLeft(24, 'a')}');

    await Bluesky.getMergedPosts(accounts, includeReplies: true, includeReposts: false);

    expect(sent, hasLength(3), reason: 'A search takes up to 200 accounts');
    expect(sent.map((uri) => uri.toString().length), everyElement(lessThan(10000)),
        reason: 'Bluesky refuses longer addresses');
  });

  test('Should read the accounts one by one when the feed has reposts', () async {
    final sent = answerAsBluesky({'app.bsky.feed.getAuthorFeed': blueskyFixture('feed')});

    await Bluesky.getMergedPosts(['did:plc:bob', 'did:plc:carol'], includeReplies: true, includeReposts: true);

    expect(sent, hasLength(2), reason: 'A search would leave the reposts out');
  });

  test('Should not let a deleted account block the others', () async {
    answerAsBluesky({});

    final page = await Bluesky.getMergedPosts(['did:plc:gone'], includeReplies: true, includeReposts: true);

    expect(page.chains, isEmpty, reason: 'A deleted account has no posts, which is no error');
  });

  test('Should open the links of bsky.app', () async {
    answerAsBluesky({
      'com.atproto.identity.resolveHandle': {'did': 'did:plc:bob'},
    });

    final profile = await parseUri(Uri.parse('https://bsky.app/profile/bob.bsky.social'));
    final post = await parseUri(Uri.parse('https://bsky.app/profile/bob.bsky.social/post/3abc'));

    expect((profile as ProfileUriInfo).screenName, 'bob.bsky.social', reason: 'The handle names the profile');
    expect((post as PostUriInfo).id, 'at://did:plc:bob/app.bsky.feed.post/3abc',
        reason: 'The id should match the one Bluesky gives to the post');
    expect(await parseUri(Uri.parse('https://bsky.app/settings')), isA<UnknownResult>(),
        reason: 'QuaX has no page for it');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_feed_chunk.dart';
import 'package:quax/client/x_feed_chunk.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_chunks.dart';
import 'package:quax/group/group_icon.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/networks.dart';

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

SubscriptionGroupGet _group(List<Subscription> subscriptions) => SubscriptionGroupGet(
  id: 'group',
  name: 'group',
  icon: defaultGroupIcon,
  subscriptions: subscriptions,
  includeReplies: true,
  includeRetweets: true,
);

void main() {
  test('Should load X and Bluesky apart in the same group', () {
    final chunks = feedChunksOf(_group([account('alice'), _onBluesky('bob'), _onBluesky('carol')]));

    expect(chunks, hasLength(2), reason: 'X searches its account, and Bluesky sends its own');
    expect((chunks.first as SharedSearchFeedChunk).query, isNot(contains('bsky')),
        reason: 'X should not search for accounts it does not have');
    expect((chunks.last as BlueskyFeedChunk).accounts, hasLength(2), reason: 'Both Bluesky accounts load together');
  });

  test('Should load the posts of all the accounts in one search', () async {
    final sent = answerAsBluesky({'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts')});
    final chunk = feedChunksOf(_group([_onBluesky('bob'), _onBluesky('carol')])).single;

    final page = await chunk.load(null);

    expect(sent.searches.single.queryParametersAll['authors'], hasLength(2), reason: 'One request should be enough');
    expect(page.conversations, isNotEmpty, reason: 'The posts found should show in the feed');
    expect(sent.searches.single.queryParameters, containsPair('allTime', 'true'),
        reason: 'An account that seldom posts should show too');
    expect(page.nextCursor, isNull, reason: 'Bluesky refuses the next page without an account');
  });

  test('Should leave the replies out when the feed does', () async {
    final sent = answerAsBluesky({'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts')});

    await Bluesky.searchLatestPosts(['did:plc:bob'], includeReplies: false);

    expect(sent.searches.single.queryParameters, containsPair('excludeReplies', 'true'),
        reason: 'The filter of the group applies to Bluesky too');
  });

  test('Should split the accounts of a large feed', () async {
    final sent = answerAsBluesky({'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts')});
    final accounts = List.generate(60, (i) => 'did:plc:$i');

    await Bluesky.searchLatestPosts(accounts, includeReplies: true);

    expect(sent.searches.expand((uri) => uri.queryParametersAll['authors']!), unorderedEquals(accounts),
        reason: 'Each account should be searched once');
    expect(sent.searches, hasLength(3), reason: 'Fewer accounts by search go back further');
  });

  test('Should open the links of bsky.app', () async {
    answerAsBluesky({
      'com.atproto.identity.resolveHandle': {'did': 'did:plc:bob'},
    });

    final profile = await resolveLink(Uri.parse('https://bsky.app/profile/bob.bsky.social'));
    final post = await resolveLink(Uri.parse('https://bsky.app/profile/bob.bsky.social/post/3abc'));

    expect((profile?.target as ProfileLink).account.handle, 'bob.bsky.social', reason: 'The handle names the profile');
    expect((post?.target as PostLink).id, 'at://did:plc:bob/app.bsky.feed.post/3abc',
        reason: 'The id should match the one Bluesky gives to the post');
    expect(await resolveLink(Uri.parse('https://bsky.app/settings')), isNull,
        reason: 'QuaX has no page for it');
  });
}

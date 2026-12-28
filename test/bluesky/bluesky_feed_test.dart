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

    final page = await fetchChunkPage(chunk, null);

    expect(sent.searches.single.queryParametersAll['authors'], hasLength(2), reason: 'One request should be enough');
    expect(page.chains, isNotEmpty, reason: 'The posts found should show in the feed');
    expect(sent.searches.single.queryParameters, containsPair('allTime', 'true'),
        reason: 'An account that seldom posts should show too');
    expect(page.cursorBottom, isNull, reason: 'Bluesky refuses the next page without an account');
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

    final profile = await parseUri(Uri.parse('https://bsky.app/profile/bob.bsky.social'));
    final post = await parseUri(Uri.parse('https://bsky.app/profile/bob.bsky.social/post/3abc'));

    expect((profile as ProfileUriInfo).screenName, 'bob.bsky.social', reason: 'The handle names the profile');
    expect((post as PostUriInfo).id, 'at://did:plc:bob/app.bsky.feed.post/3abc',
        reason: 'The id should match the one Bluesky gives to the post');
    expect(await parseUri(Uri.parse('https://bsky.app/settings')), isA<UnknownResult>(),
        reason: 'QuaX has no page for it');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunk_page.dart';
import 'package:quax/group/feed_limit.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/utils/urls.dart';

import '../subscriptions/fixtures.dart';
import '../group/open_feed.dart';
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
  useFreshDatabase();

  test('Should load X and Bluesky apart in the same group', () {
    final chunks = feedChunksOf(_group([account('alice'), _onBluesky('bob'), _onBluesky('carol')]));

    expect(chunks, hasLength(2), reason: 'X searches its account, and Bluesky sends its own');
    expect((chunks.first as SharedSearchFeedChunk).query, isNot(contains('bsky')),
        reason: 'X should not search for accounts it does not have');
    expect(chunks.last.subscriptionCount, 2, reason: 'Both Bluesky accounts load together');
  });

  test('Should not limit Bluesky, which no X account reads', () {
    final chunks = feedChunksOf(_group([account('alice'), _onBluesky('bob')]));

    final feed = limitFeed(chunks, lifted: false);

    expect(feed.chunks, chunks, reason: 'The limit only protects X accounts');
    expect(feed.warning, isNull, reason: 'Nothing was left out');
  });

  test('Should store the posts of Bluesky and go on from its cursor', () async {
    final sent = answerAsBluesky({'app.bsky.feed.getAuthorFeed': blueskyFixture('feed')});
    final chunk = feedChunksOf(_group([_onBluesky('bob')])).single;
    final repository = await Repository.writable();

    final page = await loadChunkPage(repository, chunk, firstPage: true);
    await loadChunkPage(repository, chunk, firstPage: false);

    expect(page.error, isNull, reason: 'Bluesky answered');
    expect(page.tweets, isNotEmpty, reason: 'The posts should show in the feed');
    expect(sent.last.queryParameters['cursor'], page.cursor, reason: 'The next page starts where this one ends');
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

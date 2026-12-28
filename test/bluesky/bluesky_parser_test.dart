import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/client/client.dart';
import 'package:quax/profile/media_grid/media_grid_items/media_grid_item.dart';

import 'bluesky_fixtures.dart';

Json _item(String name, String shownAt, {bool repost = false}) => {
  'post': {
    'uri': 'at://did:plc:$name/app.bsky.feed.post/$shownAt',
    'author': {'did': 'did:plc:$name', 'handle': '$name.bsky.social'},
    'record': {'text': name, 'createdAt': shownAt},
    'indexedAt': shownAt,
  },
  if (repost)
    'reason': {
      r'$type': 'app.bsky.feed.defs#reasonRepost',
      'by': {'did': 'did:plc:$name', 'handle': '$name.bsky.social'},
      'indexedAt': shownAt,
    },
};

List<String?> _texts(TweetStatus page) => page.chains.map((chain) => chain.tweets.single.text).toList();

void main() {
  final feed = parseBlueskyFeed(blueskyFixture('feed'));
  final tweets = feed.chains.map((chain) => chain.tweets.single).toList();

  test('Should read every post of a recorded feed', () {
    expect(tweets, hasLength(7), reason: 'Each recorded item is a post or a repost');
    for (final tweet in tweets) {
      expect(tweet.idStr, startsWith('at://'), reason: 'The id tells that the post comes from Bluesky');
      expect(tweet.user?.screenName, contains('.'), reason: 'The handle of the author is a domain name');
      expect(tweet.createdAt, isNotNull, reason: 'Feeds are sorted by date');
    }
  });

  test('Should show a repost with the post it shares', () {
    final repost = tweets.singleWhere((tweet) => tweet.retweetedStatusWithCard != null);

    expect(repost.idStr, isNot(repost.retweetedStatusWithCard?.idStr), reason: 'A post and its repost can both show');
    expect(repost.retweetedStatusWithCard?.user?.idStr, isNot(repost.user?.idStr), reason: 'Each has its own author');
  });

  test('Should read photos, videos, links and quotes', () {
    final media = tweets.expand((tweet) => tweet.extendedEntities?.media ?? []).toList();
    final video = media.firstWhere((m) => m.type == 'video');

    expect(media.where((m) => m.type == 'photo'), isNotEmpty, reason: 'A recorded post has photos');
    expect(video.videoInfo?.variants?.first.url, endsWith('.m3u8'), reason: 'Bluesky streams its videos with HLS');
    expect(video.videoInfo?.variants?.last.contentType, 'video/mp4', reason: 'The original file can be downloaded');
    expect(tweets.where((tweet) => tweet.card != null), isNotEmpty, reason: 'A recorded post shares a link');
    expect(tweets.where((tweet) => tweet.quotedStatusWithCard != null), isNotEmpty, reason: 'One quotes a post');
  });

  test('Should place the links on the text they cover, even after characters of several bytes', () {
    final (tweet, url) = tweets
        .where((tweet) => tweet.text!.runes.any((r) => r > 127))
        .expand((tweet) => [for (final url in tweet.entities?.urls ?? []) (tweet, url)])
        .first;

    final covered = String.fromCharCodes(tweet.text!.runes.toList().sublist(url.indices![0], url.indices![1]));
    expect(covered, url.displayUrl, reason: 'Bluesky counts in bytes and the app in characters');
  });

  test('Should keep a post intact in the cache', () {
    List<Object?> shownIn(TweetWithCard? tweet) => tweet == null
        ? const []
        : [
            tweet.idStr,
            tweet.fullText,
            tweet.createdAt,
            tweet.user?.screenName,
            tweet.card,
            for (final media in tweet.extendedEntities?.media ?? []) media.mediaUrlHttps,
            for (final url in tweet.entities?.urls ?? []) url.expandedUrl,
            ...shownIn(tweet.quotedStatusWithCard),
            ...shownIn(tweet.retweetedStatusWithCard),
          ];

    for (final chain in feed.chains) {
      final read = TweetChain.fromJson(jsonDecode(jsonEncode(chain.toJson())) as Json);

      expect(shownIn(read.tweets.single), shownIn(chain.tweets.single),
          reason: 'Cached and saved posts should show like fresh ones');
    }
  });

  test('Should show the media of an account that fit in a single page', () {
    final page = mediaPageFromStatus(TweetStatus(chains: feed.chains, cursorBottom: null, cursorTop: null), null);

    expect(page.items, isNotEmpty, reason: 'A first page without a cursor is also the last one, not an empty one');
    expect(page.nextCursor, isNull, reason: 'There is nothing more to load');
  });

  test('Should read a profile', () {
    final user = parseBlueskyUser(blueskyFixture('profile'));

    expect(user.idStr, 'did:plc:eclio37ymobqex2ncko63h4r', reason: 'Subscriptions are stored under this id');
    expect(user.screenName, 'nytimes.com', reason: 'The handle is shown under the name');
    expect(user.verified, isTrue, reason: 'Bluesky verified this account');
    expect(user.entities?.description?.urls, hasLength(1), reason: 'The link of the description should open');
  });

  test('Should show a thread around the opened post', () {
    final body = blueskyFixture('thread');
    final chains = parseBlueskyThread(body).chains;
    final opened = chains.indexWhere((chain) => chain.id == body['thread']['post']['uri']);

    expect(opened, greaterThan(0), reason: 'The post it answers comes above it');
    expect(chains[opened].tweets.single.inReplyToScreenName, chains[opened - 1].tweets.single.user?.screenName,
        reason: 'The opened post says who it answers');
    expect(chains.length, greaterThan(opened + 1), reason: 'The replies come below it');

    final replies = chains.skip(opened + 1).map((chain) => chain.tweets.first);
    expect(replies.map((reply) => reply.inReplyToStatusIdStr), everyElement(chains[opened].id),
        reason: 'A reply says which post it answers, or it is drawn as large as the start of a conversation');
    expect(replies.map((reply) => reply.inReplyToScreenName), everyElement(chains[opened].tweets.single.user?.screenName),
        reason: 'A reply says who it answers');
  });

  group('Merging accounts', () {
    final busy = {
      'feed': [_item('busy', '2026-01-10T12:00:00.000Z'), _item('busy', '2026-01-10T10:00:00.000Z')],
      'cursor': '2026-01-10T10:00:00.000Z',
    };
    final quiet = {
      'feed': [
        _item('quiet', '2026-01-10T11:00:00.000Z', repost: true),
        _item('quiet', '2025-06-01T00:00:00.000Z'),
      ],
      'cursor': '2025-06-01T00:00:00.000Z',
    };

    test('Should stop where the shortest page does', () {
      final page = mergeBlueskyFeeds([busy, quiet], includeReposts: true);

      expect(_texts(page), ['busy', 'quiet', 'busy'],
          reason: 'The old post waits until the newer ones of the busy account are loaded');
      expect(page.cursorBottom, '2026-01-10T10:00:00.000Z', reason: 'The next page goes on from there');
    });

    test('Should leave the reposts out when the feed does', () {
      final page = mergeBlueskyFeeds([busy, quiet], includeReposts: false);

      expect(_texts(page), ['busy', 'busy'], reason: 'The filter of the group applies to Bluesky too');
    });

    test('Should show everything on the last page', () {
      final page = mergeBlueskyFeeds([
        {'feed': quiet['feed']},
      ], includeReposts: true);

      expect(page.chains, hasLength(2), reason: 'Nothing is left to load, so nothing has to wait');
      expect(page.cursorBottom, isNull, reason: 'The feed ends');
    });
  });

  test('Should not fail on an item without anything it expects', () {
    expect(() => parseBlueskyFeed({'feed': [<String, dynamic>{}, {'post': <String, dynamic>{}}]}), returnsNormally,
        reason: 'A field Bluesky stops sending should not break the feed');
  });
}

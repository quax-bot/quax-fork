import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/profile/media_grid/media_grid_item.dart';
import 'package:quax/saved/stored_post.dart';
import 'package:quax/utils/json.dart';
import 'package:quax/bluesky/bluesky_parser.dart';

import 'bluesky_fixtures.dart';

Json _post(String name, String postedAt) => {
  'uri': 'at://did:plc:$name/app.bsky.feed.post/$postedAt',
  'author': {'did': 'did:plc:$name', 'handle': '$name.bsky.social'},
  'record': {'text': name, 'createdAt': postedAt},
  'indexedAt': postedAt,
};

List<String> _texts(PostPage page) => page.conversations.map((conversation) => conversation.posts.single.text.plain).toList();

void main() {
  final feed = parseBlueskyFeed(blueskyFixture('feed'));
  final tweets = feed.conversations.map((conversation) => conversation.posts.single).toList();

  test('Should read every post of a recorded feed', () {
    expect(tweets, hasLength(7), reason: 'Each recorded item is a post or a repost');
    for (final tweet in tweets) {
      expect(tweet.id, startsWith('at://'), reason: 'The id tells that the post comes from Bluesky');
      expect(tweet.author.handle, contains('.'), reason: 'The handle of the author is a domain name');
      expect(tweet.createdAt, isNotNull, reason: 'Feeds are sorted by date');
    }
  });

  test('Should show a repost with the post it shares', () {
    final repost = tweets.singleWhere((tweet) => tweet.repostOf != null);

    expect(repost.id, isNot(repost.repostOf?.id), reason: 'A post and its repost can both show');
    expect(repost.repostOf?.author.id, isNot(repost.author.id), reason: 'Each has its own author');
  });

  test('Should read photos, videos, links and quotes', () {
    final media = tweets.expand((tweet) => tweet.media);
    final video = media.whereType<Video>().first;
    final attachments = tweets.expand((tweet) => tweet.attachments);

    expect(media.whereType<Photo>(), isNotEmpty, reason: 'A recorded post has photos');
    expect(video.sources.first.url, endsWith('.m3u8'), reason: 'Bluesky streams its videos with HLS');
    expect(video.sources.last.contentType, 'video/mp4', reason: 'The original file can be downloaded');
    expect(attachments.whereType<LinkPreview>(), isNotEmpty, reason: 'A recorded post shares a link');
    expect(attachments.whereType<Quote>(), isNotEmpty, reason: 'One quotes a post');
  });

  test('Should place the links on the text they cover, even after characters of several bytes', () {
    final records = jsonObjects(blueskyFixture('feed')['feed']).map((item) => item['post']['record'] as Json);
    final record = records.firstWhere(
      (record) => (record['text'] as String).runes.any((r) => r > 127) && jsonObjects(record['facets']).isNotEmpty,
    );
    final bytes = utf8.encode(record['text'] as String);
    final covered = jsonObjects(record['facets']).map((facet) => facet['index']).map(
          (index) => utf8.decode(bytes.sublist(index['byteStart'] as int, index['byteEnd'] as int)),
        );

    final text = tweets.map((tweet) => tweet.shown.text).firstWhere((text) => text.plain == record['text']);

    expect(text.parts.where((part) => part is! PlainPart).map((part) => part.text), covered,
        reason: 'Bluesky counts in bytes and the app in characters');
  });

  test('Should keep a post intact in the cache', () {
    List<Object?> shownIn(Post? tweet) => tweet == null
        ? const []
        : [
            tweet.id,
            tweet.text.plain,
            tweet.createdAt,
            tweet.author.handle,
            for (final media in tweet.media) media.pictureUrl,
            for (final link in tweet.text.parts.whereType<LinkPart>()) link.url,
            for (final preview in tweet.attachments.whereType<LinkPreview>()) ...[preview.url, preview.title],
            for (final quote in tweet.attachments.whereType<Quote>()) ...shownIn(quote.post),
            ...shownIn(tweet.repostOf),
          ];

    for (final conversation in feed.conversations) {
      final read = readStoredConversation(jsonDecode(jsonEncode(storedConversation(conversation))) as Json);

      expect(shownIn(read.posts.single), shownIn(conversation.posts.single),
          reason: 'Cached and saved posts should show like fresh ones');
    }
  });

  test('Should show the media of an account that fit in a single page', () {
    final page = PostPage(feed.conversations).withoutDeadEnd(null);

    expect(mediaItemsOf(page.conversations), isNotEmpty, reason: 'A first page without a cursor is also the last one, not an empty one');
    expect(page.nextCursor, isNull, reason: 'There is nothing more to load');
  });

  test('Should read a profile', () {
    final profile = parseBlueskyProfile(blueskyFixture('profile'));

    expect(profile.author.id, 'did:plc:eclio37ymobqex2ncko63h4r', reason: 'Subscriptions are stored under this id');
    expect(profile.author.handle, 'nytimes.com', reason: 'The handle is shown under the name');
    expect(profile.author.verified, isTrue, reason: 'Bluesky verified this account');
    expect(profile.bio.parts.whereType<LinkPart>(), hasLength(1), reason: 'The link of the description should open');
  });

  test('Should show a thread around the opened post', () {
    final body = blueskyFixture('thread');
    final conversations = parseBlueskyThread(body).conversations;
    final opened = conversations.indexWhere((conversation) => conversation.id == body['thread']['post']['uri']);

    expect(opened, greaterThan(0), reason: 'The post it answers comes above it');
    expect(conversations[opened].posts.single.replyTo?.handle, conversations[opened - 1].posts.single.author.handle,
        reason: 'The opened post says who it answers');
    expect(conversations.length, greaterThan(opened + 1), reason: 'The replies come below it');

    final replies = conversations.skip(opened + 1).map((conversation) => conversation.posts.first);
    expect(replies.map((reply) => reply.replyTo?.postId), everyElement(conversations[opened].id),
        reason: 'A reply says which post it answers, or it is drawn as large as the start of a conversation');
    expect(replies.map((reply) => reply.replyTo?.handle), everyElement(conversations[opened].posts.single.author.handle),
        reason: 'A reply says who it answers');
  });

  group('Merging searches', () {
    final busy = {
      'posts': [_post('busy', '2026-01-10T12:00:00.000Z'), _post('busy', '2026-01-10T10:00:00.000Z')],
      'cursor': 'more',
    };
    final quiet = {
      'posts': [_post('quiet', '2026-01-10T11:00:00.000Z'), _post('quiet', '2025-06-01T00:00:00.000Z')],
    };

    test('Should stop where the shortest search does', () {
      final page = mergeBlueskySearches([busy, quiet]);

      expect(_texts(page), ['busy', 'quiet', 'busy'],
          reason: 'Posts of the busy accounts are missing before that, so the feed would have a gap');
      expect(page.nextCursor, isNull, reason: 'The next pages need an account');
    });

    test('Should show everything the searches found when none stops early', () {
      expect(_texts(mergeBlueskySearches([quiet])), hasLength(2), reason: 'No post is missing');
    });
  });

  test('Should not fail on an item without anything it expects', () {
    expect(() => parseBlueskyFeed({'feed': [<String, dynamic>{}, {'post': <String, dynamic>{}}]}), returnsNormally,
        reason: 'A field Bluesky stops sending should not break the feed');
  });
}

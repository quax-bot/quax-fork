import 'package:flutter_test/flutter_test.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/mastodon/mastodon_text.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/utils/image_urls.dart';

import 'mastodon_fixtures.dart';

Post _post(String name, {Json changes = const {}}) =>
    parseMastodonPost({...mastodonFixture(name) as Json, ...changes});

void main() {
  group('Text', () {
    test('Should keep the paragraphs and the line breaks', () {
      final read = readMastodonHtml('<p>One<br>two</p><p>Three &amp; four</p><ul><li>a</li><li>b</li></ul>');
      expect(read.plain, 'One\ntwo\n\nThree & four\n\n• a\n• b', reason: 'The post should read as its author wrote it');
    });

    test('Should shorten the links as Mastodon shows them, and copy them whole', () {
      final read = readMastodonHtml(
        '<p>😀 <a href="https://example.com/a/long/path"><span class="invisible">https://</span>'
        '<span class="ellipsis">example.com/a</span><span class="invisible">/long/path</span></a></p>',
      );
      expect(read.withWholeLinks, '😀 https://example.com/a/long/path', reason: 'A copy of the post holds the whole link');
      expect(read.plain, '😀 example.com/a…', reason: 'The post shows the short one');
      expect(read.parts.whereType<LinkPart>().single.url, 'https://example.com/a/long/path',
          reason: 'A tap opens the whole one');
    });

    test('Should open the profiles of the accounts mentioned', () {
      final read = readMastodonHtml(
        '<p>Hi <a href="https://art.example/@bob" class="u-url mention">@<span>bob</span></a></p>',
        mentions: [
          {'id': '7', 'acct': 'bob@art.example', 'url': 'https://art.example/@bob'},
        ],
      );
      final mention = read.parts.whereType<MentionPart>().single;
      expect(mention.id, 'mastodon:7', reason: 'The profile opens by its id');
      expect(mention.handle, 'bob@art.example', reason: 'Another server may have a bob');
      expect(read.parts.whereType<LinkPart>(), isEmpty, reason: 'The browser should not open');
    });
  });

  group('Ids', () {
    test('Should tell the networks apart', () {
      for (final (id, key) in [
        ('mastodon:1', 'mastodon'),
        (mastodonPostId('1'), 'mastodon'),
        ('did:plc:bob', 'bluesky'),
        ('at://did:plc:bob/app.bsky.feed.post/1', 'bluesky'),
        ('783214', 'x'),
      ]) {
        expect(networkOf(id)?.key, key, reason: '$id should be read from $key');
      }
      expect(networkOf(''), isNull, reason: 'Nothing tells the network of a post that is gone');
    });
  });

  group('Posts', () {
    test('Should read every recorded post', () {
      for (final name in ['poll', 'link', 'images', 'video', 'gif', 'quote', 'mention', 'status']) {
        final tweet = _post(name);
        expect(isMastodonId(tweet.id), isTrue, reason: '$name should keep its network');
        expect(tweet.author.handle, contains('@'), reason: '$name should name the server of its author');
        expect(tweet.createdAt, isNotNull, reason: '$name should have a date');
        expect(tweet.text.plain, isNot(contains('<')), reason: '$name should show no HTML');
      }
    });

    test('Should read the media', () {
      final photos = _post('images').media;
      expect(photos.length, greaterThan(1), reason: 'All the photos should show');
      expect(photos, everyElement(isA<Photo>()), reason: 'They open in the gallery');
      expect(photoUrl(photos.first as Photo, 'medium'), contains('/small/'), reason: 'It spares data');
      final video = _post('video').media.single as Video;
      expect(video.sources.single.url, endsWith('.mp4'), reason: 'The player needs the file');
      expect(video.isGif, isFalse, reason: 'It has controls');
      expect((_post('gif').media.single as Video).isGif, isTrue, reason: 'It plays in a loop');
    });

    test('Should open a sound as a link', () {
      final post = _post('link', changes: {
        'card': null,
        'media_attachments': [
          {'type': 'audio', 'url': 'https://files.mastodon.social/a.mp3', 'description': 'A song'},
        ],
      });
      expect(post.media, isEmpty, reason: 'QuaX has no player for a sound');
      expect(post.attachments.whereType<LinkPreview>().single.url, 'https://files.mastodon.social/a.mp3', reason: 'It should still be reachable');
    });

    test('Should read a poll, even without an end', () {
      Poll pollOf(Post post) => post.attachments.whereType<Poll>().single;
      final poll = pollOf(_post('poll'));
      expect(poll.choices.map((choice) => choice.label), allOf(isNotEmpty, everyElement(isNotEmpty)),
          reason: 'The post shows what one can choose');
      expect(poll.endsAt, isNotNull, reason: 'The poll tells when it ends');
      final open = pollOf(_post('poll', changes: {
        'poll': {
          'expires_at': null,
          'options': [
            for (var i = 0; i < 6; i++) {'title': '$i', 'votes_count': null},
          ],
        },
      }));
      expect(open.choices, hasLength(6), reason: 'A server can allow more than 4 choices');
      expect(open.endsAt, isNull, reason: 'It stays open');
      expect(open.choices.first.votes, isNull, reason: 'The votes can be hidden');
      expect(open.total, isNull, reason: 'Hidden votes are not zero votes');
    });

    test('Should read a quote without repeating its link', () {
      final post = _post('quote');
      expect(post.attachments.whereType<Quote>().single.post.author.handle, contains('@'), reason: 'The quoted post should show');
      expect(post.text.plain, isNot(startsWith('RE:')), reason: 'The link is for the apps without quotes');
    });

    test('Should read the warning of the author apart from the text', () {
      final post = _post('link', changes: {'spoiler_text': 'Spoilers', 'sensitive': true});
      expect(post.warning, 'Spoilers', reason: 'The reader should know before reading on');
      expect(post.sensitive, isTrue, reason: 'The media should hide');
    });

    test('Should show who reposted and whom a reply answers', () {
      final original = mastodonFixture('link') as Json;
      final repost = _post('status', changes: {'reblog': original});
      expect(repost.repostOf!.id, 'mastodon:post:${original['id']}', reason: 'The post is the original');

      final reply = _post('link', changes: {
        'in_reply_to_id': '5',
        'in_reply_to_account_id': '7',
        'mentions': [
          {'id': '7', 'acct': 'bob', 'url': ''},
        ],
      });
      expect(reply.replyTo?.handle, 'bob@mastodon.social', reason: 'The banner names the account answered');
    });

    test('Should put the replies below the opened post', () {
      final opened = mastodonFixture('status') as Json;
      final context = mastodonFixture('context') as Json;
      final direct = jsonObjects(context['descendants']).where((reply) => reply['in_reply_to_id'] == opened['id']);
      final thread = parseMastodonThread(opened, context);

      expect(thread.conversations.first.id, 'mastodon:post:${opened['id']}', reason: 'It answers nothing');
      expect(thread.conversations, hasLength(1 + direct.length), reason: 'Each direct reply starts a conversation');
    });
  });

  test('Should read a profile', () {
    final profile = parseMastodonProfile(mastodonFixture('account') as Json);
    expect(profile.author.handle, 'Mastodon@mastodon.social', reason: 'The server leaves its own name out');
    expect(profile.bio.plain, isNot(contains('<')), reason: 'The description should show no HTML');
    expect(profile.website?.url, startsWith('https://'), reason: 'Its first link shows below the description');
    expect(
      withoutCustomEmojis('Bob :heart: B', [
        {'shortcode': 'heart'},
      ]),
      'Bob B',
      reason: 'The code of a picture means nothing',
    );
  });
}

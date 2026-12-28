import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/mastodon/mastodon_text.dart';
import 'package:quax/network/network_json.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/utils/image_urls.dart';

import 'mastodon_fixtures.dart';

TweetWithCard _post(String name, {Json changes = const {}}) =>
    parseMastodonPost({...mastodonFixture(name) as Json, ...changes});

void main() {
  group('Text', () {
    test('Should keep the paragraphs and the line breaks', () {
      final read = readMastodonHtml('<p>One<br>two</p><p>Three &amp; four</p><ul><li>a</li><li>b</li></ul>');
      expect(read.text, 'One\ntwo\n\nThree & four\n\n• a\n• b', reason: 'The post should read as its author wrote it');
    });

    test('Should shorten the links as Mastodon shows them, and copy them whole', () {
      final read = readMastodonHtml(
        '<p>😀 <a href="https://example.com/a/long/path"><span class="invisible">https://</span>'
        '<span class="ellipsis">example.com/a</span><span class="invisible">/long/path</span></a></p>',
      );
      expect(read.text, '😀 https://example.com/a/long/path', reason: 'A copy of the post holds the whole link');
      expect(read.links.single.displayUrl, 'example.com/a…', reason: 'The post shows the short one');
      expect(read.links.single.indices, [2, 33], reason: 'X counts in code points');
    });

    test('Should open the profiles of the accounts mentioned', () {
      final read = readMastodonHtml(
        '<p>Hi <a href="https://art.example/@bob" class="u-url mention">@<span>bob</span></a></p>',
        mentions: [
          {'id': '7', 'acct': 'bob@art.example', 'url': 'https://art.example/@bob'},
        ],
      );
      expect(read.mentions.single.idStr, 'mastodon:7', reason: 'The profile opens by its id');
      expect(read.mentions.single.screenName, 'bob@art.example', reason: 'Another server may have a bob');
      expect(read.links, isEmpty, reason: 'The browser should not open');
    });
  });

  group('Ids', () {
    test('Should tell the networks apart', () {
      for (final (actor, name) in [
        ('mastodon:1', 'MastodonNetwork'),
        ('bob@art.example', 'MastodonNetwork'),
        ('did:plc:bob', 'BlueskyNetwork'),
        ('bob.bsky.social', 'BlueskyNetwork'),
        ('783214', 'Null'),
        ('XDevelopers', 'Null'),
      ]) {
        expect('${networkOfActor(actor).runtimeType}', name, reason: '$actor should be read from $name');
      }
      expect('${networkOfPost(mastodonPostId('1')).runtimeType}', 'MastodonNetwork', reason: 'The post is on Mastodon');
      expect(networkOfPost('1'), isNull, reason: 'A plain number is a post of X');
    });
  });

  group('Posts', () {
    test('Should read every recorded post', () {
      for (final name in ['poll', 'link', 'images', 'video', 'gif', 'quote', 'mention', 'status']) {
        final tweet = _post(name);
        expect(isMastodonPost(tweet.idStr!), isTrue, reason: '$name should keep its network');
        expect(tweet.user!.screenName, contains('@'), reason: '$name should name the server of its author');
        expect(tweet.createdAt, isNotNull, reason: '$name should have a date');
        expect(tweet.fullText, isNot(contains('<')), reason: '$name should show no HTML');
      }
    });

    test('Should read the media', () {
      final photos = _post('images').extendedEntities!.media!;
      expect(photos.length, greaterThan(1), reason: 'All the photos should show');
      expect(photos.first.type, 'photo', reason: 'They open in the gallery');
      expect(sizedImageUrl(photos.first.mediaUrlHttps!, 'medium'), contains('/small/'), reason: 'It spares data');
      expect(_post('video').extendedEntities!.media!.single.videoInfo!.variants!.single.url, endsWith('.mp4'),
          reason: 'The player needs the file');
      expect(_post('gif').extendedEntities!.media!.single.type, 'animated_gif', reason: 'It plays in a loop');
    });

    test('Should open a sound as a link', () {
      final post = _post('link', changes: {
        'card': null,
        'media_attachments': [
          {'type': 'audio', 'url': 'https://files.mastodon.social/a.mp3', 'description': 'A song'},
        ],
      });
      expect(post.extendedEntities, isNull, reason: 'X has no player for a sound');
      expect(post.card!['url'], 'https://files.mastodon.social/a.mp3', reason: 'It should still be reachable');
    });

    test('Should read a poll, even without an end', () {
      final poll = _post('poll').card!;
      expect(poll['name'], matches(r'^poll\d+choice_text_only$'), reason: 'The card of the polls of X shows it');
      final open = _post('poll', changes: {
        'poll': {
          'expires_at': null,
          'options': [
            for (var i = 0; i < 6; i++) {'title': '$i', 'votes_count': null},
          ],
        },
      }).card!;
      expect(open['name'], 'poll6choice_text_only', reason: 'A server can allow more than 4 choices');
      expect(open['binding_values']['choice1_count']['string_value'], '0', reason: 'The votes can be hidden');
    });

    test('Should read a quote without repeating its link', () {
      final post = _post('quote');
      expect(post.quotedStatusWithCard?.user?.screenName, contains('@'), reason: 'The quoted post should show');
      expect(post.fullText, isNot(startsWith('RE:')), reason: 'The link is for the apps without quotes');
    });

    test('Should show the warning of the author first', () {
      final post = _post('link', changes: {'spoiler_text': 'Spoilers', 'sensitive': true});
      expect(post.fullText, startsWith('⚠️ Spoilers\n\n'), reason: 'The reader should know before reading on');
      expect(post.possiblySensitive, isTrue, reason: 'The media should hide');
    });

    test('Should show who reposted and whom a reply answers', () {
      final original = mastodonFixture('link') as Json;
      final repost = _post('status', changes: {'reblog': original});
      expect(repost.retweetedStatusWithCard!.idStr, 'mastodon:post:${original['id']}', reason: 'The post is the original');

      final reply = _post('link', changes: {
        'in_reply_to_id': '5',
        'in_reply_to_account_id': '7',
        'mentions': [
          {'id': '7', 'acct': 'bob', 'url': ''},
        ],
      });
      expect(reply.inReplyToScreenName, 'bob@mastodon.social', reason: 'The banner names the account answered');
    });

    test('Should put the replies below the opened post', () {
      final opened = mastodonFixture('status') as Json;
      final context = mastodonFixture('context') as Json;
      final direct = jsonObjects(context['descendants']).where((reply) => reply['in_reply_to_id'] == opened['id']);
      final thread = parseMastodonThread(opened, context);

      expect(thread.chains.first.id, 'mastodon:post:${opened['id']}', reason: 'It answers nothing');
      expect(thread.chains, hasLength(1 + direct.length), reason: 'Each direct reply starts a chain');
    });
  });

  test('Should read a profile', () {
    final user = parseMastodonUser(mastodonFixture('account') as Json);
    expect(user.screenName, 'Mastodon@mastodon.social', reason: 'The server leaves its own name out');
    expect(user.description, isNot(contains('<')), reason: 'The description should show no HTML');
    expect(user.url, startsWith('https://'), reason: 'Its first link shows below the description');
    expect(
      withoutCustomEmojis('Bob :heart: B', [
        {'shortcode': 'heart'},
      ]),
      'Bob B',
      reason: 'The code of a picture means nothing',
    );
  });
}

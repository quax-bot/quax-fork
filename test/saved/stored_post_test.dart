import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/saved/stored_post.dart';
import 'package:quax/utils/json.dart';

import '../tweet/card_fixtures.dart';

/// Posts saved by the versions of QuaX that only knew X, one for each kind of content.
final _olderPosts = jsonDecode(File('test/saved/posts_of_older_versions.json').readAsStringSync()) as Json;

Post _older(String name) => readStoredPost(_olderPosts[name] as Json);

Post _storedAndRead(Post post) => readStoredPost(jsonDecode(jsonEncode(storedPost(post))) as Json);

void main() {
  group('A post saved by an older version', () {
    test('Should keep who wrote it, when, and its counts', () {
      final post = _older('note');

      expect(post.id, '2128589446190608854', reason: 'The id opens the post, and finds it among the saved ones');
      expect(post.author.handle, 'FlutterDev', reason: 'The author heads the post');
      expect(post.createdAt, DateTime.utc(2026, 12, 3, 20, 37, 25), reason: 'The date is shown beside the author');
      expect((post.counts.likes, post.counts.views), (52, 11728), reason: 'The counts are shown under the post');
    });

    test('Should keep the whole text of a long post', () {
      expect(_older('note').text.plain, endsWith('advancing the framework together ↓\n goo.gle/49rYlfI'),
          reason: 'X cuts the other text it sends of a long post');
    });

    test('Should keep its media', () {
      final photo = _older('photo').media.single as Photo;
      final video = _older('video').media.single as Video;
      final gif = _older('gif').media.single as Video;

      expect(photo.url, 'https://pbs.twimg.com/media/HZ6rFrsXwAAijrV.jpg', reason: 'The photo is still on X');
      expect(video.sources, hasLength(2), reason: 'The player picks a quality among the sources');
      expect((video.isGif, gif.isGif), (false, true), reason: 'A GIF plays by itself, without sound');
    });

    test('Should keep what it shares', () {
      final repost = _older('repost');
      final quote = _older('lost_quote').attachments.single as Quote;
      final link = _older('link').attachments.single as LinkPreview;
      final poll = _older('poll').attachments.single as Poll;

      expect(repost.shown.text.plain, 'Test thread', reason: 'A repost shows the post it shares again');
      expect((quote.post.id, quote.post.isUnavailable), ('2095934459606376826', true),
          reason: 'A quote X no longer gives still opens');
      expect((link.title, link.url), ('flutterCon', 'https://goo.gle/3SSyhlT'), reason: 'The card opens its page');
      expect(poll.choices.map((choice) => (choice.label, choice.votes)), [('Red', 1), ('Blue', 0)],
          reason: 'The results of the poll are shown');
      expect(_older('article').article?.title, 'GPUI Kit 1.0 is out!', reason: 'The article heads the post');
    });

    test('Should keep where it was posted', () {
      expect(_older('reply').replyTo?.postId, '2133467956138959281', reason: 'A reply opens the post above it');
      expect(_older('community').communityId, '1472249315724771329', reason: 'The banner opens the community');
      expect(_older('subscriber_preview').isPreview, isTrue, reason: 'The rest is for the subscribers of its author');
    });
  });

  test('Should read back every kind of post as it was stored', () {
    final posts = [
      for (final name in _olderPosts.keys) _older(name),
      for (final id in [grokShareTweet, carouselTweet, imagePollTweet]) detailTweet(id),
      detailTweet(communityCardTweet, unstable: true),
    ];

    for (final post in posts) {
      expect(_storedAndRead(post).toJson(), post.toJson(), reason: 'Post ${post.id} should lose nothing once saved');
    }
  });

  test('Should read a conversation cached by an older version', () {
    final cached = {'id': '1', 'tweets': [_olderPosts['reply'], _olderPosts['photo']], 'isPinned': true};

    final conversation = readStoredConversation(cached);

    expect(conversation.posts.map((post) => post.id), ['2133468722526601412', '2134331394927313305'],
        reason: 'The feeds open on the posts cached before the update');
    expect(conversation.isPinned, isTrue, reason: 'A pinned post says so');
  });

  test('Should read back a conversation as it was stored', () {
    final conversation = Conversation(id: '1', posts: [_older('photo'), _older('poll')], isPinned: true);

    final read = readStoredConversation(jsonDecode(jsonEncode(storedConversation(conversation))) as Json);

    expect((read.id, read.isPinned), ('1', true), reason: 'The cache compares conversations by id');
    expect(read.posts.map((post) => post.toJson()), conversation.posts.map((post) => post.toJson()),
        reason: 'The posts of the cache are shown as X sent them');
  });
}

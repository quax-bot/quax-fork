import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';

import '../fixtures.dart';

List<Conversation> _conversations() =>
    parsePostSearch(fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true).body).conversations;

void main() {
  group('unseenConversations()', () {
    test('Should list once a tweet sent by two chunks', () {
      final conversations = _conversations();

      final unseen = unseenConversations([...conversations, ...conversations]);

      expect(unseen.map((e) => e.id), conversations.map((e) => e.id), reason: 'Each tweet should be listed once');
    });

    test('Should list the new reply of a conversation, and its other posts where they were', () {
      Conversation conversation(List<String> posts) =>
          Conversation(id: '1', posts: [for (final post in posts) Post(id: post)]);

      final unseen = unseenConversations([conversation(['3']), conversation(['1', '2']), conversation(['2', '3'])]);

      expect(unseen.map((conversation) => conversation.posts.map((post) => post.id)), [['3'], ['1', '2']],
          reason: 'Every post of the conversation shows, once');
    });

    test('Should leave out the tweets already shown', () {
      final conversations = _conversations();

      final unseen = unseenConversations(conversations, conversations.take(1));

      expect(unseen.map((e) => e.id), conversations.skip(1).map((e) => e.id),
          reason: 'A tweet a previous page already listed should not come again at the bottom of the feed');
    });
  });
}

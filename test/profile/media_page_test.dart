import 'package:flutter_test/flutter_test.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';

void main() {
  group('PostPage.withoutDeadEnd()', () {
    test('Should stop on an empty page even when X hands a fresh cursor', () {
      final page = const PostPage([], nextCursor: 'fresh').withoutDeadEnd('previous');

      expect(page.nextCursor, isNull,
          reason: 'X answers the page after the last one with no post and a new cursor, which would be asked forever');
    });

    test('Should stop when the cursor does not advance', () {
      final page = PostPage([Conversation.of(const Post(id: '1'))], nextCursor: 'same').withoutDeadEnd('same');

      expect(page.nextCursor, isNull, reason: 'The same cursor would load the same page again');
    });
  });
}

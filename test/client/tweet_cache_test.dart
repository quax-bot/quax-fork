import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_post.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/saved/stored_post.dart';

void main() {
  // The text of a tombstone falls back to a translated string.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await L10n.load(const Locale('en'));
  });

  /// What the feed cache does between two launches: store the conversations, read them back.
  Conversation throughTheCache(Conversation conversation) =>
      readStoredConversation(jsonDecode(jsonEncode(storedConversation(conversation))) as Map<String, dynamic>);

  group('readStoredConversation()', () {
    test('Should still read a tombstone as a tombstone after it went through the cache', () {
      final conversation = Conversation(id: '1', posts: [unavailableOfX(const {})]);

      expect(throughTheCache(conversation).posts.single.isUnavailable, isTrue,
          reason: 'A tombstone is rendered as an error message. One that loses its flag in the '
              'cache is rendered as an ordinary tweet instead, and it carries neither an author '
              'nor a display text range, so building its tile throws');
    });
  });
}

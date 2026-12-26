import 'package:dart_twitter_api/twitter_api.dart' show User;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_card_style.dart';

import '../ui/pump_app.dart';
import 'pump_tweets.dart';

TweetWithCard _post(String id) => TweetWithCard()
  ..idStr = id
  ..fullText = 'Post $id'
  ..displayTextRange = [0, 6]
  ..replyCount = 0
  ..retweetCount = 0
  ..quoteCount = 0
  ..favoriteCount = 0
  ..user = (User()
    ..name = 'QuaX'
    ..screenName = 'quax');

final _line = find.descendant(of: find.byType(TweetSeparator), matching: find.byType(Divider));

Future<void> _pumpPosts(
  WidgetTester tester, {
  Brightness brightness = Brightness.dark,
  List<String> ids = const ['1'],
}) => pumpInApp(
  tester,
  Theme(
    data: ThemeData(brightness: brightness),
    child: withAppModels(
      SingleChildScrollView(
        child: TweetConversation(id: '1', username: null, isPinned: false, tweets: ids.map(_post).toList()),
      ),
    ),
  ),
  settle: false,
);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Should draw a line below a post in the ${brightness.name} theme', (tester) async {
      await _pumpPosts(tester, brightness: brightness);

      expect(_line, findsOneWidget, reason: 'Posts have no card, so nothing else tells them apart');
    });
  }

  testWidgets('Should draw one line below a whole thread', (tester) async {
    await _pumpPosts(tester, ids: ['1', '2']);

    expect(_line, findsOneWidget, reason: 'A line inside the thread would split posts that go together');
  });
}

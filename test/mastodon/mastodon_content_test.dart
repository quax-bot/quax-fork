import 'package:flutter_test/flutter_test.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/network_badge.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/utils/json.dart';

import '../tweet/pump_tweets.dart';
import 'mastodon_fixtures.dart';

Conversation _conversation(String name, {Json changes = const {}}) =>
    parseMastodonPage([{...mastodonFixture(name) as Json, ...changes}]).conversations.single;

void main() {
  for (final name in ['poll', 'link', 'images', 'gif', 'quote', 'mention']) {
    testWidgets('Should show a post with: $name', (tester) async {
      await pumpChains(tester, [_conversation(name)]);

      expect(tester.takeException(), isNull, reason: 'X has the same kind of content');
      expect(find.byType(NetworkBadge), findsWidgets, reason: 'The post tells its network');
    });
  }

  testWidgets('Should show a poll without an end', (tester) async {
    final poll = {
      'expires_at': null,
      'options': [
        for (var i = 0; i < 5; i++) {'title': 'Choice $i', 'votes_count': i},
      ],
    };
    await pumpChains(tester, [_conversation('poll', changes: {'poll': poll})]);

    expect(find.textContaining('Choice 4'), findsOneWidget, reason: 'All the choices should show');
    expect(find.textContaining('10 votes'), findsOneWidget, reason: 'The votes should show without a date');
  });

  testWidgets('Should show the warning of the author', (tester) async {
    await pumpChains(tester, [_conversation('link', changes: {'spoiler_text': 'Spoilers'})]);

    expect(find.textContaining('Spoilers', findRichText: true), findsOneWidget,
        reason: 'The reader should know before reading on');
  });
}

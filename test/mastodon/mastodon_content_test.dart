import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/network_badge.dart';
import 'package:quax/network/network_json.dart';

import '../tweet/pump_tweets.dart';
import 'mastodon_fixtures.dart';

TweetChain _chain(String name, {Json changes = const {}}) =>
    parseMastodonPage([{...mastodonFixture(name) as Json, ...changes}]).chains.single;

void main() {

  for (final name in ['poll', 'link', 'images', 'gif', 'quote', 'mention']) {
    testWidgets('Should show a post with: $name', (tester) async {
      await pumpChains(tester, [_chain(name)]);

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
    await pumpChains(tester, [_chain('poll', changes: {'poll': poll})]);

    expect(find.textContaining('Choice 4'), findsOneWidget, reason: 'All the choices should show');
    expect(find.textContaining('10 votes'), findsOneWidget, reason: 'The votes should show without a date');
  });
}

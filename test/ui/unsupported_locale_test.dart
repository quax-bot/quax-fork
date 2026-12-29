import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/generated/l10n.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import 'fake_images.dart';

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should show the home timeline in Esperanto', (tester) async {
    final conversations = parseHomePosts(fixture('HomeTimeline', 'vars-2a4d9c', unstable: true).body).conversations;
    await pumpChains(tester, conversations, locale: const Locale('eo'));

    expect(tester.takeException(), isNull,
        reason: 'Flutter and intl have no Esperanto data, so the app should fall back to English for them');
    expectEveryTweetRendered(conversations);
    expect(L10n.current.language, 'Lingvo', reason: 'Only what Flutter and intl lack should fall back to English');
  });
}

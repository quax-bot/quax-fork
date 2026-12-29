import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_timeline.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should show every tweet of the home timeline', (tester) async {
    final conversations = parseHomePosts(fixture('HomeTimeline', 'vars-2a4d9c', unstable: true).body).conversations;
    await pumpChains(tester, conversations);

    expect(postsOf(conversations), isNotEmpty, reason: 'The home timeline should list tweets');
    expectEveryTweetRendered(conversations);
  });
}

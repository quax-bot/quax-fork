import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/constants.dart';
import 'package:quax/post/media.dart';
import 'package:quax/tweet/_media.dart';

import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'pump_tweets.dart';

const _photo = Photo('https://x.test/a.jpg', width: 400, height: 300);
const _video = Video('https://x.test/a.jpg', width: 400, height: 300, sources: []);

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  Future<(double counter, double middle)> pumpMedia(WidgetTester tester, Media first) async {
    await pumpInApp(
      tester,
      withAppModels(TweetMedia(sensitive: false, media: [first, _photo], username: 'quax')),
      // Without the player, which the tests do not have
      prefs: {optionMediaDisableAutoload: true},
      settle: false,
    );
    return (tester.getCenter(find.text('1 / 2')).dx, tester.getCenter(find.byType(TweetMedia)).dx);
  }

  testWidgets('Should count the photos at the right', (tester) async {
    final (counter, middle) = await pumpMedia(tester, _photo);

    expect(counter, greaterThan(middle), reason: 'Nothing else is at the right of a photo');
  });

  testWidgets('Should count a video away from its buttons', (tester) async {
    final (counter, middle) = await pumpMedia(tester, _video);

    expect(counter, lessThan(middle), reason: 'At the right, the counter would hide the sound button and take its taps');
  });
}

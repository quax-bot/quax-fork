import 'dart:io';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/x_card.dart';
import 'package:quax/constants.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/post.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/_expandable_tweet_text.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/tweet/attachments/grok_card.dart';
import 'package:quax/tweet/attachments/poll_card.dart';
import 'package:quax/tweet/attachments/post_attachment.dart';
import 'package:quax/ui/sized_image.dart';
import 'package:quax/ui/user_avatar.dart';

import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'card_fixtures.dart';
import 'pump_tweets.dart';

/// The address and the name of each call the platform receives from the card: links opened, browser asked for.
class _PlatformSpy {
  final urls = <String>[];
  var browserAsked = false;

  _PlatformSpy() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/url_launcher'), (call) async {
      urls.add((call.arguments as Map)['url'] as String);
      return true;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('browser_resolver'), (call) async {
      browserAsked = true;
      return 'com.android.chrome';
    });
    messenger.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/package_info'), (call) async => {
          'appName': 'QuaX',
          'packageName': 'com.teskann.quax',
          'version': '1.2.3',
          'buildNumber': '1',
        });
  }
}

/// The card of [post], or [card] as the app reads it. Null when it hides it.
Widget? _cardOf(Post post, [Map<String, dynamic>? card]) {
  final attachment = card == null
      ? post.attachments.singleWhere((attachment) => attachment is! Quote)
      : cardOfX(card, (link) => link);
  return attachment == null ? null : PostAttachment(attachment, post: post);
}

/// Draws the card of [post], or [card] when a copy of it was broken on purpose, with the settings [prefs].
Future<void> _pumpCard(WidgetTester tester, Post post,
        {Map<String, dynamic>? card, Map<String, dynamic> prefs = const {}}) =>
    pumpInApp(tester, withAppModels(SingleChildScrollView(child: _cardOf(post, card))), settle: false, prefs: prefs);

/// The address of every network image the card draws, in order.
List<String> thumbnails() => find
    .byType(ExtendedImage)
    .evaluate()
    .map((element) => ((element.widget as ExtendedImage).image as ExtendedNetworkImageProvider).url)
    .toList();

Finder grokQuestion(String question) => find.byWidgetPredicate(
    (w) => w is ExpandableTweetText && TextSpan(children: w.textSpans).toPlainText() == question);

void expectUnsupported(String reason) =>
    expect(find.textContaining("isn't supported yet"), findsOneWidget, reason: reason);

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  final grok = detailTweet(grokShareTweet);
  final carousel = detailTweet(carouselTweet);
  final grokCard = rawCard(grokShareTweet);
  final carouselCard = rawCard(carouselTweet);
  final grokUnified = unifiedOf(grokCard);
  final carouselUnified = unifiedOf(carouselCard);

  group('Unified cards', () {
    testWidgets('Should show every image of a carousel card, with its page', (tester) async {
      await _pumpCard(tester, carousel);

      final expected = (carouselUnified['component_objects']['swipeable_media_1']['data']['media_list'] as List)
          .map((item) => carouselUnified['media_entities'][item['id']]['media_url_https']);
      expect(tester.widget<TweetMedia>(find.byType(TweetMedia)).media.map((media) => media.pictureUrl), expected,
          reason: 'Each image of the carousel should be swiped through, in the order the card lists them');
      expect(find.textContaining('Tap to read'), findsOneWidget, reason: 'The card should show its title');
      expect(find.text('uefa.com'), findsOneWidget, reason: 'The card should show the site it leads to');
    });

    testWidgets('Should read a carousel card as X sends it, binding values in a list', (tester) async {
      await _pumpCard(tester, carousel, card: carouselCard);

      expect(carouselCard['binding_values'], isA<List<dynamic>>(), reason: 'X sends the binding values in a list');
      expect(find.byType(TweetMedia), findsOneWidget, reason: 'The list form of binding values should be understood');
    });

    testWidgets('Should read a carousel card as older versions saved it, binding values by key', (tester) async {
      final values = {for (final entry in carouselCard['binding_values'] as List) entry['key'] as String: entry['value']};
      await _pumpCard(tester, carousel, card: {...carouselCard, 'binding_values': values});

      expect(find.byType(TweetMedia), findsOneWidget, reason: 'The posts already saved should keep their card');
    });

    testWidgets('Should show a Grok share as the question and the answer, without the markup of the answer',
        (tester) async {
      await _pumpCard(tester, grok);

      expect(find.text('Is this real?'), findsOneWidget, reason: 'The question of the conversation should be shown');
      expect(find.textContaining('Yes, the video is real footage', findRichText: true), findsOneWidget,
          reason: 'The answer of Grok should be shown');
      expect(find.textContaining('grok:render', findRichText: true), findsNothing,
          reason: 'The markup X puts in the answer should be removed');
    });

    testWidgets('Should show the picture of Grok from the card', (tester) async {
      await _pumpCard(tester, grok);

      expect(find.byType(UserAvatar), findsOneWidget, reason: 'The card carries the picture of Grok');
    });

    testWidgets('Should keep an icon where the picture of Grok goes when the card has none', (tester) async {
      final card = withUnified(grokCard, (unified) {
        unified['component_objects']['details_1']['data'].remove('grok_user');
      });
      await _pumpCard(tester, grok, card: card);

      expect(find.byIcon(Icons.auto_awesome), findsOneWidget, reason: 'There should be no hole where the picture goes');
    });

    testWidgets('Should let the long answer of a Grok share be expanded', (tester) async {
      await _pumpCard(tester, grok);

      expect(find.text('Show more'), findsOneWidget, reason: 'A truncated answer should offer to show the rest');
      await tester.tap(find.text('Show more'));
      await tester.pump();
      expect(find.text('Show more'), findsNothing, reason: 'Once expanded, the answer should not offer more');
    });

    testWidgets('Should cope with a Grok share that has no answer', (tester) async {
      final card = withUnified(grokCard, (unified) {
        final data = unified['component_objects']['details_1']['data'];
        data['conversation_preview'] = (data['conversation_preview'] as List).take(1).toList();
      });
      await _pumpCard(tester, grok, card: card);

      expect(tester.takeException(), isNull, reason: 'A missing answer should not fail the card');
      expect(find.text('Is this real?'), findsOneWidget, reason: 'The question should still be shown');
    });

    testWidgets('Should let a question longer than three lines be expanded', (tester) async {
      final tweet = detailTweet(longQuestionGrokShareTweet);
      await _pumpCard(tester, tweet);

      final question = grokQuestion(GrokShare.fromUnifiedCard(unifiedOf(rawCard(longQuestionGrokShareTweet)))!.question);
      expect(find.descendant(of: question, matching: find.text('Show more')), findsOneWidget,
          reason: 'A long question should be cut after three lines and offer to show the rest');
      await tester.tap(find.descendant(of: question, matching: find.text('Show more')));
      await tester.pump();
      expect(find.descendant(of: question, matching: find.text('Show more')), findsNothing,
          reason: 'Once expanded, the question should not offer more');
    });

    testWidgets('Should show a short question whole', (tester) async {
      await _pumpCard(tester, detailTweet(shortGrokShareTweet));

      expect(find.descendant(of: grokQuestion('this is a test discussion with you !'), matching: find.text('Show more')),
          findsNothing, reason: 'A question that fits should not offer more');
    });

    testWidgets('Should show an image website card with its page', (tester) async {
      final tweet = imageWebsiteTweet();
      final details = unifiedOf(rawCard(tweet.id, unstable: true))['component_objects']['details_1']['data'];
      await _pumpCard(tester, tweet);

      expect(find.text(details['title']['content']), findsOneWidget, reason: 'The title of the page should be shown');
      expect(find.text(details['subtitle']['content']), findsOneWidget, reason: 'The site it leads to should be shown');
    });
  });

  testWidgets('Should show the picture of a broadcast in a quote, not a player', (tester) async {
    const picture = 'https://pbs.twimg.com/broadcast.jpg';
    final card = {
      'name': '745291183405076480:broadcast',
      'binding_values': {
        'card_url': {'string_value': 'https://t.co/live'},
        'broadcast_thumbnail_large': {
          'image_value': {'url': picture},
        },
        for (final MapEntry(:key, :value) in {
          'media_key': 'key',
          'width': '1280',
          'height': '720',
          'title': 'Live now',
        }.entries)
          'broadcast_$key': {'string_value': value},
        'broadcaster_username': {'string_value': 'quax_tests'},
      },
    };
    await pumpInApp(
      tester,
      withAppModels(AttachmentBlock(child: _cardOf(grok, card)!)),
      settle: false,
    );

    expect(find.text('Live now'), findsOneWidget, reason: 'The title of the broadcast should be shown');
    expect(find.byType(TweetVideo), findsNothing, reason: 'A player does not fit in the small picture of a quoted link');
    expect(tester.widget<SizedImage>(find.byType(SizedImage)).url, picture,
        reason: 'The picture of the broadcast should stand for it');
  });

  group('Polls with images', () {
    final poll = detailTweet(imagePollTweet);
    final pollCard = rawCard(imagePollTweet);
    String imageUrl(int choice, String size) => (pollCard['binding_values'] as List)
        .singleWhere((entry) => entry['key'] == 'choice${choice}_image$size')['value']['image_value']['url'];
    Map<String, dynamic> pollWithout(String key) => {
      ...pollCard,
      'binding_values': [
        for (final entry in pollCard['binding_values'] as List)
          if (!(entry['key'] as String).startsWith(key)) entry,
      ],
    };

    testWidgets('Should show each choice with its label and its image', (tester) async {
      await _pumpCard(tester, poll);

      for (final label in ['Option A', 'Option B', 'Option C']) {
        expect(find.text(label), findsOneWidget, reason: 'The choice $label should be shown');
      }
      expect(thumbnails(), [1, 2, 3].map((choice) => imageUrl(choice, '_large')),
          reason: 'Each choice should show its image, in the size the image quality setting asks for');
    });

    testWidgets('Should open the original image of the tapped choice, the other choices a swipe away', (tester) async {
      await _pumpCard(tester, poll);
      await tester.tap(find.byType(ExtendedImage).at(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final viewer = tester.widget<TweetMediaView>(find.byType(TweetMediaView));
      expect(viewer.media.map((media) => media.pictureUrl),
          [1, 2, 3].map((choice) => imageUrl(choice, '_original')),
          reason: 'The viewer should hold the full-size image of every choice, in order');
      expect(viewer.initialIndex, 1, reason: 'The viewer should open on the image that was tapped');
    });

    testWidgets('Should still show a choice that has no image', (tester) async {
      await _pumpCard(tester, poll, card: pollWithout('choice2_image'));

      expect(find.text('Option B'), findsOneWidget, reason: 'A choice without image should keep its bar');
      expect(thumbnails(), [1, 3].map((choice) => imageUrl(choice, '_large')),
          reason: 'Only the choices that have an image should show one');
    });

    testWidgets('Should show no image when images are disabled', (tester) async {
      await _pumpCard(tester, poll, prefs: {optionImageQuality: 'disabled'});

      expect(find.text('Option A'), findsOneWidget, reason: 'The poll should still be shown');
      expect(thumbnails(), isEmpty, reason: 'No image should be loaded when the setting disables them');
    });

    testWidgets('Should write the votes and the end of the poll in the color of the theme', (tester) async {
      await _pumpCard(tester, poll);

      final footer = find.textContaining('End', findRichText: true).evaluate().single;
      expect((footer.widget as RichText).text.style?.color, Theme.of(footer).colorScheme.onSurfaceVariant,
          reason: 'The footer should be readable in light mode, not white on a light card');
    });

    testWidgets('Should count the choices of a poll with images that does not give their number',
        (tester) async {
      await _pumpCard(tester, poll, card: pollWithout('choice_count'));

      expect(find.byType(PollCard), findsOneWidget, reason: 'The labels tell how many choices there are');
    });
  });
  group('Opening links', () {
    testWidgets('Should open the conversation when a Grok share is tapped', (tester) async {
      final spy = _PlatformSpy();
      await _pumpCard(tester, grok);
      await tester.tap(find.text('Is this real?'));

      expect(spy.urls, [grokUnified['destination_objects']['destination_1']['data']['url_data']['url']],
          reason: 'The card should lead to the shared conversation');
    });

    testWidgets('Should open the conversation when the answer of a Grok share is tapped', (tester) async {
      final spy = _PlatformSpy();
      await _pumpCard(tester, grok);
      await tester.tap(find.textContaining('Yes, the video is real footage', findRichText: true));

      expect(spy.urls, hasLength(1), reason: 'Selecting text should not stop the card from opening');
    });

    testWidgets('Should open the page of a carousel when its title is tapped', (tester) async {
      final spy = _PlatformSpy();
      await _pumpCard(tester, carousel);
      await tester.ensureVisible(find.textContaining('Tap to read'));
      await tester.tap(find.textContaining('Tap to read'));

      expect(spy.urls, [carouselUnified['destination_objects']['browser_1']['data']['url_data']['url']],
          reason: 'The card should lead to the page it advertises');
    });

    testWidgets('Should open the page of an image website card when tapped', (tester) async {
      final spy = _PlatformSpy();
      final tweet = imageWebsiteTweet();
      final unified = unifiedOf(rawCard(tweet.id, unstable: true));
      final site = unified['component_objects']['details_1']['data']['subtitle']['content'];
      await _pumpCard(tester, tweet);
      await tester.ensureVisible(find.text(site));
      await tester.tap(find.text(site));

      expect(spy.urls, [unified['destination_objects']['browser_1']['data']['url_data']['url']],
          reason: 'The card should lead to the page');
    });

    testWidgets('Should offer to report an unsupported card with the link of its tweet', (tester) async {
      final spy = _PlatformSpy();
      await _pumpCard(tester, grok, card: {...grokCard, 'name': 'brand_new_card'});
      await tester.tap(find.widgetWithText(FilledButton, 'Report'));
      await tester.pump();

      expect(Uri.parse(spy.urls.single).queryParameters['title'],
          contains('https://x.com/elonmusk/status/$grokShareTweet'),
          reason: 'The issue should name the tweet whose card cannot be drawn');
    });

    testWidgets('Should open the tweet in the browser from an unsupported card', (tester) async {
      final spy = _PlatformSpy();
      await _pumpCard(tester, grok, card: {...grokCard, 'name': 'brand_new_card'});
      await tester.tap(find.widgetWithText(TextButton, 'Open in browser'));
      await tester.pump();

      expect(spy.browserAsked, isTrue, reason: 'The tweet should be opened in the default browser of the phone');
    });
  });

  group('Ads', () {
    testWidgets('Should hide an ad to install an app without any error', (tester) async {
      final card = withUnified(carouselCard, (unified) => unified['type'] = 'video_app');
      await _pumpCard(tester, carousel, card: card);

      expect(find.textContaining("isn't supported yet"), findsNothing,
          reason: 'An ad of X should be hidden, not reported as an unsupported card');
      expect(find.byType(TweetMedia), findsNothing, reason: 'Nothing of the ad should be drawn');
      expect(find.text('uefa.com'), findsNothing, reason: 'The ad should not lead anywhere');
    });
  });

  group('Unsupported cards', () {
    testWidgets('Should say a card of an unknown name is not supported', (tester) async {
      await _pumpCard(tester, grok, card: {...grokCard, 'name': 'brand_new_card'});

      expectUnsupported('A card QuaX cannot draw should say so instead of vanishing');
      expect(find.widgetWithText(FilledButton, 'Report'), findsOneWidget,
          reason: 'The card should offer to report the problem');
      expect(find.widgetWithText(TextButton, 'Open in browser'), findsOneWidget,
          reason: 'The card should offer to read the post on X');
    });

    testWidgets('Should say a unified card of an unknown type is not supported', (tester) async {
      final card = withUnified(carouselCard, (unified) => unified['type'] = 'something_new');
      await _pumpCard(tester, carousel, card: card);

      expectUnsupported('An unknown unified type should not render as a blank');
    });

    testWidgets('Should say a typeless unified card that is not a Grok share is not supported', (tester) async {
      final card = withUnified(grokCard, (unified) {
        unified['component_objects']['details_1']['type'] = 'something_new';
      });
      await _pumpCard(tester, grok, card: card);

      expectUnsupported('A card without type nor known component should be reported as unsupported');
    });

    testWidgets('Should say a Grok share without destination is not supported', (tester) async {
      final card = withUnified(grokCard, (unified) => unified.remove('destination_objects'));
      await _pumpCard(tester, grok, card: card);

      expectUnsupported('A conversation that cannot be opened should fall back to the unsupported card');
    });

    testWidgets('Should say a carousel without destination is not supported', (tester) async {
      final card = withUnified(carouselCard, (unified) => unified.remove('destination_objects'));
      await _pumpCard(tester, carousel, card: card);

      expect(tester.takeException(), isNull, reason: 'A missing destination should not throw');
      expectUnsupported('A carousel that cannot be opened should fall back to the unsupported card');
    });

    testWidgets('Should say a carousel whose images are unknown is not supported', (tester) async {
      final card = withUnified(carouselCard, (unified) => unified['media_entities'] = {});
      await _pumpCard(tester, carousel, card: card);

      expectUnsupported('A carousel with no image to show should fall back to the unsupported card');
    });

    testWidgets('Should say a carousel without title is not supported', (tester) async {
      final card = withUnified(carouselCard, (unified) {
        unified['component_objects']['details_1']['data'].remove('title');
      });
      await _pumpCard(tester, carousel, card: card);

      expectUnsupported('A carousel that cannot be titled should fall back to the unsupported card');
    });

    testWidgets('Should say a unified card without payload is not supported', (tester) async {
      await _pumpCard(tester, grok, card: {...grokCard, 'binding_values': <dynamic>[]});

      expectUnsupported('A unified card whose payload is missing should be reported as unsupported');
    });
  });
}

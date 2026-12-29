import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/x_card.dart';
import 'package:quax/constants.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/profile/profile_arguments.dart';
import 'package:quax/tweet/_expandable_tweet_text.dart';
import 'package:quax/tweet/attachments/grok_avatar.dart';
import 'package:quax/tweet/attachments/grok_card.dart';
import 'package:quax/ui/locale_fallback.dart';

import '../ui/pump_app.dart';
import 'card_fixtures.dart';

void main() {
  final grok = unifiedOf(rawCard(grokShareTweet));
  final carousel = unifiedOf(rawCard(carouselTweet));

  group('GrokShare', () {
    test('Should read the question, the answer and the picture of Grok from the card', () {
      final share = GrokShare.fromUnifiedCard(grok)!;
      final grokUser = grok['component_objects']['details_1']['data']['grok_user'];

      expect(share.question, 'Is this real?', reason: 'The USER message is the question');
      expect(share.answer, startsWith('Yes, the video is real footage'), reason: 'The AGENT message is the answer');
      expect(share.answer, isNot(contains('grok:render')), reason: 'The render markup should be removed from the answer');
      expect(share.uri, grok['destination_objects']['destination_1']['data']['url_data']['url'],
          reason: 'The card should lead to the conversation');
      expect(share.grokImageUrl, grokUser['profile_image_url_https'], reason: 'The picture comes with the card');
      expect(share.grokScreenName, 'grok', reason: 'The avatar should open the profile the card names');
    });

    test('Should fall back to @grok when the card does not name the account', () {
      final card = withUnified(rawCard(grokShareTweet), (unified) {
        unified['component_objects']['details_1']['data'].remove('grok_user');
      });
      final share = GrokShare.fromUnifiedCard(unifiedOf(card))!;

      expect([share.grokScreenName, share.grokImageUrl], ['grok', null],
          reason: 'Without grok_user the avatar should still open the profile of Grok');
    });

    test('Should give nothing when the conversation or its link is missing', () {
      final withoutPreview = withUnified(rawCard(grokShareTweet), (unified) {
        unified['component_objects']['details_1']['data'].remove('conversation_preview');
      });
      final withoutDestination = withUnified(rawCard(grokShareTweet), (unified) {
        unified.remove('destination_objects');
      });

      expect(GrokShare.fromUnifiedCard(unifiedOf(withoutPreview)), isNull,
          reason: 'A card without conversation cannot be drawn');
      expect(GrokShare.fromUnifiedCard(unifiedOf(withoutDestination)), isNull,
          reason: 'A card without destination has nowhere to lead to');
    });
  });

  group('Image carousel card', () {
    test('Should read the page, its title and its images', () {
      final card = cardOfX(rawCard(carouselTweet), (link) => link) as LinkPreview;

      expect(card.url, carousel['destination_objects']['browser_1']['data']['url_data']['url'],
          reason: 'The card should lead to the page');
      expect(card.title, contains('Tap to read'), reason: 'The title of the page should be kept');
      expect(card.site, 'uefa.com', reason: 'The site should be kept');
      expect(card.media.length, 4, reason: 'Every image listed by the card should be kept');
    });

    test('Should give nothing when the title is missing', () {
      final card = withUnified(rawCard(carouselTweet), (unified) {
        unified['component_objects']['details_1']['data'].remove('title');
      });

      expect(cardOfX(card, (link) => link), isA<NativeAttachment>(),
          reason: 'A card that cannot be titled falls back to the unsupported card');
    });
  });

  group('GrokAvatar', () {
    testWidgets('Should open the profile of the account the card names when tapped', (tester) async {
      Object? opened;
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        onGenerateRoute: (settings) {
          if (settings.name == routeProfile) opened = settings.arguments;
          return MaterialPageRoute(
              builder: (_) => const Scaffold(body: GrokAvatar(imageUrl: null, screenName: 'grok')));
        },
      ));
      await tester.tap(find.byType(GrokAvatar));
      await tester.pump();

      expect((opened as ProfileScreenArguments?)?.account.handle, 'grok',
          reason: 'Tapping the picture should open the profile of Grok');
    });
  });

  group('ExpandableTweetText', () {
    testWidgets('Should grow gradually when expanded, not jump', (tester) async {
      final text = List.filled(80, 'a long sentence here.').join(' ');
      await pumpInApp(tester, SingleChildScrollView(child: ExpandableTweetText(textSpans: [TextSpan(text: text)])),
          settle: false);
      final collapsed = tester.getSize(find.byType(ExpandableTweetText)).height;

      await tester.tap(find.text('Show more'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final midway = tester.getSize(find.byType(ExpandableTweetText)).height;
      await tester.pumpAndSettle();
      final expanded = tester.getSize(find.byType(ExpandableTweetText)).height;

      expect(midway, allOf(greaterThan(collapsed), lessThan(expanded)),
          reason: 'The height should be part way through while the text unfolds');
    });
  });
}

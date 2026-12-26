import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/article/article.dart';
import 'package:quax/status.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/ui/errors.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/pump_app.dart';

Map<String, dynamic> block(String type, String text, {List<Map<String, dynamic>> links = const []}) => {
  'type': type,
  'text': text,
  'entityRanges': links,
};

Article article(List<Map<String, dynamic>> blocks) => Article.fromGraphqlJson({
  'title': 'The title',
  'content_state': {
    'blocks': blocks,
    'entityMap': [
      {
        'key': '0',
        'value': {
          'type': 'LINK',
          'data': {'url': 'https://flutter.dev'},
        },
      },
    ],
  },
  'media_entities': <dynamic>[],
});

Future<void> open(WidgetTester tester, List<Map<String, dynamic>> blocks) => pumpInApp(
  tester,
  SingleChildScrollView(
    child: ArticleWidget(
      article: article(blocks),
      username: 'flutterdev',
      expand: true,
      onTap: null,
      bottomBar: const Text('The buttons'),
    ),
  ),
);

/// The style of [text] in the article, whichever span holds it.
TextStyle styleOf(WidgetTester tester, String text) {
  TextStyle? style;
  for (final widget in tester.widgetList<Text>(find.byType(Text))) {
    widget.textSpan?.visitChildren((span) {
      if (span is TextSpan && span.text == text) style = span.style;
      return style == null;
    });
  }
  return style!;
}

void main() {
  testWidgets('Should write the text of an article as large as an opened post', (tester) async {
    await open(tester, [block('unstyled', 'A paragraph'), block('unordered-list-item', 'An item')]);

    expect(styleOf(tester, 'A paragraph').fontSize, 18, reason: 'A paragraph should be as large as an opened post');
    expect(styleOf(tester, 'An item').fontSize, 18, reason: 'An item of a list should be as large as a paragraph');
  });

  testWidgets('Should tell the levels of headings apart', (tester) async {
    await open(tester, [
      block('header-one', 'First'),
      block('header-two', 'Second'),
      block('header-three', 'Third'),
      block('unstyled', 'Text'),
    ]);

    final sizes = ['First', 'Second', 'Third', 'Text'].map((text) => styleOf(tester, text).fontSize!).toList();
    expect(sizes, [
      24,
      22,
      20,
      18,
    ], reason: 'Each level should be smaller than the one above, and larger than the text');
  });

  testWidgets('Should number each list from 1', (tester) async {
    await open(tester, [
      block('ordered-list-item', 'a'),
      block('ordered-list-item', 'b'),
      block('unstyled', 'between'),
      block('ordered-list-item', 'c'),
    ]);

    expect(find.text('1.'), findsNWidgets(2), reason: 'A list after a paragraph should start again from 1');
    expect(find.text('2.'), findsOneWidget, reason: 'Items that follow each other should be counted');
  });

  testWidgets('Should show a link in color, without underline', (tester) async {
    await open(tester, [
      block(
        'unstyled',
        'See Flutter',
        links: [
          {'key': 0, 'offset': 4, 'length': 7},
        ],
      ),
    ]);

    expect(styleOf(tester, 'Flutter').decoration, isNull, reason: 'Links are not underlined elsewhere in the app');
    expect(styleOf(tester, 'Flutter').color, isNot(styleOf(tester, 'See ').color), reason: 'A link should stand out');
    TapGestureRecognizer? tap;
    tester.widget<Text>(find.textContaining('Flutter')).textSpan!.visitChildren((span) {
      if (span is TextSpan && span.text == 'Flutter') tap = span.recognizer as TapGestureRecognizer?;
      return true;
    });
    expect(tap, isNotNull, reason: 'A link should react to a tap');
  });

  testWidgets('Should show the buttons of the post under the title, like X', (tester) async {
    await open(tester, [block('unstyled', 'A paragraph')]);

    final top = tester.getTopLeft(find.text('The buttons')).dy;
    expect(
      top,
      greaterThan(tester.getTopLeft(find.text('The title')).dy),
      reason: 'The buttons should follow the title',
    );
    expect(top, lessThan(tester.getTopLeft(find.text('A paragraph')).dy), reason: 'The text should come after them');
  });

  testWidgets('Should join the paragraphs of a quote', (tester) async {
    await open(tester, [
      block('blockquote', 'First'),
      block('blockquote', 'Second'),
      block('unstyled', 'between'),
      block('blockquote', 'Other'),
    ]);

    final bars = find.byWidgetPredicate((widget) => widget is Container && widget.constraints?.maxWidth == 3);
    expect(bars, findsNWidgets(2), reason: 'Paragraphs that follow each other are one quote, with one bar');
  });

  group('A recorded article that embeds posts', () {
    const id = '2011957172821737574';
    final posts = fixturesOf('TweetResultsByRestIds').first;

    Future<List<Uri>> openArticle(WidgetTester tester, {bool withPosts = true}) async {
      final requested = <Uri>[];
      await ignoringOverflow(
        () => pumpScreen(
          tester,
          const StatusScreen(),
          arguments: StatusScreenArguments(id: id, username: null),
          fixtures: {
            'TweetDetail': fixture('TweetDetail', id, unstable: true),
            if (withPosts) 'TweetResultsByRestIds': posts,
          },
          requestedUris: requested,
        ),
      );
      return requested;
    }

    Finder embedded() => find.byWidgetPredicate((widget) => widget is TweetTile && widget.isQuotedTweet);

    testWidgets('Should show each post, all loaded by the request of the website', (tester) async {
      final requested = await openArticle(tester);

      final ids = posts.variables['tweetIds'] as List<dynamic>;
      expect(
        tester.widgetList<TweetTile>(embedded()).map((tile) => tile.tweet.idStr),
        ids,
        reason: 'Every embedded post should show, in the order of the article',
      );
      final request = requested.singleWhere((uri) => uri.path.endsWith('TweetResultsByRestIds'));
      expect(request.pathSegments, contains(posts.queryId), reason: 'X only answers the current query');
      expect(
        jsonDecode(request.queryParameters['variables']!),
        posts.variables,
        reason: 'The request should look like the one of the website',
      );
    });

    testWidgets('Should keep the article readable when its posts do not load', (tester) async {
      await openArticle(tester, withPosts: false);

      expect(find.byType(ErrorCard), findsWidgets, reason: 'The reader should know a post is missing, and can retry');
      expect(find.textContaining('mastered the art'), findsWidgets, reason: 'The text should still be there');
    });

    testWidgets('Should go through every photo of the article full screen', (tester) async {
      await openArticle(tester);

      final cover = tester.widget<TweetMedia>(find.byType(TweetMedia).first);
      expect(cover.media, hasLength(1), reason: 'The cover stands alone in the article');
      expect(cover.fullScreenMedia!.length, greaterThan(1), reason: 'Full screen, the other photos should follow it');
      expect(cover.fullScreenMedia, contains(cover.media.single), reason: 'Full screen should open on the cover');
    });

    testWidgets('Should not build the article again when scrolling back to it from the replies', (tester) async {
      await openArticle(tester);
      final built = tester.element(find.byType(ArticleWidget).first);
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first).position;

      await ignoringOverflow(() async {
        scroll.jumpTo(scroll.maxScrollExtent);
        await tester.pump();
      });
      expect(find.byType(ArticleWidget), findsNothing, reason: 'The replies should have taken the whole screen');
      await ignoringOverflow(() async {
        scroll.jumpTo(0);
        await tester.pump();
      });

      expect(
        tester.element(find.byType(ArticleWidget).first),
        same(built),
        reason: 'Building a long article freezes the scroll',
      );
    });
  });
}

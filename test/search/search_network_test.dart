import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/constants.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';
import 'package:quax/search/search.dart';
import 'package:quax/search/search_arguments.dart';
import 'package:quax/search/search_filters_button.dart';
import 'package:quax/search/search_network.dart';
import 'package:quax/subscriptions/follow_button.dart';
import 'package:quax/trends/_tabs.dart';
import 'package:quax/tweet/conversation.dart';

import '../bluesky/bluesky_fixtures.dart';
import '../fixture_client.dart';
import '../fixtures.dart';
import '../mastodon/mastodon_fixtures.dart';
import '../pump_route.dart';
import '../trends/pump_trends.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';

final _fixtures = {'SearchTimeline': fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true)};

List<Uri> _answerBluesky() => answerAsBluesky({
  'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts'),
  'app.bsky.unspecced.getTrends': blueskyFixture('trends'),
  'app.bsky.feed.getFeed': blueskyFixture('feed'),
});

/// Opens the search page, with the results behind its bar.
Future<void> _openSearchPage(WidgetTester tester, {String network = 'x'}) async {
  Twitter.client = FixtureTwitterClient(_fixtures);
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await pumpInApp(
    tester,
    withAppModels(
      Navigator(
        onGenerateRoute: (settings) => MaterialPageRoute(
          settings: settings,
          builder: (_) => settings.name == routeSearch ? const ResultsScreen() : trendsScreenWithModels(),
        ),
      ),
    ),
    settle: false,
    prefs: {optionSearchNetwork: network},
  );
  await pumpUntilLoaded(tester);
}

Future<void> _openResults(WidgetTester tester, SearchTab tab, {String query = 'flutter'}) => pumpScreen(
  tester,
  const ResultsScreen(),
  arguments: SearchArguments(const XNetwork(), tab, query: query),
  fixtures: _fixtures,
);

Future<void> _pick(WidgetTester tester, String network) async {
  await tester.tap(find.byType(SearchNetworkButton));
  await pumpTransition(tester);
  await tester.tap(find.widgetWithText(ListTile, network).last);
  await pumpTransition(tester);
  await pumpUntilLoaded(tester);
}

SocialNetwork _shown(WidgetTester tester) =>
    tester.widget<SearchNetworkButton>(find.byType(SearchNetworkButton).last).network;

Iterable<String> _tabs(WidgetTester tester) =>
    tester.widgetList<Text>(find.descendant(of: find.byType(TabBar), matching: find.byType(Text))).map((t) => t.data!);

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  group('Search page', () {
    testWidgets('Should search X unless the user picks another network', (tester) async {
      await _openSearchPage(tester);

      expect(_shown(tester), isA<XNetwork>(), reason: 'X is the network of the app');
      expect(find.byType(TrendsTabBar), findsOneWidget, reason: 'The places of the trends are those of X');
      expect(find.byType(SearchFiltersButton), findsOneWidget, reason: 'X has filters');
    });

    testWidgets('Should start with the network of the settings', (tester) async {
      _answerBluesky();
      await _openSearchPage(tester, network: 'bluesky');

      expect(_shown(tester), isA<BlueskyNetwork>(), reason: 'The user prefers Bluesky');
    });

    testWidgets('Should follow the network of the settings when it changes', (tester) async {
      _answerBluesky();
      await _openSearchPage(tester);

      PrefService.of(
        tester.element(find.byType(SearchNetworkButton)),
        listen: false,
      ).set(optionSearchNetwork, 'bluesky');
      await tester.pump();
      await pumpUntilLoaded(tester);

      expect(_shown(tester), isA<BlueskyNetwork>(), reason: 'The setting should apply without a restart');
    });

    testWidgets('Should show the trends of the network picked', (tester) async {
      _answerBluesky();
      await _openSearchPage(tester);
      await _pick(tester, 'Bluesky');

      final names = (blueskyFixture('trends')['trends'] as List).map((trend) => trend['displayName'] as String);
      expect(find.text(names.first), findsOneWidget, reason: 'The trends of Bluesky should replace those of X');
      expect(find.byType(TrendsTabBar), findsNothing, reason: 'Bluesky has the same trends everywhere');
      expect(find.byType(SearchFiltersButton), findsOneWidget, reason: 'Bluesky has filters too');
    });

    testWidgets('Should search a trend of Mastodon, which is a hashtag', (tester) async {
      final sent = answerAsMastodon((uri) => mastodonFixture(uri.path.endsWith('/trends/tags') ? 'trends' : 'statuses'));
      await _openSearchPage(tester);
      await _pick(tester, 'Mastodon');
      final tag = (mastodonFixture('trends') as List).first['name'] as String;
      await tester.tap(find.text('#$tag'));
      await pumpTransition(tester);
      await pumpUntilLoaded(tester);

      expect(_shown(tester), isA<MastodonNetwork>(), reason: 'The search stays on the network of the trend');
      expect(find.byType(TweetConversation), findsWidgets, reason: 'Its posts should show');
      expect(sent.last.path, '/api/v1/timelines/tag/$tag', reason: 'The posts are those of the hashtag');
    });

    testWidgets('Should search a trend of Bluesky, and show its posts', (tester) async {
      final sent = _answerBluesky();
      await _openSearchPage(tester, network: 'bluesky');
      final trend = (blueskyFixture('trends')['trends'] as List).first;
      await tester.tap(find.text(trend['displayName'] as String));
      await pumpTransition(tester);
      await pumpUntilLoaded(tester);

      final name = trend['displayName'] as String;
      expect(find.byType(ResultsScreen), findsOneWidget, reason: 'A trend opens a search, like those of X');
      expect(find.widgetWithText(InputChip, name), findsOneWidget, reason: 'The trend is a filter of the search');
      expect(find.byType(TweetConversation), findsWidgets, reason: 'Its posts should show');
      expect(sent.last.queryParameters['feed'], endsWith('/${trend['topic']}'), reason: 'A trend has its own feed');
      expect(sent.searches, isEmpty, reason: 'Few posts hold the name of the trend');

      await tester.enterText(find.byType(SearchBar).last, 'flutter');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpUntilLoaded(tester);
      expect(sent.searches, isEmpty, reason: 'The words are searched among the posts of the trend');

      tester.widget<InputChip>(find.widgetWithText(InputChip, name)).onDeleted!();
      await pumpUntilLoaded(tester);
      expect(sent.searches.last.queryParameters, containsPair('query', 'flutter'), reason: 'The words are left alone');
    });


    testWidgets('Should search on the network picked', (tester) async {
      final sent = _answerBluesky();
      await _openSearchPage(tester, network: 'bluesky');
      await tester.enterText(find.byType(SearchBar), 'flutter');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpTransition(tester);
      await pumpUntilLoaded(tester);

      expect(_shown(tester), isA<BlueskyNetwork>(), reason: 'The results should be those of the network picked');
      expect(sent.searches.last.queryParameters, containsPair('query', 'flutter'), reason: 'Bluesky should get the words');
      expect(sent.searches.last.queryParameters, containsPair('sort', 'top'), reason: 'The first tab shows the top posts');
      expect(find.byType(TweetConversation), findsWidgets, reason: 'The posts found should show');
    });
  });

  group('Results', () {
    testWidgets('Should search the posts of a Bluesky account, and let the user add words', (tester) async {
      final sent = _answerBluesky();
      const author = Author(id: 'did:plc:z72i7hdynmk6r22z27h6tvur', handle: 'bsky.app', name: 'Bluesky');
      final posts = const BlueskyNetwork().search.postsOf(author);
      await pumpScreen(
        tester,
        const ResultsScreen(),
        arguments: SearchArguments(const BlueskyNetwork(), SearchTab.latest, query: '$posts '),
        fixtures: _fixtures,
      );

      expect(sent.searches.single.queryParameters, containsPair('authors', 'bsky.app'), reason: 'Only the posts of the account should come');
      expect(find.widgetWithText(InputChip, 'From @bsky.app'), findsOneWidget, reason: 'The account should show as a filter');
      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, isEmpty, reason: 'The bar should be free for the words');
    });

    testWidgets('Should keep the words and the tab when the network changes', (tester) async {
      final sent = _answerBluesky();
      await _openResults(tester, SearchTab.latest);
      await _pick(tester, 'Bluesky');

      expect(sent.searches.single.queryParameters, containsPair('query', 'flutter'), reason: 'The words should stay');
      expect(sent.searches.single.queryParameters, containsPair('sort', 'recent'), reason: 'The tab should stay');
    });

    testWidgets('Should only show what Bluesky has', (tester) async {
      _answerBluesky();
      await _openResults(tester, SearchTab.lists);
      await _pick(tester, 'Bluesky');

      expect(_tabs(tester), ['Top', 'Latest', 'Media', 'People'], reason: 'Bluesky has no search of lists');
      expect(find.byType(SearchFiltersButton), findsOneWidget, reason: 'Bluesky has filters too');
      expect(find.byType(FollowButton), findsNothing, reason: 'Only the searches of X can be followed');
    });

    testWidgets('Should find the filters again when back on X', (tester) async {
      final sent = _answerBluesky();
      await _openResults(tester, SearchTab.latest, query: 'flutter filter:links');
      await _pick(tester, 'Bluesky');
      expect(sent.searches.single.queryParameters['query'], 'flutter', reason: 'Bluesky should not get the filters of X');

      await _pick(tester, '𝕏');

      expect(
        tester.widget<SearchFiltersButton>(find.byType(SearchFiltersButton)).count,
        1,
        reason: 'A look at Bluesky should not lose the filters',
      );
    });

    testWidgets('Should keep the filters both networks have', (tester) async {
      final sent = _answerBluesky();
      await _openResults(tester, SearchTab.latest, query: 'flutter -dart -filter:replies min_faves:10 from:FlutterDev');
      await _pick(tester, 'Bluesky');

      final asked = sent.searches.single.queryParameters;
      expect(asked['query'], 'flutter -dart', reason: 'Bluesky reads the excluded words in the search');
      expect(asked['excludeReplies'], 'true', reason: 'Bluesky can leave the replies out');
      expect(asked, isNot(contains('authors')), reason: 'No account of Bluesky has such a handle');
      expect(
        tester.widget<SearchFiltersButton>(find.byType(SearchFiltersButton)).count,
        2,
        reason: 'Only the filters applied should count',
      );
      expect(find.byType(InputChip), findsNWidgets(2), reason: 'Only the filters applied should show');
    });

    testWidgets('Should keep the filters of X when those of Bluesky are edited', (tester) async {
      _answerBluesky();
      await _openResults(tester, SearchTab.latest, query: 'flutter -filter:replies min_faves:10');
      await _pick(tester, 'Bluesky');
      await tester.tap(find.byType(SearchFiltersButton));
      await pumpTransition(tester);
      await tester.tap(find.text('Clear all'));
      await tester.pump();
      await tester.tap(find.text('Show results'));
      await pumpTransition(tester);
      await pumpUntilLoaded(tester);
      expect(find.byType(InputChip), findsNothing, reason: 'The filters of Bluesky were cleared');

      await _pick(tester, '𝕏');

      expect(
        tester.widget<SearchFiltersButton>(find.byType(SearchFiltersButton)).count,
        1,
        reason: 'The likes, which Bluesky does not show, should stay',
      );
    });

    testWidgets('Should have no filters on Mastodon', (tester) async {
      _answerBluesky();
      await _openResults(tester, SearchTab.latest, query: 'flutter min_faves:10');
      await _pick(tester, 'Mastodon');

      expect(find.byType(SearchFiltersButton), findsNothing, reason: 'Mastodon only searches hashtags');
      expect(find.byType(InputChip), findsNothing, reason: 'Mastodon applies no filter');
    });

    testWidgets('Should send nothing to Bluesky without words', (tester) async {
      final sent = _answerBluesky();
      await _openResults(tester, SearchTab.latest, query: '');
      await _pick(tester, 'Bluesky');

      expect(sent.searches, isEmpty, reason: 'There is nothing to search');
    });
  });

  test('Should ask Bluesky for the posts with media in the Media tab', () async {
    final sent = _answerBluesky();
    final found = await Bluesky.searchPosts('flutter', SearchTab.media);

    expect(sent.searches.single.host, 'api.bsky.app', reason: 'public.api.bsky.app refuses the searches of posts');
    expect(sent.searches.single.queryParameters, containsPair('hasMedia', 'true'), reason: 'The tab only shows media');
    expect(found.nextCursor, isNull, reason: 'Bluesky refuses the next pages without an account');
    expect(
      found.conversations.map((conversation) => conversation.id),
      everyElement(predicate<String>(const BlueskyNetwork().owns)),
      reason: 'The posts should open on Bluesky',
    );
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/home/_feed.dart';
import 'package:quax/home/_feed_picker.dart';
import 'package:quax/home/home_feeds.dart';

import '../fixture_client.dart';
import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';

Future<void> _pump(WidgetTester tester, ShownFeedId shown, Widget body, {Map<String, dynamic> prefs = const {}}) {
  Twitter.client = FixtureTwitterClient({});
  return pumpInApp(
    tester,
    withAppModels(body),
    settle: false,
    prefs: {optionMediaDisableAutoload: true, ...prefs},
    aboveApp: (app) => Provider.value(value: shown, child: app),
  );
}

Future<void> _openFeeds(WidgetTester tester) async {
  await tester.tap(find.text('Following'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());
  useFreshDatabase();

  group('F22 the shown feed', () {
    testWidgets('Should be no feed when the home tab opens on For you', (tester) async {
      final shown = ShownFeedId()..showHomePage('feed');

      await _pump(
        tester,
        shown,
        FeedScreen(scrollController: FeedScrollController()),
        prefs: {optionHomeDefaultFeedTab: FeedTab.foryou.name},
      );

      expect(shown.id, isNull, reason: 'For you, the default tab of the home feed, is not a feed the refresh loads');
    });

    testWidgets('Should be no feed once For you is picked at the top of the main feed', (tester) async {
      final shown = ShownFeedId()..showHomePage('feed');
      await _pump(tester, shown, FeedScreen(scrollController: FeedScrollController()));
      expect(shown.id, followingFeedId, reason: 'The home feed opens on Following by default');

      await _openFeeds(tester);
      await tester.tap(find.text('For you'));
      await tester.pump(const Duration(seconds: 1));

      expect(shown.id, isNull, reason: 'For you, picked at the top, is not a feed the refresh loads');
    });

    testWidgets('Should show a group picked at the top in place, without opening a page', (tester) async {
      await tester.runAsync(() => createGroup('News', []));
      final shown = ShownFeedId()..showHomePage('feed');
      await _pump(tester, shown, FeedScreen(scrollController: FeedScrollController()));
      final page = tester.element(find.byType(FeedScreen));
      await tester.runAsync(() => page.read<GroupsModel>().reloadGroups());
      await tester.pump();

      await _openFeeds(tester);
      await tester.tap(find.text('News'));
      await settleFeed(tester);

      expect(shown.id, page.read<GroupsModel>().state.single.id, reason: 'The feed on screen should be the group');
      expect(
        find.descendant(of: find.byType(FeedPicker), matching: find.text('News')),
        findsOneWidget,
        reason: 'The name of the group should take the place of Following',
      );
      expect(Navigator.of(page).canPop(), isFalse, reason: 'The group should show in the home page itself');
    });

    testWidgets('Should go back to Following when the group shown is deleted', (tester) async {
      await tester.runAsync(() => createGroup('News', []));
      final shown = ShownFeedId()..showHomePage('feed');
      await _pump(tester, shown, FeedScreen(scrollController: FeedScrollController()));
      final groups = tester.element(find.byType(FeedScreen)).read<GroupsModel>();
      await tester.runAsync(groups.reloadGroups);
      await tester.pump();
      await _openFeeds(tester);
      await tester.tap(find.text('News'));
      await settleFeed(tester);

      await tester.runAsync(() => groups.deleteGroup(groups.state.single.id));
      await settleFeed(tester);

      expect(shown.id, followingFeedId, reason: 'A deleted feed would never be refreshed');
      expect(find.text('Following'), findsOneWidget, reason: 'The feed on screen should be Following');
    });

    testWidgets('Should show the group opened in place of one closing', (tester) async {
      final shown = ShownFeedId()..showHomePage('trending');
      final navigator = GlobalKey<NavigatorState>();
      Route<void> groupRoute(String id) => MaterialPageRoute(
        settings: RouteSettings(
          arguments: GroupScreenArguments(id: id, name: id),
        ),
        builder: (_) => const GroupScreen(),
      );

      await _pump(tester, shown, Navigator(key: navigator, onGenerateRoute: (_) => groupRoute('7')));
      await settleFeed(tester);
      expect(shown.id, '7', reason: 'The group opened over the tabs is on screen');

      navigator.currentState!.pushReplacement(groupRoute('8'));
      await settleFeed(tester);
      await tester.pumpAndSettle();

      expect(shown.id, '8', reason: 'The group that closed after the other one opened must not hide it');
    });
  });
}

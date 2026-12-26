import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/home/home_screen.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/ui/back_interceptors.dart';

import '../ui/pump_app.dart';

final _backInterceptors = BackInterceptors();
var _shownFeedId = ShownFeedId();

Future<Map<int, FocusNode>> pumpNavigation(WidgetTester tester, List<NavigationPage> pages) async {
  var focusNodes = <int, FocusNode>{};
  await pumpInApp(
    tester,
    Builder(
      builder: (context) => ScaffoldWithBottomNavigation(
        pages: pages,
        prefs: PrefService.of(context, listen: false),
        initialPage: 0,
        builder: (scrollControllers, nodes) {
          focusNodes = Map.of(nodes);
          return pages.map((page) => Text(page.id)).toList();
        },
      ),
    ),
    prefs: {optionShowNavigationLabels: true},
    aboveApp: (app) => MultiProvider(
      providers: [Provider.value(value: _backInterceptors), Provider.value(value: _shownFeedId)],
      child: app,
    ),
  );
  return focusNodes;
}

void useScreen(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
}

void main() {
  final [feed, subscriptions, search, _] = defaultHomePages;
  final groupTab = NavigationPage('group-42', (_) => 'Group', const Icon(Icons.group), const Icon(Icons.group));

  setUp(() => _shownFeedId = ShownFeedId());

  testWidgets('Should give a focus node to a home tab enabled after the start', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions]);
    final focusNodes = await pumpNavigation(tester, [feed, subscriptions, search]);

    expect(focusNodes.keys, [0, 1, 2],
        reason: 'The Search tab reads its focus node by index, so a tab added later needs one too');
  });

  testWidgets('Should select a home tab enabled after the start when it is tapped', (tester) async {
    useScreen(tester, const Size(400, 860));
    await pumpNavigation(tester, [feed, subscriptions]);
    await pumpNavigation(tester, [feed, subscriptions, search]);

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2,
        reason: 'The tab shown and the tab highlighted should be the Search tab that was tapped');
  });

  testWidgets('Should drop the focus node of a home tab that was disabled', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions, search]);
    final focusNodes = await pumpNavigation(tester, [feed, subscriptions]);

    expect(focusNodes.keys, [0, 1], reason: 'A removed tab should not keep a focus node');
  });

  testWidgets('Should give the back button to the tab on screen', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions]);
    expect(_backInterceptors.shownPage, feed.id, reason: 'The first tab shows at start');

    await tester.tap(find.text('Subscriptions'));
    await tester.pumpAndSettle();

    expect(_backInterceptors.shownPage, subscriptions.id,
        reason: 'A search left open in the subscriptions tab should close on back once that tab shows');
  });

  group('F22 the shown feed', () {
    testWidgets('Should follow the tab the user swipes to', (tester) async {
      await pumpNavigation(tester, [feed, groupTab]);
      expect(_shownFeedId.id, followingFeedId, reason: 'The first tab shows the main feed at start');

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();

      expect(_shownFeedId.id, '42', reason: 'Swiping to the group tab shows its feed');
    });

    testWidgets('Should follow the tab on screen when the tabs change', (tester) async {
      await pumpNavigation(tester, [feed, subscriptions]);
      await pumpNavigation(tester, [groupTab, subscriptions]);

      expect(_shownFeedId.id, '42', reason: 'The tab on screen became the group tab');
    });

    testWidgets('Should not change when a screen opens over the tabs', (tester) async {
      await pumpNavigation(tester, [feed, subscriptions]);

      Navigator.of(tester.element(find.text('feed'))).push(MaterialPageRoute(builder: (_) => const Text('Profile')));
      await tester.pumpAndSettle();

      expect(_shownFeedId.id, followingFeedId, reason: 'A profile opened over the feed leaves the feed shown');
    });
  });

  group('On a wide screen', () {
    testWidgets('Should move the navigation to the left, with the settings', (tester) async {
      useScreen(tester, const Size(860, 400));
      await pumpNavigation(tester, defaultHomePages);

      expect(find.byType(NavigationBar), findsNothing, reason: 'The bar at the bottom takes height a low screen lacks');
      expect(
        tester.getRect(find.byType(NavigationRail)).left,
        0,
        reason: 'The navigation should be at the left edge of the screen',
      );
      expect(find.byTooltip('Settings'), findsOneWidget, reason: 'The settings should be one tap away from any page');

      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.text(search.id), findsOneWidget, reason: 'Tapping a page of the navigation should open it');
    });

    testWidgets('Should reach every page when they do not all fit', (tester) async {
      useScreen(tester, const Size(700, 320));
      final groups = [
        for (var i = 0; i < 6; i++)
          NavigationPage('group-$i', (_) => 'A long group name $i', const Icon(Icons.group), const Icon(Icons.group)),
      ];
      await pumpNavigation(tester, [feed, ...groups]);

      await tester.ensureVisible(find.text('A long group name 5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A long group name 5'));
      await tester.pumpAndSettle();
      expect(find.text('group-5'), findsOneWidget, reason: 'The navigation should scroll to its last page');
    });

    testWidgets('Should stay on the same page when the phone is turned', (tester) async {
      useScreen(tester, const Size(400, 860));
      await pumpNavigation(tester, defaultHomePages);
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(860, 400);
      await tester.pumpAndSettle();

      expect(find.text(search.id), findsOneWidget, reason: 'Turning the phone should not leave the page');
      expect(
        tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
        2,
        reason: 'The navigation should still show which page is open',
      );
    });
  });
}

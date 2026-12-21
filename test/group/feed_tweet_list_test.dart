import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_refresh_controller.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/feed_tweet_list.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/group/unrelated_tweets_warning.dart';
import 'package:quax/release_notes/release_notes.dart';
import 'package:quax/release_notes/release_notes_card.dart';
import 'package:quax/release_notes/release_notes_model.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/ui/errors.dart';

import '../fixtures.dart';
import '../helpers/recording_feed_cache.dart';
import '../helpers/regulated_fetch.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'open_feed.dart';

final _posts = Twitter.parseSearchTimeline(
  fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true).body,
).chains;

/// A cache the test fills, that tells its writes as the background refresh would.
class _Cache extends Fake implements FeedCache {
  final told = StreamController<ChunkStored>.broadcast(sync: true);
  Map<String, List<CachedPage>> pages;
  Set<String> unrelated = {};

  _Cache(this.pages);

  @override
  Stream<ChunkStored> get stored => told.stream;

  @override
  Future<Map<String, List<CachedPage>>> cachedPagesByChunk(Iterable<String> hashes) async => pages;

  @override
  Future<Set<String>> chunksWithUnrelatedPosts(Iterable<String> hashes) async => unrelated;

  @override
  Future<CachedPage?> cachedPageAfter(String hash, String cursor) async => null;

  @override
  Future<bool> storeNextPage(String hash, String cursor, TweetStatus nextPage) async => true;
}

/// The refresh of the app, telling the screens [state].
BackgroundRefreshModel _refresh(BackgroundRefreshState state) => BackgroundRefreshModel(
  cache: RecordingFeedCache(),
  fetch: ScriptedX().fetch,
  accounts: () => const [],
  accountsChanged: const Stream.empty(),
  feeds: () async => const {},
  shownFeed: ShownFeedId(),
  tabFeeds: () => const {},
  onAuthors: (_) {},
  random: Random(1),
)..update(state);

Future<ShownFeedModel> _show(
  WidgetTester tester,
  _Cache cache, {
  List<Uri>? sent,
  int status = 200,
  Map<String, dynamic> prefs = const {},
  BackgroundRefreshState? refresh,
  ReleaseNotesModel? releaseNotes,
  FeedRefreshController? refreshButton,
  String? initialTopItem,
}) async {
  final model = ShownFeedModel(
    cache: cache,
    chunks: [flutterDevChunk],
    onAuthors: (_) {},
    send: (uri) async {
      sent?.add(uri);
      return checkStatusCode(xResponse(status));
    },
  );
  await model.open();
  await pumpInApp(
    tester,
    MultiProvider(
      providers: [
        InheritedProvider<FeedScrollController>.value(value: FeedScrollController()),
        Provider<BackgroundRefreshModel?>.value(value: refresh == null ? null : _refresh(refresh)),
        Provider<ReleaseNotesModel?>.value(value: releaseNotes),
        Provider<FeedRefreshController?>.value(value: refreshButton),
      ],
      child: withAppModels(FeedTweetList(model: model, emptyMessage: 'Nothing here', initialTopItem: initialTopItem)),
    ),
    settle: false,
    prefs: {optionMediaDisableAutoload: true, ...prefs},
  );
  await tester.pump();
  return model;
}

/// Lets the list rebuild, without waiting for the spinners and images that never settle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Map<String, List<CachedPage>> _cached(List<TweetChain> chains, {String? cursor}) => {
  flutterDevChunk.hash: [CachedPage(chains, cursor)],
};

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('F38 Should build the list again on a pull, without any request', (tester) async {
    final sent = <Uri>[];
    final cache = _Cache(_cached(_posts.skip(1).toList()));
    await _show(tester, cache, sent: sent);
    cache.pages = _cached(_posts);

    await tester.fling(find.byType(TweetConversation).first, const Offset(0, 400), 1000);
    await _settle(tester);

    expect(
      find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id),
      findsOneWidget,
      reason: 'The newest post the refresh stored shows at the top',
    );
    expect(sent, isEmpty, reason: 'A pull asks X nothing');
  });

  testWidgets('F44 Should tell the new posts in a pill, and show them when tapped', (tester) async {
    final cache = _Cache(_cached(_posts.skip(1).toList()));
    await _show(tester, cache);
    cache.pages = _cached(_posts);

    cache.told.add(ChunkStored(flutterDevChunk.hash, {_posts.first.id}, ChunkStoredKind.firstPage));
    await tester.pump();
    expect(find.text('1 new post'), findsOneWidget, reason: 'The refresh stored a post the list does not show');

    await tester.tap(find.text('1 new post'));
    await _settle(tester);

    expect(
      find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id),
      findsOneWidget,
      reason: 'The new post shows at the top',
    );
    expect(find.text('1 new post'), findsNothing, reason: 'F46: the pill goes with the rebuild');
  });

  testWidgets('F46 Should say 20+ past 20 new posts', (tester) async {
    final cache = _Cache(_cached(_posts));
    await _show(tester, cache);

    cache.told.add(
      ChunkStored(flutterDevChunk.hash, {for (var i = 0; i < 25; i++) 'new$i'}, ChunkStoredKind.firstPage),
    );
    await tester.pump();

    expect(find.text('20+ new posts'), findsOneWidget, reason: 'The pill does not count past 20');
  });

  testWidgets('F43 Should show the loading while a chunk was never loaded', (tester) async {
    await _show(tester, _Cache({}), refresh: BackgroundRefreshState(known: true, neverLoaded: {flutterDevChunk.hash}));

    expect(find.byType(CircularProgressIndicator), findsOneWidget, reason: 'The refresh will load the feed');
  });

  testWidgets('F43 Should show the message of an empty feed once X answered its chunks with no post', (tester) async {
    await _show(tester, _Cache({}), refresh: const BackgroundRefreshState(known: true));

    expect(find.text('Nothing here'), findsOneWidget, reason: 'X answered, with no post, so nothing is cached');
  });

  testWidgets('F43 Should show the error of the refresh when it can no longer load the feed', (tester) async {
    await _show(
      tester,
      _Cache({}),
      refresh: BackgroundRefreshState(
        known: true,
        neverLoaded: {flutterDevChunk.hash},
        unloadable: {flutterDevChunk.hash},
        chunkErrors: {
          flutterDevChunk.hash: (
            error: NotFoundException(),
            hash: flutterDevChunk.hash,
            account: 'alice',
            endpoint: searchTimelinePath,
            sent: 1,
          ),
        },
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'Nothing will load the feed anymore');
    expect(find.byType(ErrorCard), findsOneWidget, reason: 'The user learns why the feed stays empty');
  });

  testWidgets('F67 Should hide the release notes once the list is built again', (tester) async {
    final notes = ReleaseNotesModel('4.20.1')
      ..update(const [
        ReleaseNote(version: '4.20.1', notes: ['Latest']),
      ]);
    await _show(tester, _Cache(_cached(_posts)), releaseNotes: notes);
    expect(find.byType(ReleaseNotesCard), findsOneWidget, reason: 'The notes of the new version show above the feed');

    await tester.fling(find.byType(TweetConversation).first, const Offset(0, 400), 1000);
    await _settle(tester);

    expect(find.byType(ReleaseNotesCard), findsNothing, reason: 'A pull hides them, as no request can fail');
  });

  testWidgets('F39 Should build the list again from the refresh button of the bar, without any request', (
    tester,
  ) async {
    final sent = <Uri>[];
    final button = FeedRefreshController();
    final cache = _Cache(_cached(_posts.skip(1).toList()));
    await _show(tester, cache, sent: sent, refreshButton: button);
    cache.pages = _cached(_posts);

    unawaited(button.refresh());
    await _settle(tester);

    expect(
      find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id),
      findsOneWidget,
      reason: 'The button does what a pull does',
    );
    expect(sent, isEmpty, reason: 'It asks X nothing');
  });

  testWidgets('F54 Should show the error of a next page at the bottom, with Retry', (tester) async {
    final model = await _show(tester, _Cache(_cached(_posts, cursor: 'next')), status: 503);

    await model.loadMore();
    await tester.pump();
    await tester.dragUntilVisible(find.text('Retry'), find.byType(CustomScrollView), const Offset(0, -500));

    expect(find.text('Retry'), findsOneWidget, reason: 'The error card at the bottom stays, with its action');
  });

  testWidgets('F68 Should warn about posts of accounts the feed does not follow', (tester) async {
    await _show(tester, _Cache(_cached(_posts))..unrelated = {flutterDevChunk.hash});

    expect(find.byType(UnrelatedTweetsWarning), findsOneWidget, reason: 'The chunk got posts of other accounts');
  });

  testWidgets('F68 Should not warn about them when the user turned the warning off', (tester) async {
    await _show(
      tester,
      _Cache(_cached(_posts))..unrelated = {flutterDevChunk.hash},
      prefs: {optionDisableWarningsForUnrelatedPostsInFeed: true},
    );

    expect(find.byType(UnrelatedTweetsWarning), findsNothing, reason: 'The user turned the warning off');
  });

  testWidgets('F38 Should end on the newest post at the top, when the list opened lower', (tester) async {
    final button = FeedRefreshController();
    await _show(tester, _Cache(_cached(_posts)), refreshButton: button, initialTopItem: _posts[5].id);
    final newest = find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id);
    expect(
      tester.getTopLeft(find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts[5].id)).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy + 4,
      reason: 'The list opened on the post kept',
    );

    unawaited(button.refresh());
    await _settle(tester);

    expect(
      tester.getTopLeft(newest).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy + 4,
      reason: 'The rebuilt list shows its newest post at the top',
    );
  });

  testWidgets('F37 Should open at the top when the post kept is no longer listed', (tester) async {
    await _show(tester, _Cache(_cached(_posts)), initialTopItem: 'gone');

    expect(
      tester.getTopLeft(find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id)).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy + 4,
      reason: 'The post kept left the cache, so the list opens on its newest post',
    );
  });

  testWidgets('F55 Should keep the cards of the refresh above the posts, without moving them', (tester) async {
    await _show(
      tester,
      _Cache(_cached(_posts)),
      refresh: BackgroundRefreshState(
        known: true,
        accountErrors: {
          'alice': (
            error: NotFoundException(),
            hash: flutterDevChunk.hash,
            account: 'alice',
            endpoint: searchTimelinePath,
            sent: 1,
          ),
        },
      ),
    );

    expect(
      tester.getTopLeft(find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id)).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy + 4,
      reason: 'The newest post stays at the top of the screen',
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await tester.pump();
    expect(find.byType(ErrorCard), findsOneWidget, reason: 'The card shows when the user scrolls up');
  });

  testWidgets('F43 Should show the card of an account in place of an empty list', (tester) async {
    await _show(
      tester,
      _Cache({}),
      refresh: BackgroundRefreshState(
        known: true,
        neverLoaded: {flutterDevChunk.hash},
        unloadable: {flutterDevChunk.hash},
        accountErrors: {
          'alice': (
            error: NotFoundException(),
            hash: flutterDevChunk.hash,
            account: 'alice',
            endpoint: searchTimelinePath,
            sent: 1,
          ),
        },
      ),
    );

    expect(find.byType(ErrorCard), findsOneWidget, reason: 'X refused alice, the only account');
    expect(find.textContaining('@alice'), findsOneWidget,
        reason: 'The cards of the refresh name the account, in place of the empty list');
    expect(find.text('Nothing here'), findsNothing, reason: 'The feed is not empty, it could not load');
  });
}

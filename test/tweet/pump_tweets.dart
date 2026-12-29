import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/post/shown_text.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:quax/tweet/_expandable_tweet_text.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/tweet/video_controller_pool.dart';

import '../fixture_client.dart';
import '../fixtures.dart';
import '../ui/pump_app.dart';

/// Wraps [child] with the models tweet tiles and profiles read, as the app does.
Widget withAppModels(Widget child, {List<Subscription> followed = const []}) => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ImportDataModel()),
        Provider(create: (_) => LikedTweetModel()),
        Provider(create: (_) => SavedTweetModel()),
        Provider(create: (_) => VideoControllerPool(maxSize: 2)),
        Provider(create: (context) => GroupsModel()),
        Provider(create: (_) => FeedCache(Repository.writable)),
        Provider(create: (_) => ShownFeedHolder()),
        Provider(
            create: (context) =>
                SubscriptionsModel(PrefService.of(context, listen: false), context.read<GroupsModel>())
                  ..update(followed)),
      ],
      child: TweetContextScope(child: child),
    );

/// Renders every conversation the way a timeline does, all built at once so that
/// tweets far down the list can be inspected too.
Future<void> pumpChains(WidgetTester tester, List<Conversation> conversations,
        {Locale? locale, Widget Function(Widget app)? aboveApp}) =>
    pumpInApp(
      tester,
      withAppModels(SingleChildScrollView(
        child: Column(
          children: conversations.map(TweetConversation.new).toList(),
        ),
      )),
      settle: false,
      locale: locale,
      aboveApp: aboveApp,
    );

/// The tile of the tweet [id]. A tweet both shown and quoted has two tiles, the
/// first one being the tweet itself.
Finder tweetTile(String id) => find.byWidgetPredicate((w) => w is TweetTile && w.tweet.id == id).first;

/// Elements of type [T] drawn by the tile of [id] itself, not by a tweet it quotes.
Iterable<Element> _ownElements<T extends Widget>(String id) =>
    find.descendant(of: tweetTile(id), matching: find.byType(T)).evaluate().where((element) {
      final tile = element.findAncestorWidgetOfExactType<TweetTile>();
      return tile?.tweet.id == id;
    });

List<InlineSpan> _textSpans(String id) {
  final texts = _ownElements<ExpandableTweetText>(id);
  return texts.isEmpty ? const [] : (texts.first.widget as ExpandableTweetText).textSpans;
}

/// The text of the tweet [id] as it reads on screen, without the blank that a
/// trailing media link leaves once removed.
String visibleText(String id) => TextSpan(children: _textSpans(id)).toPlainText().trimRight();

/// The parts of the tweet [id] that react to a tap: hashtags, mentions and links.
List<String> links(String id) => _tappable(_textSpans(id));

List<String> _tappable(List<InlineSpan> spans) {
  final tappable = <String>[];
  for (final span in spans) {
    span.visitChildren((child) {
      if (child is TextSpan && child.recognizer is TapGestureRecognizer) {
        tappable.add(child.text ?? '');
      }
      return true;
    });
  }
  return tappable;
}

/// The media attached to the tweet [id], in the order they are shown.
List<Media> mediaOf(String id) {
  final media = _ownElements<TweetMedia>(id);
  return media.isEmpty ? const [] : (media.first.widget as TweetMedia).media;
}

/// The aspect ratio the media box of the tweet [id] reserves.
double mediaAspectRatio(WidgetTester tester, String id) => tester
    .widget<AspectRatio>(find
        .descendant(of: find.descendant(of: tweetTile(id), matching: find.byType(TweetMedia)), matching: find.byType(AspectRatio))
        .first)
    .aspectRatio;

/// Every post, threads flattened.
List<Post> postsOf(List<Conversation> conversations) => conversations.expand((one) => one.posts).toList();

/// Opens [screen] as a route carrying [arguments], answering its requests with
/// [fixtures] keyed by GraphQL operation, then lets the pages load.
Future<void> pumpScreen(WidgetTester tester, Widget screen,
    {required Object arguments,
    required Map<String, Fixture> fixtures,
    List<String>? requested,
    List<Uri>? requestedUris}) async {
  Twitter.client = FixtureTwitterClient(fixtures, requested: requested, requestedUris: requestedUris);
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await pumpInApp(
      tester,
      withAppModels(Navigator(
        onGenerateRoute: (_) =>
            MaterialPageRoute(builder: (_) => screen, settings: RouteSettings(arguments: arguments)),
      )),
      settle: false);
  await pumpUntilLoaded(tester);
}

/// Runs [draw] without the reports of overflow: the test font is wider than the real one.
Future<void> ignoringOverflow(Future<void> Function() draw) async {
  final onError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (!details.exceptionAsString().contains('overflowed')) onError?.call(details);
  };
  try {
    await draw();
  } finally {
    FlutterError.onError = onError;
  }
}

/// Taps the tab [label], brought on the screen first as the tabs may scroll.
Future<void> tapTab(WidgetTester tester, String label) async {
  final tab = find.descendant(of: find.byType(TabBar), matching: find.text(label));
  await tester.ensureVisible(tab);
  await tester.pump();
  await tester.tap(tab);
}

/// Draws enough frames for the requests a screen chains to complete.
Future<void> pumpUntilLoaded(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The texts a tweet should make tappable. A card shows the link to what it embeds itself.
Iterable<String> _tappableTexts(Post post) =>
    shownTextOf(post).parts.where((part) => part is! PlainPart).map((part) => part.text);

/// What every tweet of a timeline should get right, whatever its content. The cards of the tweets [withMediaCard] show
/// media of their own.
void expectEveryTweetRendered(List<Conversation> conversations, {Set<String> withMediaCard = const {}}) {
  for (final post in postsOf(conversations).where((post) => !post.isUnavailable)) {
    final id = post.id;
    final shown = post.shown;
    expect(find.descendant(of: tweetTile(id), matching: find.textContaining('@${shown.author.handle}')), findsWidgets,
        reason: 'Tweet $id should show the handle of its author');
    expect(visibleText(id), isNot(matches(RegExp('&(amp|lt|gt);'))),
        reason: 'Tweet $id should read with its HTML entities unescaped');
    expect(visibleText(id), isNot(contains('https://t.co/')),
        reason: 'Tweet $id should show links by their display URL, and drop the media link');
    expect(links(id), containsAll(_tappableTexts(shown)),
        reason: 'Every hashtag, mention and link of tweet $id should be tappable');
    if (!withMediaCard.contains(id)) {
      expect(mediaOf(id).length, shown.media.length, reason: 'Tweet $id should show all its media');
    }
    if (post.repostOf != null) {
      expect(find.descendant(of: tweetTile(id), matching: find.textContaining('reposted', findRichText: true)),
          findsOneWidget,
          reason: 'Repost $id should say who reposted it');
    }
  }
}

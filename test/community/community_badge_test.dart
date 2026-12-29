import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/community/community_screen.dart';
import 'package:quax/constants.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/saved/stored_post.dart';
import 'package:quax/tweet/conversation.dart';

import '../fixtures.dart';
import '../ui/fake_images.dart';
import '../pump_route.dart';
import '../tweet/card_fixtures.dart';
import 'pump_community.dart';

const _communityPostId = '2104529540248981980';

/// The thread of a post of the Flutter community, as its page shows it outside the community.
Conversation _communityPostConversation() =>
    parsePostDetail(fixture('TweetDetail', _communityPostId, unstable: true).body)
        .conversations
        .firstWhere((conversation) => conversation.posts.any((post) => post.id == _communityPostId));

Post _communityPost() => detailTweet(_communityPostId, unstable: true);

/// Every recorded page of a search of @FlutterDev and @dart_lang
List<Conversation> _searchOfFlutterDev() {
  final search = fixture('SearchTimeline', 'from-flutterdev-or-from-dart-lang-include-nativeretweets', unstable: true);
  return fixturesOf('SearchTimeline')
      .where((page) => page.sourceUrl == search.sourceUrl)
      .expand((page) => parsePostSearch(page.body).conversations)
      .toList();
}

/// The community the post shown was posted in.
String? _communityOf(Post post) => post.shown.communityId;

/// Renders [conversations] the way a timeline does, keeping the screens pushed on top of them.
Future<List<Route<dynamic>>> _pumpPosts(WidgetTester tester, List<Conversation> conversations) => pumpRoute(
      tester,
      ListView(
          children: conversations.map(TweetConversation.new).toList()),
      const RouteSettings(name: Navigator.defaultRouteName),
    );

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  group('Post.postedIn', () {
    test('Should be the community of every post of a community timeline', () {
      final posts = parseCommunityPosts(recordedPosts().body).conversations.expand((conversation) => conversation.posts);

      expect(posts.map(_communityOf), everyElement(community.id),
          reason: 'The badge of a post opens the community it was posted in');
    });

    test('Should be null for a post posted outside any community', () {
      final posts = _searchOfFlutterDev().expand((conversation) => conversation.posts);

      expect(posts.where((post) => _communityOf(post) == null), isNotEmpty,
          reason: 'Most posts of @FlutterDev are not in a community and should show no badge');
    });

    test('Should be kept when a post is saved', () {
      final post = _communityPost();

      expect(post.communityId, isNotNull, reason: 'The recorded post is in a community, or this test proves nothing');
      expect(readStoredPost(storedPost(post)).communityId, post.communityId,
          reason: 'A saved post is read back from its JSON and should still open its community');
    });
  });

  group('Community badge', () {
    testWidgets('Should open the community of a post when its badge is tapped', (tester) async {
      final communityId = _communityPost().communityId;
      final pushed = await _pumpPosts(tester, [_communityPostConversation()]);

      expect(find.textContaining('Community', findRichText: true), findsOneWidget, reason: 'A post posted in a community should say so');

      await tester.tap(find.textContaining('Community', findRichText: true));
      await pumpTransition(tester);

      expect(pushed.single.settings.name, routeCommunity, reason: 'The badge opens the community screen');
      expect((pushed.single.settings.arguments as CommunityScreenArguments).id, communityId,
          reason: 'The badge should open the community the post was posted in');
    });

    testWidgets('Should not show on posts posted outside any community', (tester) async {
      final outside = _searchOfFlutterDev()
          .where((conversation) => conversation.posts.every((post) => _communityOf(post) == null))
          .take(3)
          .toList();
      await _pumpPosts(tester, outside);

      expect(find.textContaining('Community', findRichText: true), findsNothing, reason: 'Only posts of a community carry the badge');
    });
  });
}

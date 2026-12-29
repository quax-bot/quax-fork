import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/tweet/_like_button.dart';
import 'package:quax/tweet/conversation.dart';

import '../ui/pump_app.dart';
import 'pump_tweets.dart';

Post _post(String id) => Post(
  id: id,
  author: const Author(id: '1', name: 'QuaX', handle: 'quax'),
  text: PostText.plain('Post $id'),
  counts: PostCounts(replies: 0, reposts: 0, quotes: 0, likes: int.parse(id)),
);

class _RecordedLikes extends LikedTweetModel {
  final liked = <String>[];

  @override
  Future<void> likeTweet(Post post) async => liked.add(post.id);
}

class _RecordedSaves extends SavedTweetModel {
  final saved = <String>[];

  @override
  Future<void> saveTweet(Post post, {String? folderId}) async => saved.add(post.id);
}

void main() {
  late _RecordedLikes likes;
  late _RecordedSaves saves;

  /// Shows the post 42, then the post 99 above it, in the tile that showed 42.
  Future<void> pumpNewPostAbove(WidgetTester tester) async {
    likes = _RecordedLikes();
    saves = _RecordedSaves();
    final ids = ValueNotifier(['42']);
    addTearDown(ids.dispose);
    await pumpInApp(
      tester,
      withAppModels(
        MultiProvider(
          providers: [
            Provider<LikedTweetModel>.value(value: likes),
            Provider<SavedTweetModel>.value(value: saves),
          ],
          child: ValueListenableBuilder(
            valueListenable: ids,
            builder: (_, ids, _) => ListView.builder(
              itemCount: ids.length,
              itemBuilder: (_, index) => TweetConversation(Conversation.of(_post(ids[index]))),
            ),
          ),
        ),
      ),
      settle: false,
    );
    ids.value = ['99', '42'];
    await tester.pump();
  }

  testWidgets('Should like the post shown when a new one takes its tile', (tester) async {
    await pumpNewPostAbove(tester);

    expect(
      find.descendant(of: tweetTile('99'), matching: find.text('99')),
      findsOneWidget,
      reason: 'The count of likes should be the one of the new post',
    );
    await tester.tap(find.byType(LikeButton).first);
    await tester.pump();

    expect(likes.liked, ['99'], reason: 'The heart of a post should never like another one');
  });

  testWidgets('Should save the post shown when a new one takes its tile', (tester) async {
    await pumpNewPostAbove(tester);

    await tester.tap(find.byIcon(Icons.bookmark_border).first);
    await tester.pump();

    expect(saves.saved, ['99'], reason: 'The bookmark of a post should never save another one');
  });
}

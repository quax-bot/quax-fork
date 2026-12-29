import 'package:quax/network/post_loader.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';

/// The posts of a timeline, such as the one of a community or a list, loaded page by page.
class TimelinePagination {
  final TweetFeedController feed = TweetFeedController();
  final PostLoader _load;

  TimelinePagination(this._load);

  Future<PostPage> loadPage(String? cursor) async {
    final page = await _load(cursor);
    // A network can send a post again on a later page, alone or inside a thread
    final shown = cursor == null
        ? const <String>{}
        : feed.items.expand((conversation) => conversation.posts).map((post) => post.id).toSet();
    final unseen = page.conversations.where(
      (conversation) => !conversation.posts.every((post) => shown.contains(post.id)),
    );
    return PostPage(unseen.toList(), nextCursor: page.nextCursor, error: page.error);
  }

  void dispose() => feed.dispose();
}

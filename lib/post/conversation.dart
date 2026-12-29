import 'package:quax/post/post.dart';

/// Posts shown together, each one answering the one above it.
class Conversation {
  final String id;
  final List<Post> posts;
  final bool isPinned;

  const Conversation({required this.id, required this.posts, this.isPinned = false});

  Conversation.of(Post post, {bool isPinned = false}) : this(id: post.id, posts: [post], isPinned: isPinned);
}

/// A page of posts, with the cursor of the next one if there is one.
class PostPage {
  final List<Conversation> conversations;
  final String? nextCursor;

  /// What the network reported wrong along with the posts it still sent.
  final Object? error;

  const PostPage(this.conversations, {this.nextCursor, this.error});

  static const empty = PostPage([]);

  /// This page, unless the network only sent an error.
  PostPage orThrow() => conversations.isEmpty && error != null ? throw error! : this;

  /// This page, got at [cursor], without the next one when it leads nowhere: when this one is empty, or when the cursor
  /// does not move.
  PostPage withoutDeadEnd(String? cursor) =>
      conversations.isEmpty || nextCursor == '' || nextCursor == cursor ? PostPage(conversations, error: error) : this;
}

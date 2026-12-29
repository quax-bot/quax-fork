import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/iterables.dart';

/// The page of [opened]: the posts it answers above it, and its replies below, from the [answers] at any depth. What its
/// author went on to say comes first, then the most liked replies.
PostPage threadOf(Post? opened, {required Iterable<Post> ancestors, required Iterable<Post> answers}) {
  final byParent = answers.groupBy((answer) => answer.replyTo?.postId);
  final replies = (byParent[opened?.id] ?? const <Post>[]).sorted(
    (a, b) => (b.counts.likes ?? 0).compareTo(a.counts.likes ?? 0),
  );
  bool isByAuthor(Post reply) => reply.author.id == opened?.author.id;
  return PostPage([
    ...ancestors.followedBy([?opened]).map(Conversation.of),
    for (final reply in [...replies.where(isByAuthor), ...replies.where((reply) => !isByAuthor(reply))])
      Conversation(id: reply.id, posts: _followAuthor(reply, byParent).toList()),
  ]);
}

/// [reply], followed by what its author went on to answer to it.
Iterable<Post> _followAuthor(Post reply, Map<String?, List<Post>> byParent) sync* {
  yield reply;
  final next = byParent[reply.id]?.where((answer) => answer.author.id == reply.author.id).firstOrNull;
  if (next != null) yield* _followAuthor(next, byParent);
}

import 'package:quax/network/post_loader.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';

/// A page of the posts of an account, newest first, with the posts known [above] each reply, by the id of the reply:
/// the start of its thread first.
typedef PostsInContext = ({PostPage page, Map<String, List<Post>> above});

/// The posts [load] gives, each reply below the posts it answers. A thread takes the place of its latest post.
PostLoader profileThreads(Future<PostsInContext> Function(String? cursor) load) {
  var shown = const <String>{};
  Future<PostPage> loadThreads(String? cursor) async {
    final posts = await load(cursor);
    final page = linkThreads(posts, shown: cursor == null ? const {} : shown);
    shown = {if (cursor != null) ...shown, ..._inThreads(page.conversations)};
    final next = page.nextCursor;
    // An empty page would end the list
    final isAllShown = page.conversations.isEmpty && posts.page.conversations.isNotEmpty;
    return isAllShown && next != null && next != cursor ? loadThreads(next) : page;
  }

  return loadThreads;
}

Iterable<String> _inThreads(Iterable<Conversation> conversations) => conversations
    .where((conversation) => !conversation.isPinned)
    .expand((conversation) => conversation.posts.map((post) => post.id));

/// Puts the replies of a page below the posts they answer. The posts [shown] in the threads of the pages before are
/// left out.
PostPage linkThreads(PostsInContext posts, {Set<String> shown = const {}}) {
  final (:page, :above) = posts;
  final known = {
    for (final post in above.values.expand((posts) => posts)) post.id: post,
    for (final conversation in page.conversations)
      for (final post in conversation.posts) post.id: post,
  };
  final seen = {...shown};
  return PostPage(
    [
      for (final conversation in page.conversations)
        if (conversation.isPinned || conversation.posts.single.repostOf != null)
          conversation
        // The newest post of a thread comes first, so the others already show with it
        else if (!seen.contains(conversation.id))
          _withAncestors(conversation.posts.single, known, above[conversation.id]?.firstOrNull, seen),
    ],
    nextCursor: page.nextCursor,
    error: page.error,
  );
}

/// [post] below the [known] posts it answers, and below the [start] of the thread when some in between are missing.
Conversation _withAncestors(Post post, Map<String, Post> known, Post? start, Set<String> seen) {
  final thread = [post];
  bool isIn(Post other) => thread.any((post) => post.id == other.id);
  for (var above = known[post.replyTo?.postId]; above != null && !isIn(above); above = known[above.replyTo?.postId]) {
    thread.insert(0, above);
  }
  if (start != null && !isIn(start)) thread.insert(0, start);
  seen.addAll(thread.map((post) => post.id));
  return Conversation(id: thread.first.id, posts: thread);
}

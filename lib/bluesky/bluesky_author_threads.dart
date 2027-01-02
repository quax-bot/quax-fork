import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/json.dart';

/// The posts of [actor], each thread they wrote in one piece, at the place of its latest post.
PostLoader blueskyAuthorThreads(String actor) {
  var shown = const <String>{};
  return (cursor) async {
    final feed = await Bluesky.getPostsAndThreads(actor, cursor: cursor);
    final page = groupBlueskyThreads(feed, shown: cursor == null ? const {} : shown);
    shown = {if (cursor != null) ...shown, ..._inThreads(page.conversations)};
    return page;
  };
}

Iterable<String> _inThreads(Iterable<Conversation> conversations) => conversations
    .where((conversation) => !conversation.isPinned)
    .expand((conversation) => conversation.posts.map((post) => post.id));

/// Reads a page of the posts of an account, and puts its answers to itself below the posts they answer. The posts
/// [shown] in the threads of the pages before are left out.
PostPage groupBlueskyThreads(Json feed, {Set<String> shown = const {}}) {
  final page = parseBlueskyFeed(feed);
  final replies = jsonObjects(feed['feed']).where((item) => item['post'] is Json && item['reply'] is Json);
  final roots = {
    for (final item in replies) item['post']['uri'] as String?: item['reply']['root']?['uri'] as String?,
  };
  final posts = {
    for (final item in replies)
      for (final view in [item['reply']['root'], item['reply']['parent']])
        // A deleted post has no record
        if (view is Json && view['record'] is Json) view['uri'] as String?: parseBlueskyReply(view),
    for (final conversation in page.conversations)
      for (final post in conversation.posts)
        if (post.repostOf == null) post.id: post,
  };
  return PostPage(
    _grouped(page.conversations, (post) => _threadOf(post, posts, posts[roots[post.id]]), shown).toList(),
    nextCursor: page.nextCursor,
  );
}

/// The newest post of a thread comes first, so the others are already [shown] with it.
Iterable<Conversation> _grouped(
  Iterable<Conversation> conversations,
  List<Post> Function(Post post) threadOf,
  Set<String> shown,
) sync* {
  final seen = {...shown};
  for (final conversation in conversations) {
    final post = conversation.posts.single;
    if (conversation.isPinned || post.repostOf != null) {
      yield conversation;
    } else if (!seen.contains(post.id)) {
      final thread = threadOf(post);
      seen.addAll(thread.map((post) => post.id));
      yield Conversation(id: thread.first.id, posts: thread);
    }
  }
}

/// [post] below those of its author it answers, among [posts], and below [root], the start of the thread, when some in
/// between are missing.
List<Post> _threadOf(Post post, Map<String?, Post> posts, Post? root) {
  final thread = [post];
  for (
    var above = posts[post.replyTo?.postId];
    above != null && above.author.id == post.author.id && !thread.any((known) => known.id == above!.id);
    above = posts[above.replyTo?.postId]
  ) {
    thread.insert(0, above);
  }
  final isWhole = root == null || root.author.id != post.author.id || thread.any((known) => known.id == root.id);
  return isWhole ? thread : [root, ...thread];
}

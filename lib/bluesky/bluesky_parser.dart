import 'package:quax/bluesky/bluesky_embed.dart';
import 'package:quax/bluesky/bluesky_ids.dart';
import 'package:quax/bluesky/bluesky_text.dart';
import 'package:quax/network/thread.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/json.dart';

List<Author> parseBlueskyAuthors(dynamic users) => jsonObjects(users).map(parseBlueskyAuthor).toList();

Author parseBlueskyAuthor(Json user) {
  final handle = user['handle'] as String? ?? '';
  final name = user['displayName'] as String? ?? '';
  final verification = user['verification'];
  return Author(
    id: user['did'] as String? ?? '',
    handle: handle,
    name: name.isEmpty ? handle : name,
    avatarUrl: user['avatar'] as String?,
    verified: verification?['verifiedStatus'] == 'valid' || verification?['trustedVerifierStatus'] == 'valid',
    joinedAt: DateTime.tryParse(user['createdAt'] as String? ?? ''),
  );
}

Profile parseBlueskyProfile(Json user) => Profile(
  author: parseBlueskyAuthor(user),
  bio: blueskyBio(user['description'] as String? ?? ''),
  website: blueskyProfileLink(user),
  bannerUrl: user['banner'] as String?,
  following: user['followsCount'] as int?,
  followers: user['followersCount'] as int?,
  sensitive: hasSensitiveLabel(user['labels']),
);

bool hasSensitiveLabel(dynamic labels) => jsonObjects(
  labels,
).any((label) => const {'porn', 'sexual', 'sexual-figurative', 'nudity', 'graphic-media'}.contains(label['val']));

/// Reads a post as the API shows it, a `postView`, or as another one quotes it, a `viewRecord`.
Post parseBlueskyPost(Json post, {ReplyTo? replyTo}) {
  final record = (post['record'] ?? post['value']) as Json? ?? const {};
  final embed = readBlueskyEmbed(post['embed'] ?? jsonObjects(post['embeds']).firstOrNull);
  return Post(
    id: post['uri'] as String? ?? '',
    author: parseBlueskyAuthor(post['author'] as Json? ?? const {}),
    createdAt: _postedAt(post, record),
    text: blueskyText(record['text'] as String? ?? '', record['facets']),
    media: embed.media,
    attachments: embed.attachments,
    replyTo: replyTo,
    counts: PostCounts(
      replies: post['replyCount'] as int?,
      reposts: post['repostCount'] as int?,
      quotes: post['quoteCount'] as int?,
      likes: post['likeCount'] as int?,
    ),
    language: (record['langs'] as List<dynamic>?)?.firstOrNull as String?,
    sensitive: hasSensitiveLabel(post['labels']),
  );
}

/// The author dates the post, so a date in the future is not trusted.
DateTime? _postedAt(Json post, Json record) {
  final created = DateTime.tryParse(record['createdAt'] as String? ?? '');
  final indexed = _indexedAt(post);
  if (created == null || indexed == null) return created ?? indexed;
  return created.isBefore(indexed) ? created : indexed;
}

/// The post [parent], that another one answers. A deleted one still has its uri.
ReplyTo? _replyTo(dynamic parent) => parent is Json && parent['uri'] is String
    ? ReplyTo(
        postId: parent['uri'] as String,
        handle: parent['author']?['handle'] as String?,
      )
    : null;

/// Reads the posts a feed sends with each reply, by the id of the reply: the start of its thread, and the one it answers.
Map<String, List<Post>> parseBlueskyContext(Json body) => {
  for (final item in jsonObjects(body['feed']))
    if (item['reply'] case {'root': final root, 'parent': final parent})
      if (item['post']?['uri'] case final String id)
        id: [
          for (final post in [root, parent])
            // A deleted post has no record
            if (post is Json && post['record'] is Json) _parsePostAbove(post),
        ],
};

/// Such a post only tells the id of the one it answers itself.
Post _parsePostAbove(Json post) => parseBlueskyPost(post, replyTo: _replyTo(post['record']['reply']?['parent']));

/// Reads a page of a feed, whose items are posts and reposts.
PostPage parseBlueskyFeed(Json body) => PostPage(
  jsonObjects(body['feed']).map(_parseFeedItem).nonNulls.toList(),
  nextCursor: body['cursor'] as String?,
);

Conversation? _parseFeedItem(Json item) {
  if (item['post'] is! Json) return null;
  final post = parseBlueskyPost(item['post'] as Json, replyTo: _replyTo(item['reply']?['parent']));
  final reason = item['reason'] is Json ? item['reason'] as Json : const <String, dynamic>{};
  if (reason[r'$type'] != 'app.bsky.feed.defs#reasonRepost') {
    return Conversation.of(post, isPinned: reason[r'$type'] == 'app.bsky.feed.defs#reasonPin');
  }
  final reposter = parseBlueskyAuthor(reason['by'] as Json? ?? const {});
  return Conversation.of(
    Post(
      id: reason['uri'] as String? ?? '${post.id}#${reposter.id}',
      author: reposter,
      createdAt: _indexedAt(reason) ?? post.createdAt,
      repostOf: post,
    ),
  );
}

/// Reads what a search found. A search only tells the id of the account each reply answers: [handles] has their handles.
PostPage parseBlueskySearch(Json body, {required bool hasNextPage, Handles handles = const {}}) => PostPage(
  jsonObjects(body['posts']).map((post) => _parseFoundPost(post, handles)).toList(),
  nextCursor: hasNextPage ? body['cursor'] as String? : null,
);

/// The handles of accounts, by id.
typedef Handles = Map<String, String>;

/// The accounts that the replies found by a search answer.
Set<String> repliedAccountsOf(Json search) =>
    jsonObjects(search['posts']).map(_repliedPostOf).nonNulls.map(blueskyAuthorOf).nonNulls.toSet();

String? _repliedPostOf(Json post) => post['record']?['reply']?['parent']?['uri'] as String?;

Conversation _parseFoundPost(Json post, Handles handles) {
  final repliedId = _repliedPostOf(post);
  final accountId = repliedId == null ? null : blueskyAuthorOf(repliedId);
  return Conversation.of(
    parseBlueskyPost(
      post,
      replyTo: repliedId == null
          ? null
          : ReplyTo(postId: repliedId, handle: handles[accountId]),
    ),
  );
}

/// Merges the latest posts found by several searches into one page, from the newest post to the oldest.
///
/// Some searches do not go back as far as the others: the page stops where the shortest one does, so that no post is
/// missing from it.
PostPage mergeBlueskySearches(List<Json> searches, {Handles handles = const {}}) {
  final end = searches.map(_endOf).nonNulls.fold<DateTime?>(null, (latest, end) {
    return latest == null || end.isAfter(latest) ? end : latest;
  });
  final posts = searches
      .expand((search) => jsonObjects(search['posts']))
      .where((post) => end == null || !(_indexedAt(post)?.isBefore(end) ?? true))
      .map((post) => _parseFoundPost(post, handles))
      .sorted((a, b) => _dateOf(b).compareTo(_dateOf(a)));
  return PostPage(posts.toList());
}

/// The date a search goes back to. Null when it found everything.
DateTime? _endOf(Json search) => search['cursor'] == null
    ? null
    : jsonObjects(search['posts']).map(_indexedAt).nonNulls.lastOrNull;

DateTime? _indexedAt(Json post) => DateTime.tryParse(post['indexedAt'] as String? ?? '');

DateTime _dateOf(Conversation conversation) => conversation.posts.first.createdAt ?? DateTime(0);

/// Reads a post with the ones it answers above it, and its replies below.
PostPage parseBlueskyThread(Json body) {
  final thread = body['thread'] as Json? ?? const {};
  return threadOf(
    thread['post'] is Json ? _threadPost(thread, thread['parent']) : null,
    ancestors: _ancestorsOf(thread),
    answers: _answersTo(thread),
  );
}

/// The posts above [node], from the first one. One that was deleted, or whose author blocked the one who answers, is a
/// notice.
Iterable<Post> _ancestorsOf(Json node) sync* {
  final parent = node['parent'];
  if (parent is! Json) return;
  yield* _ancestorsOf(parent);
  yield parent['post'] is Json
      ? _threadPost(parent, parent['parent'])
      : Post.unavailable(parent['uri'] as String? ?? '');
}

Iterable<Post> _answersTo(Json node) => jsonObjects(node['replies'])
    .where((reply) => reply['post'] is Json)
    .expand((reply) => [_threadPost(reply, node), ..._answersTo(reply)]);

Post _threadPost(Json node, dynamic parent) =>
    parseBlueskyPost(node['post'] as Json, replyTo: _replyTo(parent?['post'] ?? parent));

import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/bluesky/bluesky_embed.dart';
import 'package:quax/bluesky/bluesky_text.dart';
import 'package:quax/client/client.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

typedef Json = Map<String, dynamic>;

Iterable<Json> jsonObjects(dynamic list) => (list as List<dynamic>? ?? const []).whereType<Json>();

List<UserWithExtra> parseBlueskyUsers(dynamic users) => jsonObjects(users).map(parseBlueskyUser).toList();

UserWithExtra parseBlueskyUser(Json user) {
  final handle = user['handle'] as String?;
  final name = user['displayName'] as String?;
  final verification = user['verification'];
  final description = user['description'] as String?;
  final link = blueskyProfileLink(user);
  return UserWithExtra.fromArguments(
    idStr: user['did'] as String?,
    screenName: handle,
    name: name == null || name.isEmpty ? handle : name,
    description: description,
    url: link?.url,
    entities: blueskyDescriptionEntities(description ?? '')..url = (UserEntityUrl()..urls = [?link]),
    verified: verification?['verifiedStatus'] == 'valid' || verification?['trustedVerifierStatus'] == 'valid',
    followersCount: user['followersCount'] as int?,
    friendsCount: user['followsCount'] as int?,
    statusesCount: user['postsCount'] as int?,
    createdAt: DateTime.tryParse(user['createdAt'] as String? ?? ''),
    profileImageUrlHttps: user['avatar'] as String?,
    profileBannerUrl: user['banner'] as String?,
    possiblySensitive: hasSensitiveLabel(user['labels']),
  );
}

bool hasSensitiveLabel(dynamic labels) => jsonObjects(
  labels,
).any((label) => const {'porn', 'sexual', 'sexual-figurative', 'nudity', 'graphic-media'}.contains(label['val']));

/// Reads a post as the API shows it, a `postView`, or as another one quotes it, a `viewRecord`.
TweetWithCard parseBlueskyPost(Json post) {
  final record = (post['record'] ?? post['value']) as Json? ?? const {};
  final text = record['text'] as String? ?? '';
  final tweet = TweetWithCard()
    ..idStr = post['uri'] as String?
    ..user = parseBlueskyUser(post['author'] as Json? ?? const {})
    ..createdAt = _postedAt(post, record)
    ..fullText = text
    ..text = text
    ..displayTextRange = [0, text.runes.length]
    ..entities = blueskyEntities(text, record['facets'])
    ..lang = (record['langs'] as List<dynamic>?)?.firstOrNull as String?
    ..replyCount = post['replyCount'] as int?
    ..retweetCount = post['repostCount'] as int?
    ..quoteCount = post['quoteCount'] as int?
    ..favoriteCount = post['likeCount'] as int?
    ..isQuoteStatus = false
    ..possiblySensitive = hasSensitiveLabel(post['labels']);

  final embed = post['embed'] ?? jsonObjects(post['embeds']).firstOrNull;
  if (embed is Json) addBlueskyEmbed(tweet, embed);
  return tweet;
}

/// The author dates the post, so a date in the future is not trusted.
DateTime? _postedAt(Json post, Json record) {
  final created = DateTime.tryParse(record['createdAt'] as String? ?? '');
  final indexed = DateTime.tryParse(post['indexedAt'] as String? ?? '');
  if (created == null || indexed == null) return created ?? indexed;
  return created.isBefore(indexed) ? created : indexed;
}

void _setRepliedPost(TweetWithCard tweet, Json? parent) {
  tweet
    ..inReplyToStatusIdStr = parent?['uri'] as String?
    ..inReplyToUserIdStr = parent?['author']?['did'] as String?
    ..inReplyToScreenName = parent?['author']?['handle'] as String?;
}

TweetChain _chainOf(TweetWithCard tweet, {bool isPinned = false}) =>
    TweetChain(id: tweet.idStr ?? '', tweets: [tweet], isPinned: isPinned);

/// Reads an item of a feed: a post, or the repost of a post.
TweetChain? _parseFeedItem(Json item) {
  final post = item['post'];
  if (post is! Json) return null;
  final tweet = parseBlueskyPost(post);
  _setRepliedPost(tweet, item['reply']?['parent'] as Json?);

  final reason = item['reason'] as Json?;
  if (!_isRepost(item)) {
    return _chainOf(tweet, isPinned: reason?[r'$type'] == 'app.bsky.feed.defs#reasonPin');
  }
  final reposter = parseBlueskyUser(reason?['by'] as Json? ?? const {});
  return _chainOf(
    TweetWithCard()
      ..idStr = reason?['uri'] as String? ?? '${tweet.idStr}#${reposter.idStr}'
      ..user = reposter
      ..createdAt = _shownAt(item) ?? tweet.createdAt
      ..fullText = tweet.fullText
      ..text = tweet.text
      ..displayTextRange = tweet.displayTextRange
      ..retweetedStatusWithCard = tweet,
  );
}

bool _isRepost(Json item) => item['reason']?[r'$type'] == 'app.bsky.feed.defs#reasonRepost';

/// When the item entered the feed: the date of the repost, or else that of the post.
DateTime? _shownAt(Json item) {
  if (_isRepost(item)) return DateTime.tryParse(item['reason']?['indexedAt'] as String? ?? '');
  final post = item['post'] as Json? ?? const {};
  return _postedAt(post, post['record'] as Json? ?? const {});
}

TweetStatus parseBlueskyFeed(Json body) => TweetStatus(
  chains: jsonObjects(body['feed']).map(_parseFeedItem).nonNulls.toList(),
  cursorBottom: body['cursor'] as String?,
  cursorTop: null,
);

TweetStatus parseBlueskySearch(Json body) => TweetStatus(
  chains: jsonObjects(searchAsBlueskyFeed(body)['feed']).map(_parseFeedItem).nonNulls.toList(),
  cursorBottom: null,
  cursorTop: null,
);

/// The posts a search found, in the shape of a feed. Its cursor is the date of the last one, as in the feed of an
/// account.
Json searchAsBlueskyFeed(Json body) {
  final posts = jsonObjects(body['posts']);
  return {
    // A search only tells the id of the post a reply answers
    'feed': posts.map((post) => <String, dynamic>{'post': post, 'reply': post['record']?['reply']}).toList(),
    'cursor': posts.lastOrNull?['indexedAt'],
  };
}

/// Merges a page of the feed of several accounts into one page, from the newest post to the oldest.
///
/// The cursor of a feed is the date of its last item. Some accounts post more than others, so their pages do not go
/// back as far: the merged page stops where the shortest one does, and that date is the cursor of all the accounts.
TweetStatus mergeBlueskyFeeds(List<Json> feeds, {required bool includeReposts}) {
  final cursor = feeds
      .map((feed) => feed['cursor'] as String?)
      .nonNulls
      .where((cursor) => DateTime.tryParse(cursor) != null)
      .fold<String?>(null, (latest, cursor) {
        return latest == null || DateTime.parse(cursor).isAfter(DateTime.parse(latest)) ? cursor : latest;
      });
  final end = cursor == null ? null : DateTime.parse(cursor);
  final items = feeds
      .expand((feed) => jsonObjects(feed['feed']))
      .where((item) => includeReposts || !_isRepost(item))
      .map((item) => (item: item, shownAt: _shownAt(item)))
      .where((e) => e.shownAt != null && (end == null || !e.shownAt!.isBefore(end)))
      .sorted((a, b) => b.shownAt!.compareTo(a.shownAt!));
  return TweetStatus(
    chains: items.map((e) => _parseFeedItem(e.item)).nonNulls.toList(),
    cursorBottom: cursor,
    cursorTop: null,
  );
}

/// Reads a post with the ones it answers above it, and its replies below: what its author went on to say, then the most
/// liked ones.
TweetStatus parseBlueskyThread(Json body) {
  final thread = body['thread'] as Json? ?? const {};
  final byLikes = _shownReplies(thread).sorted(
    (a, b) => (b['post']?['likeCount'] as int? ?? 0).compareTo(a['post']?['likeCount'] as int? ?? 0),
  );
  final author = _authorOf(thread);
  final replies = [
    ...byLikes.where((reply) => _authorOf(reply) == author),
    ...byLikes.where((reply) => _authorOf(reply) != author),
  ];
  return TweetStatus(
    chains: [
      ..._ancestorsOf(thread).map(_ancestorPost).map(_chainOf),
      if (thread['post'] is Json) _chainOf(_threadPost(thread)),
      ...replies.map((reply) => _replyChain(reply, thread)),
    ],
    cursorBottom: null,
    cursorTop: null,
  );
}

Iterable<Json> _shownReplies(Json node) => jsonObjects(node['replies']).where((reply) => reply['post'] is Json);

List<Json> _ancestorsOf(Json node) {
  final parent = node['parent'];
  return parent is Json ? [..._ancestorsOf(parent), parent] : const [];
}

dynamic _authorOf(Json node) => node['post']?['author']?['did'];

/// A post above the opened one, or a notice when it was deleted or its author blocked the one who answers.
TweetWithCard _ancestorPost(Json node) => node['post'] is Json
    ? _threadPost(node)
    : (TweetWithCard()
        ..idStr = node['uri'] as String?
        ..isTombstone = true);

TweetWithCard _threadPost(Json node, [Json? parent]) {
  final tweet = parseBlueskyPost(node['post'] as Json);
  final replied = (parent ?? node['parent']) as Json?;
  // A deleted post still has its uri, so that the post stays a reply
  _setRepliedPost(tweet, replied?['post'] as Json? ?? replied);
  return tweet;
}

/// A reply, followed by what its author went on to answer to it.
TweetChain _replyChain(Json reply, Json parent) {
  final author = _authorOf(reply);
  Iterable<TweetWithCard> follow(Json node) sync* {
    final next = _shownReplies(node).where((child) => _authorOf(child) == author).firstOrNull;
    if (next == null) return;
    yield _threadPost(next, node);
    yield* follow(next);
  }

  final first = _threadPost(reply, parent);
  return TweetChain(id: first.idStr ?? '', tweets: [first, ...follow(reply)], isPinned: false);
}

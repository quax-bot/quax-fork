import 'package:quax/mastodon/mastodon_embed.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_text.dart';
import 'package:quax/network/thread.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/json.dart';

List<Author> parseMastodonAuthors(dynamic accounts) => jsonObjects(accounts).map(parseMastodonAuthor).toList();

Author parseMastodonAuthor(Json account) {
  final handle = mastodonHandle(account['acct'] as String? ?? '');
  final name = withoutCustomEmojis(account['display_name'] as String? ?? '', account['emojis']);
  return Author(
    id: mastodonAccountId('${account['id']}'),
    handle: handle,
    name: name.isEmpty ? handle.split('@').first : name,
    avatarUrl: account['avatar'] as String?,
    joinedAt: DateTime.tryParse(account['created_at'] as String? ?? ''),
  );
}

Profile parseMastodonProfile(Json account) => Profile(
  author: parseMastodonAuthor(account),
  bio: readMastodonHtml(account['note'] as String? ?? ''),
  website: _websiteOf(account),
  bannerUrl: _bannerOf(account),
  following: account['following_count'] as int?,
  followers: account['followers_count'] as int?,
  url: account['url'] as String?,
);

/// The server sends a blank picture for an account without a banner.
String? _bannerOf(Json account) {
  final banner = account['header'] as String?;
  return banner == null || banner.endsWith('/missing.png') ? null : banner;
}

/// The first link of the fields of a profile.
LinkPart? _websiteOf(Json account) => jsonObjects(
  account['fields'],
).expand((field) => readMastodonHtml(field['value'] as String? ?? '').parts).whereType<LinkPart>().firstOrNull;

/// Reads a post, or the repost of a post.
Post parseMastodonPost(Json status) {
  final id = mastodonPostId('${status['id']}');
  final author = parseMastodonAuthor(status['account'] as Json? ?? const {});
  final createdAt = DateTime.tryParse(status['created_at'] as String? ?? '');
  if (status['reblog'] case final Json reposted) {
    return Post(id: id, author: author, createdAt: createdAt, repostOf: parseMastodonPost(reposted));
  }
  final warning = status['spoiler_text'] as String? ?? '';
  return Post(
    id: id,
    author: author,
    createdAt: createdAt,
    text: readMastodonHtml(status['content'] as String? ?? '', mentions: status['mentions']),
    warning: warning.isEmpty ? null : warning,
    media: mastodonMediaOf(status),
    attachments: mastodonAttachmentsOf(status),
    replyTo: _replyTo(status),
    counts: PostCounts(
      replies: status['replies_count'] as int?,
      reposts: status['reblogs_count'] as int?,
      quotes: status['quotes_count'] as int?,
      likes: status['favourites_count'] as int?,
    ),
    language: status['language'] as String?,
    sensitive: status['sensitive'] == true,
    url: status['url'] as String?,
  );
}

ReplyTo? _replyTo(Json status) {
  final repliedPost = status['in_reply_to_id'];
  final repliedAccount = status['in_reply_to_account_id'];
  if (repliedPost == null || repliedAccount == null) return null;
  final account = [
    ...jsonObjects(status['mentions']),
    ?status['account'] as Json?,
  ].where((account) => account['id'] == repliedAccount).firstOrNull;
  return ReplyTo(
    postId: mastodonPostId('$repliedPost'),
    handle: account == null ? null : mastodonHandle(account['acct'] as String? ?? ''),
  );
}

/// Reads a page of posts. The next one starts after its last post.
PostPage parseMastodonPage(dynamic statuses, {bool arePinned = false}) {
  final posts = jsonObjects(statuses);
  return PostPage(
    posts.map(parseMastodonPost).map((post) => Conversation.of(post, isPinned: arePinned)).toList(),
    nextCursor: arePinned ? null : posts.lastOrNull?['id'] as String?,
  );
}

/// Reads [status] with its [context]: the posts it answers above it, and its replies below.
PostPage parseMastodonThread(Json status, Json context) => threadOf(
  parseMastodonPost(status),
  ancestors: jsonObjects(context['ancestors']).map(parseMastodonPost),
  answers: jsonObjects(context['descendants']).map(parseMastodonPost),
);

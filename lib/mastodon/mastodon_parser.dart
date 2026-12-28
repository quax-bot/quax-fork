import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/client/client.dart';
import 'package:quax/mastodon/mastodon_embed.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_text.dart';
import 'package:quax/network/network_json.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

List<UserWithExtra> parseMastodonUsers(dynamic accounts) => jsonObjects(accounts).map(parseMastodonUser).toList();

UserWithExtra parseMastodonUser(Json account) {
  final handle = mastodonHandle(account['acct'] as String? ?? '');
  final name = withoutCustomEmojis(account['display_name'] as String? ?? '', account['emojis']);
  final description = readMastodonHtml(account['note'] as String? ?? '');
  final link = _profileLink(account);
  return UserWithExtra.fromArguments(
    idStr: mastodonAccountId('${account['id']}'),
    screenName: handle,
    name: name.isEmpty ? handle.split('@').first : name,
    description: description.text,
    url: link?.url,
    entities: UserEntities()
      ..description = (UserEntityUrl()..urls = description.links)
      ..url = (UserEntityUrl()..urls = [?link]),
    verified: false,
    followersCount: account['followers_count'] as int?,
    friendsCount: account['following_count'] as int?,
    statusesCount: account['statuses_count'] as int?,
    createdAt: DateTime.tryParse(account['created_at'] as String? ?? ''),
    profileImageUrlHttps: account['avatar'] as String?,
    profileBannerUrl: _bannerOf(account),
    possiblySensitive: false,
  );
}

/// The server sends a blank picture for an account without a banner.
String? _bannerOf(Json account) {
  final banner = account['header'] as String?;
  return banner == null || banner.endsWith('/missing.png') ? null : banner;
}

/// The first link of the fields of a profile, as X only has one.
Url? _profileLink(Json account) => jsonObjects(
  account['fields'],
).map((field) => readMastodonHtml(field['value'] as String? ?? '').links.firstOrNull).nonNulls.firstOrNull;

/// Reads a post, or the repost of a post.
TweetWithCard parseMastodonPost(Json status) {
  final reposted = status['reblog'];
  final tweet = TweetWithCard()
    ..idStr = mastodonPostId('${status['id']}')
    ..user = parseMastodonUser(status['account'] as Json? ?? const {})
    ..createdAt = DateTime.tryParse(status['created_at'] as String? ?? '')
    ..isQuoteStatus = false;
  if (reposted is Json) {
    final post = parseMastodonPost(reposted);
    return tweet
      ..fullText = post.fullText
      ..text = post.text
      ..displayTextRange = post.displayTextRange
      ..retweetedStatusWithCard = post;
  }
  _setText(tweet, status);
  _setRepliedPost(tweet, status);
  addMastodonEmbeds(tweet, status);
  return tweet
    ..lang = status['language'] as String?
    ..replyCount = status['replies_count'] as int?
    ..retweetCount = status['reblogs_count'] as int?
    ..quoteCount = status['quotes_count'] as int? ?? 0
    ..favoriteCount = status['favourites_count'] as int?
    ..possiblySensitive = status['sensitive'] as bool?;
}

void _setText(TweetWithCard tweet, Json status) {
  final warning = status['spoiler_text'] as String? ?? '';
  final content = status['content'] as String? ?? '';
  final read = readMastodonHtml(warning.isEmpty ? content : '<p>⚠️ $warning</p>$content', mentions: status['mentions']);
  tweet
    ..fullText = read.text
    ..text = read.text
    ..displayTextRange = [0, read.text.runes.length]
    ..entities = (Entities()
      ..urls = read.links
      ..userMentions = read.mentions);
}

void _setRepliedPost(TweetWithCard tweet, Json status) {
  final repliedPost = status['in_reply_to_id'];
  final repliedAccount = status['in_reply_to_account_id'];
  if (repliedPost == null || repliedAccount == null) return;
  final account = [
    ...jsonObjects(status['mentions']),
    ?status['account'] as Json?,
  ].where((account) => account['id'] == repliedAccount).firstOrNull;
  tweet
    ..inReplyToStatusIdStr = mastodonPostId('$repliedPost')
    ..inReplyToUserIdStr = mastodonAccountId('$repliedAccount')
    ..inReplyToScreenName = account == null ? null : mastodonHandle(account['acct'] as String? ?? '');
}

TweetChain _chainOf(List<TweetWithCard> tweets, {bool isPinned = false}) =>
    TweetChain(id: tweets.first.idStr ?? '', tweets: tweets, isPinned: isPinned);

/// Reads a page of posts. The next one starts after its last post.
TweetStatus parseMastodonPage(dynamic statuses, {bool arePinned = false}) {
  final posts = jsonObjects(statuses);
  return TweetStatus(
    chains: posts.map((status) => _chainOf([parseMastodonPost(status)], isPinned: arePinned)).toList(),
    cursorBottom: arePinned ? null : posts.lastOrNull?['id'] as String?,
    cursorTop: null,
  );
}

/// Reads [status] with its [context]: the posts it answers above it, and its replies below: what its author went on to
/// say, then the most liked ones.
TweetStatus parseMastodonThread(Json status, Json context) {
  final replies = <dynamic, List<Json>>{};
  for (final reply in jsonObjects(context['descendants'])) {
    replies.putIfAbsent(reply['in_reply_to_id'], () => []).add(reply);
  }
  final author = _authorOf(status);
  final direct = (replies[status['id']] ?? const <Json>[]).sorted(
    (a, b) => (b['favourites_count'] as int? ?? 0).compareTo(a['favourites_count'] as int? ?? 0),
  );
  return TweetStatus(
    chains: [
      ...jsonObjects(context['ancestors']).map((post) => _chainOf([parseMastodonPost(post)])),
      _chainOf([parseMastodonPost(status)]),
      for (final reply in [
        ...direct.where((reply) => _authorOf(reply) == author),
        ...direct.where((reply) => _authorOf(reply) != author),
      ])
        _chainOf(_followAuthor(reply, replies).map(parseMastodonPost).toList()),
    ],
    cursorBottom: null,
    cursorTop: null,
  );
}

dynamic _authorOf(Json status) => status['account']?['id'];

/// [reply], followed by what its author went on to answer to it.
Iterable<Json> _followAuthor(Json reply, Map<dynamic, List<Json>> replies) sync* {
  yield reply;
  final next = replies[reply['id']]?.where((child) => _authorOf(child) == _authorOf(reply)).firstOrNull;
  if (next != null) yield* _followAuthor(next, replies);
}

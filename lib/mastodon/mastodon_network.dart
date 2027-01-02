import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/mastodon/mastodon_feed_chunk.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/network_logos.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/network/profile_threads.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/paging.dart';

class MastodonNetwork extends SocialNetwork {
  const MastodonNetwork();

  @override
  String get key => 'mastodon';

  @override
  String nameIn(L10n l10n) => l10n.mastodon;

  @override
  IconData get logo => NetworkLogos.mastodon;

  @override
  bool owns(String id) => isMastodonId(id);

  @override
  Future<Profile> profile(AccountRef account) => Mastodon.getProfile(account);

  @override
  PostLoader profilePosts(Author author, ProfileTab tab) => tab.hasThreads
      ? profileThreads((cursor) => _postsInContext(author, tab, cursor))
      : (cursor) async => parseMastodonPage(
          await Mastodon.getLatestStatuses(
            author.id,
            includeReplies: true,
            includeReposts: false,
            onlyMedia: true,
            cursor: cursor,
          ),
        );

  Future<PostsInContext> _postsInContext(Author author, ProfileTab tab, String? cursor) async {
    final (statuses, pinned) = await (
      Mastodon.getLatestStatuses(
        author.id,
        includeReplies: tab == ProfileTab.postsAndReplies,
        includeReposts: true,
        cursor: cursor,
      ),
      cursor != null ? Future.value(PostPage.empty) : Mastodon.getPinnedPosts(author.id),
    ).wait;
    final latest = parseMastodonPage(statuses);
    final pinnedIds = pinned.conversations.map((conversation) => conversation.id).toSet();
    final page = PostPage([
      ...pinned.conversations,
      ...latest.conversations.where((conversation) => !pinnedIds.contains(conversation.id)),
    ], nextCursor: latest.nextCursor);
    return (page: page, above: await _answeredBy(page));
  }

  /// The posts that the replies of [page] answer, without those it already holds.
  Future<Map<String, List<Post>>> _answeredBy(PostPage page) async {
    final posts = page.conversations.expand((conversation) => conversation.posts);
    final ids = posts.map((post) => post.id).toSet();
    final answered = {
      for (final post in posts)
        if (post.replyTo?.postId case final id? when !ids.contains(id)) post.id: id,
    };
    final found = await postsById(answered.values.toSet().toList())
        // The replies still show without them
        .onError<Exception>((_, _) => const {});
    return {
      for (final MapEntry(key: reply, value: id) in answered.entries) reply: [?found[id]],
    };
  }

  @override
  Future<Map<String, Post>> postsById(List<String> ids) => Mastodon.getPostsByIds(ids);

  @override
  PostLoader thread(String id) =>
      (_) => Mastodon.getThread(id);

  @override
  Future<CursorPage<String, Author>> follows(Author author, {required bool following, String? cursor}) =>
      Mastodon.getFollows(author.id, following: following, cursor: cursor);

  @override
  NetworkSearch get search => const _MastodonSearch();

  @override
  NetworkTrends get trends => const WorldTrends(Mastodon.getTrends);

  @override
  List<FeedChunk> chunksOf(List<Subscription> subscriptions, FeedOptions options) => [
    for (final account in subscriptions) MastodonFeedChunk(account, options),
  ];

  @override
  String profileUrl(Profile profile) => profile.url ?? mastodonProfileUrl(profile.author.handle);

  @override
  String postUrl(Post post) => post.url ?? mastodonPostUrl(post.author.handle, post.id);

  // https://mastodon.social/@Mastodon, and https://mastodon.social/@Mastodon/115100000000000000
  @override
  Future<LinkTarget?> resolve(Uri link) async {
    if (link.host != mastodonServer) return null;
    return switch (link.pathSegments.where((part) => part.isNotEmpty).toList()) {
      [final account] when account.startsWith('@') => ProfileLink(AccountRef(handle: _handleIn(account))),
      [final account, final number] when account.startsWith('@') && int.tryParse(number) != null => PostLink(
        mastodonPostId(number),
        handle: _handleIn(account),
      ),
      _ => null,
    };
  }

  static String _handleIn(String account) => mastodonHandle(account.substring(1));
}

/// Without an account, the server only searches posts by hashtag.
class _MastodonSearch extends NetworkSearch {
  const _MastodonSearch();

  @override
  List<SearchTab> get tabs => const [SearchTab.top, SearchTab.latest, SearchTab.media, SearchTab.people];

  @override
  PostLoader posts(String query, SearchTab tab) {
    Future<PostPage> latest(String? cursor) =>
        Mastodon.getTagPosts(query, onlyMedia: tab == SearchTab.media, cursor: cursor);
    return tab == SearchTab.top ? latest.sortedBy(_mostPopularFirst, count: _pagesSorted) : latest;
  }

  // The server only sorts by date. Each page takes it seconds, so the first posts wait for two of them, 80 posts
  static const _pagesSorted = 2;

  static List<Conversation> _mostPopularFirst(Iterable<Conversation> posts) =>
      posts.sorted((a, b) => _popularity(b.posts.first.counts).compareTo(_popularity(a.posts.first.counts))).toList();

  static int _popularity(PostCounts counts) => (counts.likes ?? 0) + (counts.reposts ?? 0);

  @override
  Future<List<Author>> accounts(String query) => Mastodon.searchUsers(query);
}

import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_account.dart';
import 'package:quax/bluesky/bluesky_account_row.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_feed_chunk.dart';
import 'package:quax/bluesky/bluesky_ids.dart';
import 'package:quax/bluesky/bluesky_search.dart';
import 'package:quax/bluesky/bluesky_trend.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/network_account.dart';
import 'package:quax/network/network_logos.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/network/profile_threads.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';
import 'package:quax/search/search_filter_labels.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/search/supported_filters.dart';
import 'package:quax/utils/paging.dart';

class BlueskyNetwork extends SocialNetwork {
  const BlueskyNetwork();

  @override
  String get key => 'bluesky';

  @override
  String nameIn(L10n l10n) => l10n.bluesky;

  @override
  IconData get logo => NetworkLogos.bluesky;

  @override
  bool owns(String id) => isBlueskyId(id);

  /// An account can change its handle, but keeps its id.
  @override
  Future<Profile> profile(AccountRef account) => Bluesky.getProfile(account.id ?? account.handle ?? '');

  @override
  PostLoader profilePosts(Author author, ProfileTab tab) => tab.hasThreads
      ? profileThreads((cursor) => Bluesky.getPosts(author.id, tab, cursor: cursor))
      : (cursor) async => (await Bluesky.getPosts(author.id, tab, cursor: cursor)).page;

  @override
  PostLoader thread(String id) =>
      (_) => Bluesky.getThread(id);

  @override
  Future<CursorPage<String, Author>> follows(Author author, {required bool following, String? cursor}) =>
      Bluesky.getFollows(author.id, following: following, cursor: cursor);

  @override
  NetworkSearch get search => const _BlueskySearch();

  @override
  NetworkTrends get trends => WorldTrends(() async => parseBlueskyTrends(await Bluesky.getTrends()));

  @override
  NetworkAccount get account => const _BlueskyLogin();

  @override
  List<FeedChunk> chunksOf(List<Subscription> subscriptions, FeedOptions options) =>
      blueskyChunksOf(subscriptions, includeReplies: options.includeReplies, hasPages: blueskyAccount.isConnected);

  @override
  String profileUrl(Profile profile) => blueskyProfileUrl(profile.author.handle);

  @override
  String postUrl(Post post) => blueskyPostUrl(post.author.handle, post.id);

  // https://bsky.app/profile/bsky.app, and https://bsky.app/profile/bsky.app/post/3n2ozugncr22j
  @override
  Future<LinkTarget?> resolve(Uri link) async {
    if (link.host != 'bsky.app') return null;
    return switch (link.pathSegments.where((part) => part.isNotEmpty).toList()) {
      ['profile', final actor] => ProfileLink(isBlueskyId(actor) ? AccountRef(id: actor) : AccountRef(handle: actor)),
      ['profile', final actor, 'post', final key, ...] => await _postLink(actor, key),
      _ => null,
    };
  }

  Future<PostLink?> _postLink(String actor, String key) async {
    if (isBlueskyId(actor)) return PostLink(blueskyPostId(actor, key));
    try {
      final did = await Bluesky.resolveHandle(actor);
      return did == null ? null : PostLink(blueskyPostId(did, key), handle: actor);
    } catch (_) {
      return null;
    }
  }
}

class _BlueskyLogin extends NetworkAccount {
  const _BlueskyLogin();

  @override
  Future<void> load() => blueskyAccount.load();

  @override
  void observe(VoidCallback onChanged) => blueskyAccount.observer(onState: (_) => onChanged());

  @override
  Widget get row => const BlueskyAccountRow();
}

class _BlueskySearch extends NetworkSearch {
  const _BlueskySearch();

  @override
  List<SearchTab> get tabs => const [SearchTab.top, SearchTab.latest, SearchTab.media, SearchTab.people];

  @override
  SupportedFilters get filters => blueskyFilters;

  @override
  String postsOf(Author author) => 'from:${author.handle}';

  @override
  PostLoader posts(String query, SearchTab tab) {
    final parsed = SearchQuery.parse(query, appSearchLanguage(), blueskyFilters);
    return switch (parsed.filters.trend) {
      final trend? => blueskyTrendPosts(trend.id, parsed, tab),
      null => (cursor) => Bluesky.searchPosts(query, tab, cursor: cursor),
    };
  }

  @override
  Future<List<Author>> accounts(String query) => Bluesky.searchUsers(query);
}

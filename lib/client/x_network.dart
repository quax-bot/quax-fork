import 'dart:math';

import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/refresh/x_feed_refresher.dart';
import 'package:quax/client/regulated_fetch.dart';
import 'package:quax/client/x_feed_chunk.dart';
import 'package:quax/client/x_links.dart';
import 'package:quax/client/x_search.dart';
import 'package:quax/client/x_translation.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/network/refresh/feed_refresher.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/paging.dart';

const _site = 'https://x.com';

class XNetwork extends SocialNetwork {
  const XNetwork();

  static final _number = RegExp(r'^\d+$');

  @override
  String get key => 'x';

  @override
  String nameIn(L10n l10n) => l10n.x;

  @override
  bool owns(String id) => _number.hasMatch(id);

  /// The website asks for a profile by its handle, even when it knows its id.
  @override
  Future<Profile> profile(AccountRef account) => switch (account) {
    AccountRef(:final handle?) => Twitter.getProfileByScreenName(handle),
    AccountRef(:final id) => Twitter.getProfileById(id ?? ''),
  };

  @override
  PostLoader profilePosts(Author author, ProfileTab tab) =>
      endingWhenSparse((cursor) => Twitter.getUserPosts(author.id, tab, cursor: cursor, count: 20));

  /// X can send the replies of the first pages again on the next ones.
  @override
  PostLoader thread(String id) {
    final seen = <String>{};
    return (cursor) async {
      if (cursor == null) seen.clear();
      final page = await Twitter.getPost(id, cursor: cursor);
      if (cursor != null && page.nextCursor == cursor) return PostPage.empty;
      final unseen = page.conversations.skipWhile((conversation) => seen.contains(conversation.id)).toList();
      seen.addAll(unseen.map((conversation) => conversation.id));
      return PostPage(unseen, nextCursor: page.nextCursor, error: page.error);
    };
  }

  @override
  Future<Map<String, Post>> postsById(List<String> ids) => Twitter.getPostsByIds(ids);

  @override
  PostTranslator get translate => translateOnX;

  @override
  Future<CursorPage<String, Author>> follows(Author author, {required bool following, String? cursor}) =>
      (following ? Twitter.getFollowing : Twitter.getFollowers)(author.id, cursor: cursor, count: 20);

  @override
  NetworkSearch get search => const XSearch();

  @override
  NetworkTrends get trends => const TrendsByPlace();

  @override
  List<FeedChunk> chunksOf(List<Subscription> subscriptions, FeedOptions options) =>
      xFeedChunksOf(subscriptions, options);

  @override
  FeedRefresher refresherFor(FeedRefreshHost host) => XFeedRefresher(
    host,
    fetch: RegulatedFetch.instance,
    accounts: () => mockXServer.isEmpty ? knownAccounts : [mockAccount],
    accountsChanged: accountsChanged,
    random: Random(),
  );

  @override
  String profileUrl(Profile profile) => '$_site/${profile.author.handle}';

  @override
  String postUrl(Post post) => '$_site/${post.author.handle}/status/${post.id}';

  @override
  Future<LinkTarget?> resolve(Uri link) => resolveXLink(link);
}

/// X goes on giving pages with next to no post: ends the list after 5 of them.
PostLoader endingWhenSparse(PostLoader load) {
  var sparsePages = 0;
  return (cursor) async {
    if (cursor == null) sparsePages = 0;
    final page = await load(cursor);
    if (page.conversations.length < 5) sparsePages++;
    final hasEnded = page.conversations.length < 5 && sparsePages > 5;
    return hasEnded ? PostPage(page.conversations, error: page.error) : page;
  };
}

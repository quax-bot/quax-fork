import 'package:quax/client/client.dart';
import 'package:quax/client/x_feed_query.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/conversation.dart';

/// A chunk X loads with one request. X counts it on an account, so the refresh can pick which one sends it.
sealed class XFeedChunk extends FeedChunk {
  const XFeedChunk();

  @override
  SocialNetwork get network => const XNetwork();

  /// The endpoint its pages are asked for on. X counts its quota.
  String get endpoint;

  @override
  Future<PostPage> load(String? cursor) => loadWith(null, cursor);

  /// Loads the page at [cursor] with [send], or with the client of the app.
  Future<PostPage> loadWith(XFetch? send, String? cursor) async =>
      (await _ask(send, cursor)).withoutDeadEnd(cursor);

  Future<PostPage> _ask(XFetch? send, String? cursor);
}

/// A chunk loaded by one X search. The search keeps or leaves out replies and reposts, as the feed asks.
sealed class SearchFeedChunk extends XFeedChunk {
  final FeedOptions options;

  const SearchFeedChunk(this.options);

  String get query;

  @override
  String get key => query;

  @override
  String get endpoint => searchTimelinePath;

  @override
  Future<PostPage> _ask(XFetch? send, String? cursor) => Twitter.searchPosts(query, cursor: cursor, send: send);
}

/// Accounts and saved searches, searched together.
class SharedSearchFeedChunk extends SearchFeedChunk {
  final List<SearchableSubscription> subscriptions;

  const SharedSearchFeedChunk(this.subscriptions, super.options);

  @override
  String get query => buildFeedSearchQuery(subscriptions, options);

  @override
  String get label => subscriptions.map((subscription) => subscription.name).join(', ');

  /// A saved search brings the posts of any author.
  @override
  bool hasUnrelatedPosts(PostPage page) {
    if (subscriptions.any((subscription) => subscription is! UserSubscription)) return false;
    final ids = subscriptions.map((subscription) => subscription.id).toSet();
    return page.conversations
        .expand((conversation) => conversation.posts)
        .map((post) => post.author.id)
        .any((id) => id.isNotEmpty && !ids.contains(id));
  }
}

/// The posts of the members of one list, who need not be followed.
/// X accepts list: only at the top of a search, not in brackets nor in an OR, so each list has a search of its own.
class ListFeedChunk extends SearchFeedChunk {
  final ListSubscription list;

  const ListFeedChunk(this.list, super.options);

  @override
  String get query => buildListSearchQuery(list.id, options);

  @override
  String get label => list.name;
}

/// The latest posts of one community. X search cannot find them.
/// They are never replies or reposts, so the filters of the feed do not apply.
class CommunityFeedChunk extends XFeedChunk {
  final CommunitySubscription community;

  const CommunityFeedChunk(this.community);

  @override
  String get key => 'community:${community.id}';

  @override
  String get label => community.name;

  @override
  String get endpoint => communityTweetsPath;

  @override
  Future<PostPage> _ask(XFetch? send, String? cursor) =>
      Twitter.getCommunityPosts(community.id, cursor: cursor, ranking: CommunityRanking.latest, send: send);
}

/// The chunks of [subscriptions]: the ones that can share a search first, then one for each of the others.
List<XFeedChunk> xFeedChunksOf(List<Subscription> subscriptions, FeedOptions options) => [
  ...packFeedChunks(
    subscriptions.whereType<SearchableSubscription>().toList(),
    options,
  ).map((shared) => SharedSearchFeedChunk(shared, options)),
  for (final subscription in subscriptions)
    ...switch (subscription) {
      SearchableSubscription() => const <XFeedChunk>[],
      CommunitySubscription() => [CommunityFeedChunk(subscription)],
      ListSubscription() => [ListFeedChunk(subscription, options)],
    },
];

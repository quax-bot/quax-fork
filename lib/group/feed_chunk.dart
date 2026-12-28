import 'package:crypto/crypto.dart';
import 'package:quax/bluesky/bluesky_account.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/search_query.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/utils/iterables.dart';

/// A part of a feed. It loads on its own, with one request when it comes from X, and has its own cache.
sealed class FeedChunk {
  /// The key of its cache.
  String get hash;
}

/// A chunk loaded by one X search. The search keeps or leaves out replies and reposts, as the feed asks.
sealed class SearchFeedChunk extends FeedChunk {
  final bool includeReplies;
  final bool includeRetweets;

  SearchFeedChunk({required this.includeReplies, required this.includeRetweets});

  String get query;

  /// The same query finds the same posts, so it is the key of the cache.
  @override
  String get hash => _sha1(query);
}

/// Accounts and saved searches, searched together.
class SharedSearchFeedChunk extends SearchFeedChunk {
  final List<SearchableSubscription> subscriptions;

  SharedSearchFeedChunk(this.subscriptions, {required super.includeReplies, required super.includeRetweets});

  @override
  String get query =>
      buildFeedSearchQuery(subscriptions, includeReplies: includeReplies, includeRetweets: includeRetweets);
}

/// The latest posts of one community. X search cannot find them.
/// They are never replies or reposts, so the filters of the feed do not apply.
class CommunityFeedChunk extends FeedChunk {
  final CommunitySubscription community;

  CommunityFeedChunk(this.community);

  @override
  String get hash => _sha1('community:${community.id}');
}

/// The posts of the members of one list.
/// X accepts list: only at the top of a search, not in brackets nor in an OR, so each list has a search of its own.
class ListFeedChunk extends SearchFeedChunk {
  final ListSubscription list;

  ListFeedChunk(this.list, {required super.includeReplies, required super.includeRetweets});

  @override
  String get query => buildListSearchQuery(list.id, includeReplies: includeReplies, includeRetweets: includeRetweets);
}

/// The latest posts of accounts of another network, which needs none of the accounts of X.
sealed class NetworkFeedChunk extends FeedChunk {
  List<UserSubscription> get accounts;
}

/// The latest posts of one Mastodon account, which has no search to share.
class MastodonFeedChunk extends NetworkFeedChunk {
  final UserSubscription account;
  final bool includeReplies;
  final bool includeReposts;

  MastodonFeedChunk(this.account, {required this.includeReplies, required this.includeReposts});

  @override
  List<UserSubscription> get accounts => [account];

  @override
  String get hash => _sha1('${account.id}:$includeReplies:$includeReposts');
}

/// The latest posts of Bluesky accounts. They have pages once the user logged in to Bluesky, and a single one otherwise.
class BlueskyFeedChunk extends NetworkFeedChunk {
  @override
  final List<UserSubscription> accounts;
  final bool includeReplies;
  final bool hasPages;

  BlueskyFeedChunk(this.accounts, {required this.includeReplies, this.hasPages = false});

  List<String> get ids => accounts.map((account) => account.id).toList();

  @override
  String get hash => _sha1('bluesky:$includeReplies:$hasPages:${ids.join(',')}');
}

/// Without an account, one chunk holds them all: it can tell how far back the posts of all of them go.
List<BlueskyFeedChunk> _blueskyChunksOf(List<UserSubscription> accounts, {required bool includeReplies}) {
  final hasPages = blueskyAccount.isConnected;
  if (accounts.isEmpty) return const [];
  return accounts
      .slices(hasPages ? maxBlueskyAuthors : accounts.length)
      .map((some) => BlueskyFeedChunk(some, includeReplies: includeReplies, hasPages: hasPages))
      .toList();
}

SocialNetwork? _networkOf(Subscription subscription) =>
    subscription is UserSubscription ? networkOfActor(subscription.id) : null;

String _sha1(String text) => sha1.convert(text.codeUnits).toString();

/// Splits a feed into chunks. The oldest subscriptions come first, so a new one only changes the last chunk.
List<FeedChunk> feedChunksOf(SubscriptionGroupGet group) {
  final sorted = group.feedSubscriptions.sorted((a, b) => a.createdAt.compareTo(b.createdAt));
  final onBluesky = sorted.where((account) => _networkOf(account) is BlueskyNetwork).cast<UserSubscription>().toList();
  final onMastodon = sorted.where((account) => _networkOf(account) is MastodonNetwork).cast<UserSubscription>();
  final subscriptions = sorted.where((subscription) => _networkOf(subscription) == null).toList();
  final searchable = subscriptions.whereType<SearchableSubscription>().toList();
  final packed = packFeedChunks(
    searchable,
    includeReplies: group.includeReplies,
    includeRetweets: group.includeRetweets,
  );
  return [
    ...packed.map(
      (chunk) =>
          SharedSearchFeedChunk(chunk, includeReplies: group.includeReplies, includeRetweets: group.includeRetweets),
    ),
    ...subscriptions.map((subscription) => _ownChunk(subscription, group)).nonNulls,
    ..._blueskyChunksOf(onBluesky, includeReplies: group.includeReplies),
    ...onMastodon.map(
      (account) => MastodonFeedChunk(
        account,
        includeReplies: group.includeReplies,
        includeReposts: group.includeRetweets,
      ),
    ),
  ];
}

/// The chunk of a subscription that cannot share an X search. Null for the others.
FeedChunk? _ownChunk(Subscription subscription, SubscriptionGroupGet group) => switch (subscription) {
  SearchableSubscription() => null,
  CommunitySubscription() => CommunityFeedChunk(subscription),
  ListSubscription() => ListFeedChunk(
    subscription,
    includeReplies: group.includeReplies,
    includeRetweets: group.includeRetweets,
  ),
};

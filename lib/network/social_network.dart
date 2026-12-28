import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/client/client.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/user.dart';

/// A social network other than X, read into the models of X. Its accounts and posts share the tables and the screens
/// of X: only their ids tell them apart.
abstract interface class SocialNetwork {
  IconData get icon;
  Color get color;
  String nameIn(L10n l10n);

  /// Whether [actor], an account id or a handle, is one of this network.
  bool ownsActor(String actor);
  bool ownsPost(String id);

  Future<Profile> getProfile(String actor);

  /// The accounts [actor] follows, or its followers. [type] is the one X uses.
  Future<Follows> getFollows(String actor, String type, {String? cursor});

  /// The posts of a tab of a profile. [type] is the one X uses for the same tab.
  Future<TweetStatus> getPosts(String actor, String type, {required bool includeReplies, String? cursor});

  /// A post with the ones it answers above it, and its replies below.
  Future<TweetStatus> getThread(String id);

  /// The posts found for [query] in a tab of the search. [product] is the one X uses for the same tab.
  Future<TweetStatus> searchPosts(String query, {required String product, String? cursor});
  Future<List<UserWithExtra>> searchUsers(String query);

  Future<List<NetworkTrend>> getTrends();

  String profileUrl(String handle);
  String postUrl(String handle, String id);
}

/// A trend, and what a tap on it opens.
class NetworkTrend {
  final String name;
  final int? postCount;
  final void Function(BuildContext context) open;

  const NetworkTrend({required this.name, required this.postCount, required this.open});
}

const _networks = <SocialNetwork>[BlueskyNetwork(), MastodonNetwork()];

/// The network of [actor], an account id or a handle. Null for X.
SocialNetwork? networkOfActor(String? actor) =>
    actor == null ? null : _networks.where((network) => network.ownsActor(actor)).firstOrNull;

/// The network of the post [id]. Null for X.
SocialNetwork? networkOfPost(String? id) =>
    id == null ? null : _networks.where((network) => network.ownsPost(id)).firstOrNull;

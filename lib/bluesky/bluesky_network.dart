import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_feed_screen.dart';
import 'package:quax/bluesky/bluesky_ids.dart';
import 'package:quax/client/client.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/user.dart';

class BlueskyNetwork implements SocialNetwork {
  const BlueskyNetwork();

  @override
  IconData get icon => Icons.cloud;

  @override
  Color get color => const Color(0xFF1185FE);

  @override
  String nameIn(L10n l10n) => l10n.bluesky;

  @override
  bool ownsActor(String actor) => isBlueskyActor(actor);

  @override
  bool ownsPost(String id) => isBlueskyPost(id);

  @override
  Future<Profile> getProfile(String actor) => Bluesky.getProfile(actor);

  @override
  Future<Follows> getFollows(String actor, String type, {String? cursor}) =>
      Bluesky.getFollows(actor, type, cursor: cursor);

  @override
  Future<TweetStatus> getPosts(String actor, String type, {required bool includeReplies, String? cursor}) =>
      Bluesky.getPosts(actor, type, includeReplies: includeReplies, cursor: cursor);

  @override
  Future<TweetStatus> getThread(String id) => Bluesky.getThread(id);

  @override
  Future<TweetStatus> searchPosts(String query, {required String product, String? cursor}) =>
      Bluesky.searchPosts(query, product: product, cursor: cursor);

  @override
  Future<List<UserWithExtra>> searchUsers(String query) => Bluesky.searchUsers(query);

  @override
  Future<List<NetworkTrend>> getTrends() async => [
    for (final trend in await Bluesky.getTrends())
      NetworkTrend(
        name: trend.name,
        postCount: trend.postCount,
        // A trend has a feed of its own: few posts hold its name
        open: (context) => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => BlueskyFeedScreen(name: trend.name, uri: trend.feedUri)),
        ),
      ),
  ];

  @override
  String profileUrl(String handle) => blueskyProfileUrl(handle);

  @override
  String postUrl(String handle, String id) => blueskyPostUrl(handle, id);
}

import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/search/search.dart';
import 'package:quax/search/search_network.dart';
import 'package:quax/user.dart';

class MastodonNetwork implements SocialNetwork {
  const MastodonNetwork();

  @override
  IconData get icon => Icons.hub;

  @override
  Color get color => const Color(0xFF7B7DFF);

  @override
  String nameIn(L10n l10n) => l10n.mastodon;

  @override
  bool ownsActor(String actor) => isMastodonActor(actor);

  @override
  bool ownsPost(String id) => isMastodonPost(id);

  @override
  Future<Profile> getProfile(String actor) => Mastodon.getProfile(actor);

  @override
  Future<Follows> getFollows(String actor, String type, {String? cursor}) =>
      Mastodon.getFollows(actor, type, cursor: cursor);

  @override
  Future<TweetStatus> getPosts(String actor, String type, {required bool includeReplies, String? cursor}) async {
    final isMediaTab = type == 'media' || type == 'photos';
    final (latest, pinned) = await (
      Mastodon.getLatestPosts(
        actor,
        includeReplies: includeReplies || isMediaTab,
        includeReposts: !isMediaTab,
        onlyMedia: isMediaTab,
        cursor: cursor,
      ),
      type == 'profile' && cursor == null ? Mastodon.getPinnedPosts(actor) : Future.value(TweetStatus(chains: const [], cursorBottom: null, cursorTop: null)),
    ).wait;
    final pinnedIds = pinned.chains.map((chain) => chain.id).toSet();
    return TweetStatus(
      chains: [...pinned.chains, ...latest.chains.where((chain) => !pinnedIds.contains(chain.id))],
      cursorBottom: latest.cursorBottom,
      cursorTop: null,
    );
  }

  @override
  Future<TweetStatus> getThread(String id) => Mastodon.getThread(id);

  @override
  Future<TweetStatus> searchPosts(String query, {required String product, String? cursor}) =>
      Mastodon.getTagPosts(query, onlyMedia: product == 'Media', cursor: cursor);

  @override
  Future<List<UserWithExtra>> searchUsers(String query) => Mastodon.searchUsers(query);

  @override
  Future<List<NetworkTrend>> getTrends() async => [
    for (final trend in await Mastodon.getTrends())
      NetworkTrend(
        name: '#${trend.tag}',
        postCount: trend.postCount,
        open: (context) => Navigator.pushNamed(
          context,
          routeSearch,
          arguments: SearchArguments(SearchTab.latest, network: SearchNetwork.mastodon, query: '#${trend.tag}'),
        ),
      ),
  ];

  @override
  String profileUrl(String handle) => mastodonProfileUrl(handle);

  @override
  String postUrl(String handle, String id) => mastodonPostUrl(handle, id);
}

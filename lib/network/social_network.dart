import 'package:flutter/widgets.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/network_account.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/network/refresh/direct_refresher.dart';
import 'package:quax/network/refresh/feed_refresher.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/paging.dart';

/// The icon that tells the accounts and posts of a network apart.
typedef NetworkLook = ({IconData icon, Color color});

/// What a feed keeps besides the posts of its accounts.
typedef FeedOptions = ({bool includeReplies, bool includeReposts});

/// Gives the text of [post] in the language of [locale], or throws a [TranslationException].
typedef PostTranslator = Future<PostText> Function(Post post, Locale locale);

/// Why a network did not translate a post.
class TranslationException implements Exception {
  final String message;

  const TranslationException(this.message);

  @override
  String toString() => message;
}

/// A social network, read into the models QuaX shares between them. What it leaves null, it does not have.
abstract class SocialNetwork {
  const SocialNetwork();

  /// Names the network in the settings, so it never changes.
  String get key;

  String nameIn(L10n l10n);

  /// Null for the network that needs no badge.
  NetworkLook? get look => null;

  /// Whether [id], of an account or of a post, is one of this network. No other network has such ids.
  bool owns(String id);

  Future<Profile> profile(AccountRef account);

  /// The posts of a tab of the profile of [author].
  PostLoader profilePosts(Author author, ProfileTab tab);

  /// The post [id], with the ones it answers above it, and its replies below.
  PostLoader thread(String id);

  /// The posts among [ids] it still shows, by id.
  Future<Map<String, Post>> postsById(List<String> ids) async => const {};

  /// Translates the text of a post. Null when the network does not.
  PostTranslator? get translate => null;

  /// The tabs of the profiles it can fill, in the order they are shown.
  List<ProfileTab> get profileTabs => const [
    ProfileTab.posts,
    ProfileTab.postsAndReplies,
    ProfileTab.photos,
    ProfileTab.media,
  ];

  /// The accounts [author] follows, or its followers. Only asked for when its [Profile] counts them.
  Future<CursorPage<String, Author>> follows(Author author, {required bool following, String? cursor}) async =>
      (items: const <Author>[], nextCursor: null);

  NetworkSearch? get search => null;

  NetworkTrends? get trends => null;

  /// The account of the user that unlocks more of the network, when it is not X.
  NetworkAccount? get account => null;

  /// The chunks that load [subscriptions], which are all of this network. They come from the oldest to the newest, so
  /// that a new one only changes the last chunk.
  List<FeedChunk> chunksOf(List<Subscription> subscriptions, FeedOptions options);

  /// Refreshes the chunks of the network for [host]. By default, all those of a feed at once.
  FeedRefresher refresherFor(FeedRefreshHost host) => DirectRefresher(host);

  /// The page of [profile] on the web.
  String profileUrl(Profile profile);

  /// The page of [post] on the web.
  String postUrl(Post post);

  /// What [link] opens in QuaX. Null when the network does not know it.
  Future<LinkTarget?> resolve(Uri link);
}

import 'package:logging/logging.dart';
import 'package:quax/bluesky/bluesky_account.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/bluesky/bluesky_search.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/network/network_http.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/json.dart';
import 'package:quax/utils/paging.dart';

const blueskySearchMethod = 'app.bsky.feed.searchPostsV2';

/// How many accounts share a search. Bluesky refuses more than about 250 of them.
const maxBlueskyAuthors = 200;

/// How many accounts Bluesky gives at once.
const maxBlueskyProfiles = 25;

/// Reads the public API of Bluesky, which needs no account but for the next pages of a search.
class Bluesky {
  static final _log = Logger('Bluesky');

  // public.api.bsky.app refuses the searches of posts, and is sometimes down when this one answers
  static const _host = 'api.bsky.app';
  static const _pageSize = 30;

  static Future<Json> _get(String method, Map<String, Object?> parameters) async =>
      NetworkHttp.read(await NetworkHttp.get(Uri.https(_host, '/xrpc/$method', setParameters(parameters))));

  static Future<Profile> getProfile(String actor) async =>
      parseBlueskyProfile(await _get('app.bsky.actor.getProfile', {'actor': actor}));

  static Future<List<Author>> getUsers(List<String> ids) async =>
      parseBlueskyAuthors((await _get('app.bsky.actor.getProfiles', {'actors': ids}))['profiles']);

  static Future<String?> resolveHandle(String handle) async =>
      (await _get('com.atproto.identity.resolveHandle', {'handle': handle}))['did'] as String?;

  static Future<List<Author>> searchUsers(String query) async =>
      parseBlueskyAuthors((await _get('app.bsky.actor.searchActors', {'q': query, 'limit': '50'}))['actors']);

  /// A page of a search of posts. Bluesky only gives the first one without an account.
  static Future<Json> _search(Map<String, Object?> parameters, {String? cursor}) async {
    final asked = {...parameters, 'limit': '100', 'cursor': cursor};
    if (blueskyAccount.isConnected) {
      try {
        return await blueskyAccount.get(blueskySearchMethod, setParameters(asked));
      } on BlueskySessionExpired {
        // The first page needs no account
      }
    }
    return cursor == null ? {...await _get(blueskySearchMethod, asked)} : const {};
  }

  static Future<PostPage> searchPosts(String query, SearchTab tab, {String? cursor}) async {
    try {
      return await _pageOf(await _search(blueskySearchParameters(query, tab), cursor: cursor));
    } on HttpException catch (error, stackTrace) {
      // Bluesky refuses a search made of excluded words or dates only
      if (error.statusCode != 400) rethrow;
      Error.throwWithStackTrace(RejectedSearchException(error, _host), stackTrace);
    }
  }

  static Future<PostPage> _pageOf(Json body) async => parseBlueskySearch(
    body,
    hasNextPage: blueskyAccount.isConnected,
    handles: await _handlesOf(repliedAccountsOf(body)),
  );

  static Future<Handles> _handlesOf(Set<String> ids) async {
    try {
      final found = await Future.wait(ids.toList().slices(maxBlueskyProfiles).map(getUsers));
      return {for (final author in found.expand((authors) => authors)) author.id: author.handle};
    } catch (error, stackTrace) {
      // The posts matter more than whom they answer
      _log.warning('Could not find whom the replies answer', error, stackTrace);
      return const {};
    }
  }

  static Future<Json> getTrends() => _get('app.bsky.unspecced.getTrends', {'limit': '25'});

  /// The posts of the feed [uri], which anyone can make on Bluesky.
  static Future<PostPage> getFeed(String uri, {String? cursor}) async =>
      parseBlueskyFeed(await _get('app.bsky.feed.getFeed', {'feed': uri, 'limit': '50', 'cursor': cursor}));

  static Future<CursorPage<String, Author>> getFollows(String actor, {required bool following, String? cursor}) async {
    final body = await _get(following ? 'app.bsky.graph.getFollows' : 'app.bsky.graph.getFollowers', {
      'actor': actor,
      'limit': '50',
      'cursor': cursor,
    });
    return (
      items: parseBlueskyAuthors(body[following ? 'follows' : 'followers']),
      nextCursor: body['cursor'] as String?,
    );
  }

  static Future<PostPage> getPosts(String actor, ProfileTab tab, {String? cursor}) async {
    final filter = switch (tab) {
      ProfileTab.media => 'posts_with_video',
      ProfileTab.photos => 'posts_with_media',
      ProfileTab.postsAndReplies => 'posts_with_replies',
      ProfileTab.posts || ProfileTab.saved => _postsAndThreads,
    };
    final hasPins = tab == ProfileTab.posts || tab == ProfileTab.postsAndReplies;
    return parseBlueskyFeed(await _getAuthorFeed(actor, filter, cursor: cursor, includePins: hasPins));
  }

  static const _postsAndThreads = 'posts_and_author_threads';

  /// The posts of [actor] and their answers to themselves, as Bluesky sends them.
  static Future<Json> getPostsAndThreads(String actor, {String? cursor}) =>
      _getAuthorFeed(actor, _postsAndThreads, cursor: cursor, includePins: true);

  static Future<Json> _getAuthorFeed(
    String actor,
    String filter, {
    String? cursor,
    bool includePins = false,
  }) => _get('app.bsky.feed.getAuthorFeed', {
    'actor': actor,
    'filter': filter,
    'limit': '$_pageSize',
    'includePins': '$includePins',
    'cursor': cursor,
  });

  static Future<PostPage> getThread(String id) async =>
      parseBlueskyThread(await _get('app.bsky.feed.getPostThread', {'uri': id, 'depth': '6', 'parentHeight': '50'}));

  /// Without an account, a search has a single page of 100 posts: the fewer accounts share it, the further it goes back.
  static const _authorsPerSinglePage = 25;

  /// The latest posts of [authors], from the newest to the oldest, without their reposts, which searches leave out.
  static Future<PostPage> searchLatestPosts(List<String> authors, {required bool includeReplies}) async {
    final searches = await Future.wait(
      authors.slices(_authorsPerSinglePage).map((some) => _searchAuthors(some, includeReplies: includeReplies)),
    );
    final replied = searches.expand(repliedAccountsOf).toSet();
    return mergeBlueskySearches(searches, handles: await _handlesOf(replied));
  }

  /// A page of the latest posts of [authors], [maxBlueskyAuthors] at most.
  static Future<PostPage> searchLatestPage(
    List<String> authors, {
    required bool includeReplies,
    String? cursor,
  }) async => _pageOf(await _searchAuthors(authors, includeReplies: includeReplies, cursor: cursor));

  static Future<Json> _searchAuthors(List<String> authors, {required bool includeReplies, String? cursor}) => _search({
    'query': '*',
    'sort': 'recent',
    'authors': authors,
    // Or else the search leaves out the posts older than a month
    'allTime': 'true',
    'excludeReplies': includeReplies ? null : 'true',
  }, cursor: cursor);
}

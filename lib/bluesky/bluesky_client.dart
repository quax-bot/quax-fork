import 'package:quax/bluesky/bluesky_account.dart';
import 'package:quax/network/network_http.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/bluesky/bluesky_replies.dart';
import 'package:quax/bluesky/bluesky_trend.dart';
import 'package:quax/client/client.dart';
import 'package:quax/network/network_json.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

const blueskySearchMethod = 'app.bsky.feed.searchPostsV2';

/// How many accounts share a search. Bluesky refuses more than about 250 of them.
const maxBlueskyAuthors = 200;

/// How many accounts Bluesky gives at once.
const maxBlueskyProfiles = 25;

/// Reads the public API of Bluesky, which needs no account but for the next pages of a search.
class Bluesky {
  // public.api.bsky.app refuses the searches of posts, and is sometimes down when this one answers
  static const _host = 'api.bsky.app';
  static const _pageSize = 30;

  static Future<Json> _get(String method, Map<String, Object?> parameters) async =>
      NetworkHttp.read(await NetworkHttp.get(Uri.https(_host, '/xrpc/$method', setParameters(parameters))));

  static Future<Profile> getProfile(String actor) async =>
      Profile(parseBlueskyUser(await _get('app.bsky.actor.getProfile', {'actor': actor})), const []);

  static Future<List<UserWithExtra>> getUsers(List<String> ids) async =>
      parseBlueskyUsers((await _get('app.bsky.actor.getProfiles', {'actors': ids}))['profiles']);

  static Future<String?> resolveHandle(String handle) async =>
      (await _get('com.atproto.identity.resolveHandle', {'handle': handle}))['did'] as String?;

  static Future<List<UserWithExtra>> searchUsers(String query) async =>
      parseBlueskyUsers((await _get('app.bsky.actor.searchActors', {'q': query, 'limit': '50'}))['actors']);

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

  /// The posts found for [query] in a tab of the search. [product] is the one X uses for the same tab.
  static Future<TweetStatus> searchPosts(String query, {required String product, String? cursor}) async =>
      _pageOf(await _search({
        'query': query,
        'sort': product == 'Latest' ? 'recent' : 'top',
        'allTime': product == 'Latest' ? 'true' : null,
        'hasMedia': product == 'Media' ? 'true' : null,
      }, cursor: cursor));

  static Future<TweetStatus> _pageOf(Json body) =>
      withRepliedAccounts(parseBlueskySearch(body, hasNextPage: blueskyAccount.isConnected));

  static Future<List<BlueskyTrend>> getTrends() async =>
      parseBlueskyTrends(await _get('app.bsky.unspecced.getTrends', {'limit': '25'}));

  /// The posts of the feed [uri], which anyone can make on Bluesky.
  static Future<TweetStatus> getFeed(String uri, {String? cursor}) async =>
      parseBlueskyFeed(await _get('app.bsky.feed.getFeed', {'feed': uri, 'limit': '$_pageSize', 'cursor': cursor}));

  static Future<Follows> getFollows(String actor, String type, {String? cursor}) async {
    final following = type == 'following';
    final body = await _get(following ? 'app.bsky.graph.getFollows' : 'app.bsky.graph.getFollowers', {
      'actor': actor,
      'limit': '50',
      'cursor': cursor,
    });
    return Follows(
      cursorBottom: body['cursor'] as String?,
      cursorTop: null,
      users: parseBlueskyUsers(body[following ? 'follows' : 'followers']),
    );
  }

  /// The posts of a tab of a profile. [type] is the one X uses for the same tab.
  static Future<TweetStatus> getPosts(String actor, String type, {required bool includeReplies, String? cursor}) async {
    final filter = switch (type) {
      'media' => 'posts_with_video',
      'photos' => 'posts_with_media',
      _ => includeReplies ? 'posts_with_replies' : 'posts_and_author_threads',
    };
    final body = await _getAuthorFeed(actor, filter, cursor: cursor, includePins: type == 'profile');
    return parseBlueskyFeed(body);
  }

  static Future<Map<String, dynamic>> _getAuthorFeed(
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

  static Future<TweetStatus> getThread(String id) async =>
      parseBlueskyThread(await _get('app.bsky.feed.getPostThread', {'uri': id, 'depth': '6', 'parentHeight': '50'}));

  /// Without an account, a search has a single page of 100 posts: the fewer accounts share it, the further it goes back.
  static const _authorsPerSinglePage = 25;

  /// The latest posts of [authors], from the newest to the oldest, without their reposts, which searches leave out.
  static Future<TweetStatus> searchLatestPosts(List<String> authors, {required bool includeReplies}) async =>
      withRepliedAccounts(
        mergeBlueskySearches(
          await Future.wait(
            authors.slices(_authorsPerSinglePage).map((some) => _searchAuthors(some, includeReplies: includeReplies)),
          ),
        ),
      );

  /// A page of the latest posts of [authors], [maxBlueskyAuthors] at most.
  static Future<TweetStatus> searchLatestPage(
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

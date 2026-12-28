import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/bluesky/bluesky_trend.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

const blueskySearchMethod = 'app.bsky.feed.searchPostsV2';

/// Reads the public API of Bluesky, which needs no account.
class Bluesky {
  // public.api.bsky.app refuses the searches of posts, and is sometimes down when this one answers
  static const _host = 'api.bsky.app';
  static const _timeout = Duration(seconds: 30);
  static const _pageSize = 30;

  static http.Client client = http.Client();

  static Future<Map<String, dynamic>> _get(String method, Map<String, Object?> parameters) async {
    final query = {
      for (final MapEntry(:key, :value) in parameters.entries) key: ?value,
    };
    final response = await client.get(Uri.https(_host, '/xrpc/$method', query)).timeout(_timeout);
    if (response.statusCode != 200) {
      throw _errorOf(response);
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  static Object _errorOf(http.Response response) {
    if (response.statusCode == 429) {
      final reset = int.tryParse(response.headers['ratelimit-reset'] ?? '');
      return RateLimitedException(reset == null ? null : DateTime.fromMillisecondsSinceEpoch(reset * 1000));
    }
    final isMissing = response.statusCode == 404 || response.body.contains('"NotFound"');
    return isMissing ? NotFoundException() : HttpException(response);
  }

  static Future<Profile> getProfile(String actor) async =>
      Profile(parseBlueskyUser(await _get('app.bsky.actor.getProfile', {'actor': actor})), const []);

  static Future<String?> resolveHandle(String handle) async =>
      (await _get('com.atproto.identity.resolveHandle', {'handle': handle}))['did'] as String?;

  static Future<List<UserWithExtra>> searchUsers(String query) async =>
      parseBlueskyUsers((await _get('app.bsky.actor.searchActors', {'q': query, 'limit': '50'}))['actors']);

  /// The posts found for [query] in a tab of the search. [product] is the one X uses for the same tab.
  ///
  /// Bluesky keeps the next pages for the people logged in, so the only page is as long as it can be.
  static Future<TweetStatus> searchPosts(String query, {required String product, String? cursor}) async {
    final body = await _get(blueskySearchMethod, {
      'query': query,
      'sort': product == 'Latest' ? 'recent' : 'top',
      'allTime': product == 'Latest' ? 'true' : null,
      'hasMedia': product == 'Media' ? 'true' : null,
      'limit': '100',
    });
    return parseBlueskySearch(body);
  }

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

  /// How many accounts share a search. Without an account, Bluesky only gives the first page of a search, 100 posts, so
  /// more accounts mean fewer requests, and posts that go back less far. It refuses more than about 250 of them.
  static const _authorsPerSearch = 25;

  /// The latest posts of [authors], from the newest to the oldest, without their reposts, which searches leave out.
  static Future<TweetStatus> searchLatestPosts(List<String> authors, {required bool includeReplies}) async =>
      mergeBlueskySearches(
        await Future.wait(
          authors.slices(_authorsPerSearch).map((some) => _searchAuthors(some, includeReplies: includeReplies)),
        ),
      );

  static Future<Map<String, dynamic>> _searchAuthors(List<String> authors, {required bool includeReplies}) =>
      _get(blueskySearchMethod, {
        'query': '*',
        'sort': 'recent',
        'authors': authors,
        // Or else the search leaves out the posts older than a month
        'allTime': 'true',
        'excludeReplies': includeReplies ? null : 'true',
        'limit': '100',
      });
}

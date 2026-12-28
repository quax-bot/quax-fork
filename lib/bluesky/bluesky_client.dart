import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/bluesky/bluesky_trend.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/user.dart';

const blueskyFeedPath = '/xrpc/app.bsky.feed.getAuthorFeed';

/// Reads the public API of Bluesky, which needs no account.
class Bluesky {
  static const _host = 'public.api.bsky.app';

  /// The public host refuses the searches of posts.
  static const _searchHost = 'api.bsky.app';
  static const _timeout = Duration(seconds: 30);
  static const _pageSize = 30;

  static http.Client client = http.Client();

  static Future<Map<String, dynamic>> _get(
    String method,
    Map<String, String?> parameters, {
    String host = _host,
  }) async {
    final query = {
      for (final MapEntry(:key, :value) in parameters.entries) key: ?value,
    };
    final response = await client.get(Uri.https(host, '/xrpc/$method', query)).timeout(_timeout);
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
    final body = await _get('app.bsky.feed.searchPostsV2', {
      'query': query,
      'sort': product == 'Latest' ? 'recent' : 'top',
      'hasMedia': product == 'Media' ? 'true' : null,
      'limit': '100',
    }, host: _searchHost);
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

  /// The latest posts of several accounts, merged from the newest to the oldest.
  static Future<TweetStatus> getMergedPosts(
    List<String> actors, {
    required bool includeReplies,
    required bool includeReposts,
    String? cursor,
    int emptyPagesAllowed = 5,
  }) async {
    final filter = includeReplies ? 'posts_with_replies' : 'posts_no_replies';
    final feeds = await Future.wait(actors.map((actor) => _feedOrNothing(actor, filter, cursor)));
    final page = mergeBlueskyFeeds(feeds.nonNulls.toList(), includeReposts: includeReposts);
    // An empty page would end the feed, while older pages may still hold posts
    if (page.chains.isEmpty && page.cursorBottom != null && emptyPagesAllowed > 0) {
      return getMergedPosts(
        actors,
        includeReplies: includeReplies,
        includeReposts: includeReposts,
        cursor: page.cursorBottom,
        emptyPagesAllowed: emptyPagesAllowed - 1,
      );
    }
    return page;
  }

  /// Null for an account that was deleted or suspended, which must not block the others.
  static Future<Map<String, dynamic>?> _feedOrNothing(String actor, String filter, String? cursor) async {
    try {
      return await _getAuthorFeed(actor, filter, cursor: cursor);
    } on HttpException catch (e) {
      if (e.statusCode == 400) return null;
      rethrow;
    } on NotFoundException {
      return null;
    }
  }
}

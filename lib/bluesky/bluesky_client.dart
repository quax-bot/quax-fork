import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/bluesky/bluesky_trend.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

const blueskyFeedPath = '/xrpc/app.bsky.feed.getAuthorFeed';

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
    final body = await _get('app.bsky.feed.searchPostsV2', {
      'query': query,
      'sort': product == 'Latest' ? 'recent' : 'top',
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

  /// The addresses longer than about 10,000 characters are refused.
  static const _actorsPerSearch = 200;

  /// The latest posts of [actors], in one search for up to 200 of them. Null when it finds none.
  ///
  /// The next pages of a search need an account, so the cursor is the one of the feeds of the accounts, a date.
  static Future<TweetStatus?> _searchLatestPosts(List<String> actors, {required bool includeReplies}) async {
    final found = await Future.wait(
      actors.slices(_actorsPerSearch).map(
        (authors) => _get('app.bsky.feed.searchPostsV2', {
          'query': '*',
          'sort': 'recent',
          'authors': authors,
          'excludeReplies': includeReplies ? null : 'true',
          'limit': '100',
        }),
      ),
    );
    final page = mergeBlueskyFeeds(found.map(searchAsBlueskyFeed).toList(), includeReposts: false);
    return page.chains.isEmpty ? null : page;
  }

  /// The latest posts of several accounts, merged from the newest to the oldest.
  ///
  /// The first page takes one search, unless it needs the reposts, which searches leave out. The others take a request
  /// per account.
  static Future<TweetStatus> getMergedPosts(
    List<String> actors, {
    required bool includeReplies,
    required bool includeReposts,
    String? cursor,
    int emptyPagesAllowed = 5,
  }) async {
    if (cursor == null && !includeReposts) {
      final latest = await _searchLatestPosts(actors, includeReplies: includeReplies);
      if (latest != null) return latest;
    }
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

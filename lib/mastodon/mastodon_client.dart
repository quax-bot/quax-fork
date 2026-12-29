import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/network_http.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/utils/json.dart';
import 'package:quax/utils/paging.dart';

/// How many accounts the server gives at once.
const maxMastodonAccounts = 40;

/// Reads the public API of Mastodon, without an account.
class Mastodon {
  static const _pageSize = '20';
  static const _listSize = '40';

  static Future<dynamic> _get(String path, [Map<String, Object?> parameters = const {}]) async =>
      NetworkHttp.readAny(await NetworkHttp.get(Uri.https(mastodonServer, '/api/$path', setParameters(parameters))));

  static Future<Profile> getProfile(AccountRef actor) async => parseMastodonProfile(
    await switch (actor) {
          AccountRef(:final id?) => _get('v1/accounts/${mastodonNumber(id)}'),
          AccountRef(:final handle) => _get('v1/accounts/lookup', {'acct': handle}),
        }
        as Json,
  );

  /// How many posts the accounts [ids] have, [maxMastodonAccounts] at most.
  static Future<Map<String, int>> getPostCounts(List<String> ids) async => {
    for (final account in jsonObjects(await _get('v1/accounts', {'id[]': ids.map(mastodonNumber).toList()})))
      if (account['statuses_count'] case final int count) mastodonAccountId('${account['id']}'): count,
  };

  static Future<List<Author>> searchUsers(String query) async {
    final found = await _get('v2/search', {'q': query, 'type': 'accounts', 'limit': _listSize});
    return parseMastodonAuthors((found as Json)['accounts']);
  }

  static Future<CursorPage<String, Author>> getFollows(String actor, {required bool following, String? cursor}) async {
    final uri = Uri.https(
      mastodonServer,
      '/api/v1/accounts/${mastodonNumber(actor)}/${following ? 'following' : 'followers'}',
      setParameters({'limit': _listSize, 'max_id': cursor}),
    );
    final response = await NetworkHttp.get(uri);
    return (
      items: parseMastodonAuthors(NetworkHttp.readAny(response)),
      nextCursor: _nextPageOf(response.headers['link']),
    );
  }

  static final _nextLink = RegExp(r'[?&]max_id=(\d+)[^>]*>; rel="next"');

  static String? _nextPageOf(String? links) => _nextLink.firstMatch(links ?? '')?.group(1);

  /// A page of the latest posts of [actor], from the newest to the oldest, as the server sends it.
  static Future<Iterable<Json>> getLatestStatuses(
    String actor, {
    required bool includeReplies,
    required bool includeReposts,
    bool onlyMedia = false,
    String? cursor,
  }) async => jsonObjects(
    await _get('v1/accounts/${mastodonNumber(actor)}/statuses', {
      'limit': _pageSize,
      'exclude_replies': '${!includeReplies}',
      'exclude_reblogs': '${!includeReposts}',
      'only_media': '$onlyMedia',
      'max_id': cursor,
    }),
  );

  static Future<PostPage> getPinnedPosts(String actor) async => parseMastodonPage(
    await _get('v1/accounts/${mastodonNumber(actor)}/statuses', {'pinned': 'true'}),
    arePinned: true,
  );

  static Future<PostPage> getThread(String id) async {
    final path = 'v1/statuses/${mastodonNumber(id)}';
    final [status, context] = await Future.wait([_get(path), _get('$path/context')]);
    return parseMastodonThread(status as Json, context as Json);
  }

  /// The latest posts with the hashtag made of the words of [query]: the server only searches the other words for the
  /// people logged in.
  static Future<PostPage> getTagPosts(String query, {required bool onlyMedia, String? cursor}) async {
    final tag = query.replaceAll(RegExp(r'[^\p{L}\p{N}\p{M}_]', unicode: true), '');
    if (tag.isEmpty) return PostPage.empty;
    final path = 'v1/timelines/tag/$tag';
    return parseMastodonPage(await _get(path, {'limit': _pageSize, 'only_media': '$onlyMedia', 'max_id': cursor}));
  }

  static Future<List<Trend>> getTrends() async => [
    for (final tag in jsonObjects(await _get('v1/trends/tags', {'limit': '20'})))
      if (tag['name'] case final String name)
        Trend(
          name: '#$name',
          postCount: int.tryParse('${jsonObjects(tag['history']).firstOrNull?['uses']}'),
          target: TrendSearch('#$name'),
        ),
  ];
}

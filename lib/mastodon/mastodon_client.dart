import 'package:quax/client/client.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/network_http.dart';
import 'package:quax/network/network_json.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/user.dart';

/// How many accounts the server gives at once.
const maxMastodonAccounts = 40;

typedef MastodonTrend = ({String tag, int? postCount});

/// Reads the public API of Mastodon, without an account.
class Mastodon {
  static const _pageSize = '20';
  static const _listSize = '40';

  static Future<dynamic> _get(String path, [Map<String, Object?> parameters = const {}]) async =>
      NetworkHttp.readAny(await NetworkHttp.get(Uri.https(mastodonServer, '/api/$path', setParameters(parameters))));

  static Future<Profile> getProfile(String actor) async {
    final account = actor.contains('@')
        ? await _get('v1/accounts/lookup', {'acct': actor})
        : await _get('v1/accounts/${mastodonNumber(actor)}');
    return Profile(parseMastodonUser(account as Json), const []);
  }

  /// The accounts [ids], [maxMastodonAccounts] at most.
  static Future<List<UserWithExtra>> getUsers(List<String> ids) async =>
      parseMastodonUsers(await _get('v1/accounts', {'id[]': ids.map(mastodonNumber).toList()}));

  static Future<List<UserWithExtra>> searchUsers(String query) async {
    final found = await _get('v2/search', {'q': query, 'type': 'accounts', 'limit': _listSize});
    return parseMastodonUsers((found as Json)['accounts']);
  }

  static Future<Follows> getFollows(String actor, String type, {String? cursor}) async {
    final uri = Uri.https(
      mastodonServer,
      '/api/v1/accounts/${mastodonNumber(actor)}/$type',
      setParameters({'limit': _listSize, 'max_id': cursor}),
    );
    final response = await NetworkHttp.get(uri);
    final users = parseMastodonUsers(NetworkHttp.readAny(response));
    return Follows(cursorBottom: _nextPageOf(response.headers['link']), cursorTop: null, users: users);
  }

  static final _nextLink = RegExp(r'[?&]max_id=(\d+)[^>]*>; rel="next"');

  static String? _nextPageOf(String? links) => _nextLink.firstMatch(links ?? '')?.group(1);

  /// A page of the latest posts of [actor], from the newest to the oldest.
  static Future<TweetStatus> getLatestPosts(
    String actor, {
    required bool includeReplies,
    required bool includeReposts,
    bool onlyMedia = false,
    String? cursor,
  }) async => parseMastodonPage(
    await _get('v1/accounts/${mastodonNumber(actor)}/statuses', {
      'limit': _pageSize,
      'exclude_replies': '${!includeReplies}',
      'exclude_reblogs': '${!includeReposts}',
      'only_media': '$onlyMedia',
      'max_id': cursor,
    }),
  );

  static Future<TweetStatus> getPinnedPosts(String actor) async => parseMastodonPage(
    await _get('v1/accounts/${mastodonNumber(actor)}/statuses', {'pinned': 'true'}),
    arePinned: true,
  );

  static Future<TweetStatus> getThread(String id) async {
    final path = 'v1/statuses/${mastodonNumber(id)}';
    final [status, context] = await Future.wait([_get(path), _get('$path/context')]);
    return parseMastodonThread(status as Json, context as Json);
  }

  /// The latest posts with the hashtag made of the words of [query]: the server only searches the other words for the
  /// people logged in.
  static Future<TweetStatus> getTagPosts(String query, {required bool onlyMedia, String? cursor}) async {
    final tag = query.replaceAll(RegExp(r'[^\p{L}\p{N}\p{M}_]', unicode: true), '');
    if (tag.isEmpty) return TweetStatus(chains: const [], cursorBottom: null, cursorTop: null);
    final path = 'v1/timelines/tag/$tag';
    return parseMastodonPage(await _get(path, {'limit': _pageSize, 'only_media': '$onlyMedia', 'max_id': cursor}));
  }

  static Future<List<MastodonTrend>> getTrends() async => [
    for (final tag in jsonObjects(await _get('v1/trends/tags', {'limit': '20'})))
      if (tag['name'] case final String name)
        (tag: name, postCount: int.tryParse('${jsonObjects(tag['history']).firstOrNull?['uses']}')),
  ];
}

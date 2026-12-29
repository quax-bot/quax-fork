import 'dart:async';

import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/request_slots.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/utils/iterables.dart';

/// The latest posts of the accounts of the feeds. Mastodon has no search by account, so each one takes a request: this
/// first asks how many posts they have, 40 accounts at a time, and loads again only those who posted since.
class MastodonLatestPosts {
  /// The last page of each account, with how many posts it had then.
  static final _known = <String, ({int? count, PostPage page})>{};
  // A feed can hold hundreds of accounts
  static final _slots = RequestSlots(12);
  static Set<String> _asked = {};
  static Future<Map<String, int>>? _counts;

  static Future<PostPage> load(String id, {required bool includeReplies, required bool includeReposts}) async {
    final key = '$id:$includeReplies:$includeReposts';
    if (_known[key] case (:final int count, :final page) when (await _countsWith(id))[id] == count) return page;
    final statuses = await _slots.run(
      () => Mastodon.getLatestStatuses(
        id,
        includeReplies: includeReplies,
        includeReposts: includeReposts,
        forFeed: true,
      ),
    );
    final page = parseMastodonPage(statuses.toList());
    _known[key] = (count: statuses.firstOrNull?['account']?['statuses_count'] as int?, page: page);
    return page;
  }

  static void forget() => _known.clear();

  /// The accounts asked for in the same moment share the requests.
  static Future<Map<String, int>> _countsWith(String id) {
    _asked.add(id);
    return _counts ??= Future.microtask(() {
      final ids = _asked.toList();
      _asked = {};
      _counts = null;
      return _askCounts(ids);
    });
  }

  static Future<Map<String, int>> _askCounts(List<String> ids) async {
    final counts = await Future.wait(ids.slices(maxMastodonAccounts).map(Mastodon.getPostCounts));
    return {for (final some in counts) ...some};
  }
}

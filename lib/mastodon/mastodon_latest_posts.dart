import 'dart:async';

import 'package:quax/client/client.dart';
import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/network/request_slots.dart';
import 'package:quax/utils/iterables.dart';

/// The latest posts of the accounts of the feeds. Mastodon has no search by account, so each one takes a request: this
/// first asks how many posts they have, 40 accounts at a time, and loads again only those who posted since.
class MastodonLatestPosts {
  static final _known = <String, TweetStatus>{};
  // A feed can hold hundreds of accounts
  static final _slots = RequestSlots(12);
  static Set<String> _asked = {};
  static Future<Map<String, int>>? _counts;

  static Future<TweetStatus> load(String id, {required bool includeReplies, required bool includeReposts}) async {
    final key = '$id:$includeReplies:$includeReposts';
    final known = _known[key];
    if (known != null) {
      final count = (await _countOf(id))[id];
      if (count != null && count == _countAt(known)) return known;
    }
    return _known[key] = await _slots.run(
      () => Mastodon.getLatestPosts(id, includeReplies: includeReplies, includeReposts: includeReposts),
    );
  }

  static void forget() => _known.clear();

  /// How many posts the account had when [page] was loaded.
  static int? _countAt(TweetStatus page) => page.chains.firstOrNull?.tweets.first.user?.statusesCount;

  /// The accounts asked for in the same moment share the requests.
  static Future<Map<String, int>> _countOf(String id) {
    _asked.add(id);
    return _counts ??= Future.microtask(() {
      final ids = _asked.toList();
      _asked = {};
      _counts = null;
      return _askCounts(ids);
    });
  }

  static Future<Map<String, int>> _askCounts(List<String> ids) async {
    final users = await Future.wait(ids.slices(maxMastodonAccounts).map(Mastodon.getUsers));
    return {
      for (final user in users.expand((some) => some))
        if ((user.idStr, user.statusesCount) case (final String id, final int count)) id: count,
    };
  }
}

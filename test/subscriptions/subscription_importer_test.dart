import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:pref/pref.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/feed_source.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';
import 'package:quax/subscriptions/subscription_importer.dart';
import 'package:quax/subscriptions/users_model.dart';

import '../client/fresh_accounts.dart';
import '../fixtures.dart';
import '../group/open_feed.dart';
import '../helpers/regulated_fetch.dart';
import 'fixtures.dart' show follow;
import 'followed_accounts_client.dart';

/// Answers the first page only.
class _LimitedClient extends FollowedAccountsClient {
  _LimitedClient() : super(pageCount: 3);

  @override
  Future<Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) {
    if (pageRequests.isNotEmpty) throw Exception('rate limited');
    return super.get(uri, headers: headers, timeout: timeout);
  }
}

/// The refresh of the feeds as the app wires it, against an X that answers posts to every search.
Future<BackgroundRefreshModel> _startRefresh(FeedCache cache) async {
  final posts = jsonEncode(fixture('SearchTimeline', 'flutter-or-dart-from-flutterdev', unstable: true).body);
  final x = ScriptedX(answer: (_, _) => xResponse(200, body: posts));
  final purges = FeedChunksChanged.changes.listen((_) => cache.purgeOrphans());
  await cache.purgeOrphans();
  final refresh = BackgroundRefreshModel(
    cache: cache,
    fetch: x.fetch,
    accounts: () => x.accounts,
    accountsChanged: const Stream.empty(),
    feeds: () async => readFeedChunks(await Repository.readOnly()),
    shownFeed: ShownFeedId(),
    onAuthors: (_) {},
    random: Random(1),
  );
  await refresh.start(null);
  addTearDown(() async {
    await purges.cancel();
    await refresh.destroy();
  });
  return refresh;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('import()', () {
    useFreshDatabase();
    useFreshAccounts();

    test('Should read the profile once, however many pages the import takes', () async {
      final x = FollowedAccountsClient(pageCount: 3);
      Twitter.client = x;
      final groups = GroupsModel();
      final subscriptions = SubscriptionsModel(PrefServiceCache(defaults: subscriptionPrefDefaults), groups);
      final model = SubscriptionImportModel(SubscriptionImporter(ImportDataModel(), subscriptions));

      await model.prepare('quax_tests');

      expect(model.error, isNull, reason: 'The import should go through');
      expect(subscriptions.state.length, x.followed, reason: 'The accounts of every page should be imported');
      expect(x.pageRequests, List.filled(3, '2095909295913103360'),
          reason: 'Each page should be asked once, for the account the user typed');
      expect(x.profileRequests, 1, reason: 'The id of the account does not change from one page to the next');
    });

    test('Should leave an account already followed as the user set it', () async {
      Twitter.client = FollowedAccountsClient(pageCount: 1);
      final hidden = UserSubscription(
        id: '1',
        screenName: 'followed_1',
        name: 'Followed 1',
        profileImageUrlHttps: null,
        verified: false,
        createdAt: DateTime(2024),
        inFeed: false,
      );
      await follow([hidden]);
      final groups = GroupsModel();
      final subscriptions = SubscriptionsModel(PrefServiceCache(defaults: subscriptionPrefDefaults), groups);
      await subscriptions.reloadSubscriptions();

      await SubscriptionImporter(ImportDataModel(), subscriptions).import('42', 2).drain<void>();

      expect(subscriptions.state, hasLength(2), reason: 'The other account should be imported');
      final kept = subscriptions.state.singleWhere((s) => s.id == '1');
      expect((kept.inFeed, kept.createdAt), (false, DateTime(2024)),
          reason: 'The import should neither show it in the main feed again nor make it look newly followed');
    });

    test('Should let a feed opened during the import refresh', () async {
      Twitter.client = FollowedAccountsClient(pageCount: 3);
      final cache = FeedCache(Repository.writable);
      final refresh = await _startRefresh(cache);
      final groups = GroupsModel();
      final subscriptions = SubscriptionsModel(PrefServiceCache(defaults: subscriptionPrefDefaults), groups);

      await for (final imported in SubscriptionImporter(ImportDataModel(), subscriptions).import('42', 10)) {
        final feed = await readSubscriptionGroup(await Repository.readOnly(), followingFeedId);
        final hashes = feedChunksOf(feed).map((chunk) => chunk.hash).toSet();

        expect(await refresh.refreshFeed(hashes), isTrue,
            reason: 'With $imported accounts imported so far, a pull should search their posts');
        expect(await cache.cachedPagesByChunk(hashes), isNotEmpty,
            reason: 'With $imported accounts imported so far, the feed should show the posts X answered');
      }
    });

    test('Should show the accounts imported before X stopped the import', () async {
      Twitter.client = _LimitedClient();
      final groups = GroupsModel();
      final subscriptions = SubscriptionsModel(PrefServiceCache(defaults: subscriptionPrefDefaults), groups);

      await expectLater(
        SubscriptionImporter(ImportDataModel(), subscriptions).import('42', 10).drain<void>(),
        throwsException,
        reason: 'The user should know that the import stopped',
      );

      expect(subscriptions.state, hasLength(2), reason: 'The accounts of the first page are followed already');
    });
  });

  group('subscriptionLimit()', () {
    test('Should round the limit down to the ten', () {
      expect(subscriptionLimit(1) % 10, 0, reason: 'A round number reads as the guideline it is');
      expect(subscriptionLimit(1), lessThanOrEqualTo(maxSubscriptionsPerAccount),
          reason: 'Rounding up would offer to import more than X lets the feeds load');
      expect(maxSubscriptionsPerAccount - subscriptionLimit(1), lessThan(10),
          reason: 'Only the units should be dropped, not a whole ten');
    });

    test('Should grow with the number of accounts', () {
      expect(subscriptionLimit(3), (maxSubscriptionsPerAccount * 3) ~/ 10 * 10,
          reason: 'Each account brings its own quota, so the limit is the quotas together, then rounded');
    });

    test('Should count as one account when there is none', () {
      expect(subscriptionLimit(0), subscriptionLimit(1),
          reason: 'Requests without an account still have a quota, so the limit should not drop to 0');
    });
  });
}

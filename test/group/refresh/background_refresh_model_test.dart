import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/user.dart';

import '../../fixtures.dart';
import '../../helpers/recording_feed_cache.dart';
import '../../helpers/regulated_fetch.dart';
import '../../subscriptions/fixtures.dart';

final _posts = jsonEncode(fixture('SearchTimeline', 'flutter-or-dart-from-flutterdev', unstable: true).body);

FeedChunk _chunkOf(String name) => SharedSearchFeedChunk([account(name)], includeReplies: true, includeRetweets: true);

final _a = _chunkOf('a');
final _b = _chunkOf('b');

/// The background refresh of [feeds], against a scripted X.
class _Loop {
  final ScriptedX x;
  final RecordingFeedCache cache;
  final ShownFeedId shown = ShownFeedId()..showHomePage('feed');
  final List<UserWithExtra> authors = [];
  Map<String, List<FeedChunk>> feeds;
  // Set to answer the reads of the feeds by hand
  Future<Map<String, List<FeedChunk>>> Function()? readFeeds;
  late final BackgroundRefreshModel model = BackgroundRefreshModel(
    cache: cache,
    fetch: x.fetch,
    accounts: () => x.accounts,
    feeds: () => readFeeds?.call() ?? Future.value(feeds),
    shownFeed: shown,
    tabFeeds: () => {followingFeedId},
    onAuthors: authors.addAll,
    random: Random(1),
  );

  _Loop(this.x, this.cache, this.feeds);

  List<String> get askedChunks => x.sent.map((request) => request.uri.queryParameters['variables']!).map((variables) {
    final query = jsonDecode(variables)['rawQuery'] as String;
    return [_a, _b].firstWhere((chunk) => (chunk as SearchFeedChunk).query == query).hash;
  }).toList();
}

_Loop _startLoop(
  FakeAsync async, {
  XAnswer? answer,
  Map<String, List<FeedChunk>>? feeds,
  Map<String, RefreshTimes> times = const {},
  AppLifecycleState? state = AppLifecycleState.resumed,
  List<Account>? accounts,
}) {
  final loop = _Loop(
    ScriptedX(
      accounts: accounts,
      answer: answer ?? (_, _) => xResponse(200, body: _posts),
      random: Random(2),
    ),
    RecordingFeedCache(times: times),
    feeds ??
        {
          followingFeedId: [_a, _b],
        },
  );
  loop.model.start(state);
  addTearDown(loop.model.stop);
  async.flushMicrotasks();
  return loop;
}

RefreshTimes _refreshedAgo(Duration ago) {
  final at = clock.now().subtract(ago);
  return (refreshedAt: at, attemptedAt: at);
}

Duration _gap(_Loop loop, int first, int second) => loop.x.sent[second].at.difference(loop.x.sent[first].at);

void main() {
  group('F10 to F12: the refresh runs while the app is on screen', () {
    test('Should start from a cold start once the app shows', () {
      fakeAsync((async) {
        final loop = _startLoop(async, state: null);
        async.elapse(const Duration(minutes: 1));
        expect(loop.x.sent, isEmpty, reason: 'Android starts the app before it shows');

        loop.model.lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 1));

        expect(loop.x.sent, isNotEmpty, reason: 'The refresh starts as soon as the app shows');
      });
    });

    test('Should run while the app shows without the focus', () {
      fakeAsync((async) {
        final loop = _startLoop(async, state: AppLifecycleState.inactive);
        async.elapse(const Duration(seconds: 1));

        expect(loop.x.sent, isNotEmpty, reason: 'F10: a notification shade pulled down still shows the app');
      });
    });

    test('Should stop as soon as the app goes to the background', () {
      fakeAsync((async) {
        final loop = _startLoop(async);
        async.elapse(const Duration(seconds: 1));
        final sent = loop.x.sent.length;

        loop.model.lifecycleChanged(AppLifecycleState.paused);
        async.elapse(const Duration(minutes: 10));

        expect(loop.x.sent, hasLength(sent), reason: 'F11: nothing is sent while the app is in the background');
      });
    });

    test('Should catch up the chunks that became late while the app was in the background', () {
      fakeAsync((async) {
        final fresh = _refreshedAgo(Duration.zero);
        final loop = _startLoop(async, times: {_a.hash: fresh, _b.hash: fresh});
        loop.model.lifecycleChanged(AppLifecycleState.paused);
        async.elapse(const Duration(minutes: 20));
        expect(loop.x.sent, isEmpty, reason: 'Nothing is sent in the background');

        loop.model.lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 15));

        expect(loop.askedChunks.toSet(), {
          _a.hash,
          _b.hash,
        }, reason: 'F12: the chunks late on return are asked at once, not at the normal rhythm');
      });
    });

    test('Should stop when told, and still store the answer on its way', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          answer: (_, _) => Future.delayed(const Duration(seconds: 5), () => xResponse(200, body: _posts)),
        );
        async.elapse(const Duration(seconds: 1));

        loop.model.stop();
        loop.model
          ..lifecycleChanged(AppLifecycleState.paused)
          ..lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(minutes: 5));

        expect(loop.x.sent, hasLength(1), reason: 'A stopped refresh sends nothing more');
        expect(loop.cache.firstPages, hasLength(1), reason: 'The answer of X is stored even after the stop');
      });
    });
  });

  group('F9: an account sends one request of the refresh at a time', () {
    test('Should not send a second request while X has not answered the first, even after its timeout', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          answer: (_, _) => Future.delayed(const Duration(seconds: 60), () => xResponse(200, body: _posts)),
        );
        async.elapse(const Duration(seconds: 45));

        expect(loop.x.sent, hasLength(1), reason: 'The request that timed out is still on its way to X');
        expect(loop.cache.failedAttempts.map((attempt) => attempt.hash), [
          loop.askedChunks.first,
        ], reason: 'F20: a timeout counts as a failed attempt');

        async.elapse(const Duration(seconds: 30));

        expect(loop.x.sent, hasLength(2), reason: 'The next request leaves once X answered the first');
        expect(loop.cache.firstPages, isEmpty, reason: 'An answer that came after the timeout is not stored');
      });
    });
  });

  group('What an answer of X leaves', () {
    test('F69 Should store the posts, note the refresh and refresh the subscriptions of their authors', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.firstPages.single.page.chains, isNotEmpty, reason: 'The posts go to the cache of the chunk');
        expect(loop.cache.refreshed.map((refresh) => refresh.hash), [_a.hash], reason: 'X answered the chunk');
        expect(loop.authors, isNotEmpty, reason: 'The names and pictures of the subscriptions follow their posts');
        expect(loop.cache.refreshed.single.hasUnrelatedPosts, isTrue,
            reason: 'F68: the chunk searches the account a, and X answered posts of other accounts');
      });
    });

    test('F19 Should note a refresh when X answers without posts', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(200),
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.refreshed.map((refresh) => refresh.hash), [
          _a.hash,
        ], reason: 'An answer without posts counts as a refresh');
        expect(loop.cache.failedAttempts, isEmpty, reason: 'X did answer');
      });
    });

    test('F20 Should note a failed attempt when X answers an error, and ask the other chunks first', () {
      fakeAsync((async) {
        final loop = _startLoop(async, answer: (_, _) => xResponse(500));
        async.elapse(const Duration(seconds: 15));

        expect(
          loop.cache.failedAttempts.first.hash,
          loop.askedChunks.first,
          reason: 'The chunk X failed to answer is noted as tried',
        );
        expect(
          loop.askedChunks.take(2).toSet(),
          hasLength(2),
          reason: 'A chunk in error is not asked again before the others',
        );
      });
    });

    test('F20 Should note nothing when the request cannot leave, and go on at the normal rhythm', () {
      fakeAsync((async) {
        var offline = true;
        final loop = _startLoop(
          async,
          answer: (_, _) => offline ? throw const SocketException('No network') : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        offline = false;
        async.elapse(const Duration(minutes: 2));

        expect(loop.cache.failedAttempts, isEmpty, reason: 'A request that never reached X is not an attempt');
        expect(
          _gap(loop, 0, 1),
          greaterThanOrEqualTo(normalRhythmFloor),
          reason: 'Without network, the refresh stops catching up until X answers again',
        );
        expect(
          _gap(loop, 1, 2),
          lessThan(normalRhythmFloor),
          reason: 'Once X answered again, the late chunk is caught up at the pace of the regulator',
        );
      });
    });

    test('F32 Should note nothing on a 429', () {
      fakeAsync((async) {
        final loop = _startLoop(async, answer: (_, _) => xResponse(429));
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.failedAttempts, isEmpty, reason: 'The refresh just waits for the end of the window');
        expect(loop.cache.refreshed, isEmpty, reason: 'X did not answer the chunk');
      });
    });

    test('F20 Should note a failed attempt when X answers an error without posts', () {
      fakeAsync((async) {
        final errors = jsonEncode({
          'data': {
            'search_by_raw_query': {
              'search_timeline': {
                'timeline': {'instructions': []},
              },
            },
          },
          'errors': [
            {'message': 'Something went wrong'},
          ],
        });
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(200, body: errors),
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.failedAttempts.map((attempt) => attempt.hash), [
          _a.hash,
        ], reason: 'X listed an error instead of the posts');
        expect(loop.cache.refreshed, isEmpty, reason: 'The chunk was not refreshed');
      });
    });

    test('Should still note the answer of a chunk dropped from the feeds while it was asked', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => Future.delayed(const Duration(seconds: 5), () => xResponse(200, body: _posts)),
        );
        async.elapse(const Duration(seconds: 1));

        loop.feeds = {
          followingFeedId: [_b],
        };
        FeedChunksChanged.emit();
        async.elapse(const Duration(seconds: 5));

        expect(
          loop.cache.refreshed.map((refresh) => refresh.hash),
          contains(_a.hash),
          reason: 'The cache itself drops what no feed is made of anymore',
        );
      });
    });

    test('Should write nothing for an account deleted before X answered, and go on catching up', () {
      fakeAsync((async) {
        final alice = testAccount('alice');
        final loop = _startLoop(
          async,
          accounts: [alice, testAccount('bob')],
          answer: (_, account) => account?.id == alice.id
              ? Future.delayed(const Duration(seconds: 5), () => xResponse(200, body: _posts))
              : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        loop.x.accounts = [testAccount('bob')];
        async.elapse(const Duration(seconds: 15));

        expect(loop.cache.firstPages, hasLength(2), reason: 'Only the answers of bob are stored');
        expect(loop.cache.failedAttempts, isEmpty, reason: 'The answer of a deleted account is not a failure');
        expect(loop.x.sent.last.account, 'bob', reason: 'Bob takes the chunk alice was asking');
        expect(_gap(loop, 0, 1), Duration.zero, reason: 'F9: each account sends its own request, together');
        expect(
          _gap(loop, 0, 2),
          lessThan(normalRhythmFloor),
          reason: 'A deleted account does not stop the catch-up, as a request that never left would',
        );
      });
    });
  });

  group('The account of a planned request is checked again when its turn comes', () {
    Uri search() => Uri.https('x.com', searchTimelinePath);

    test('Should send nothing with an account X refused meanwhile', () {
      fakeAsync((async) {
        var refused = false;
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => refused ? xResponse(403) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 10));
        refused = true;
        loop.x.fetch.get(search());
        async.elapse(const Duration(minutes: 5));

        expect(loop.x.sent, hasLength(2), reason: 'F61: once X refused the account, the refresh no longer uses it');
      });
    });

    test('Should send nothing with an account left with the credits kept for the user', () {
      fakeAsync((async) {
        var credits = 50;
        final windowEnd = clock.now().add(const Duration(minutes: 15));
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) =>
              xResponse(200, body: _posts, remaining: credits, resetIn: windowEnd.difference(clock.now())),
        );
        async.elapse(const Duration(seconds: 10));
        credits = 10;
        loop.x.fetch.get(search());
        async.elapse(const Duration(minutes: 5));

        expect(loop.x.sent, hasLength(2), reason: 'F29: the last 10 credits of a window are left to the user');
      });
    });
  });

  group('The chunks of the feeds', () {
    test('Should keep the chunks of the latest reload when an older one ends last', () {
      fakeAsync((async) {
        final loop = _startLoop(async, feeds: {followingFeedId: []});
        final older = Completer<Map<String, List<FeedChunk>>>();
        final newer = Completer<Map<String, List<FeedChunk>>>();
        final reads = [older, newer];
        loop.readFeeds = () => reads.removeAt(0).future;

        FeedChunksChanged.emit();
        async.flushMicrotasks();
        FeedChunksChanged.emit();
        async.flushMicrotasks();
        newer.complete({
          followingFeedId: [_b],
        });
        async.flushMicrotasks();
        older.complete({
          followingFeedId: [_a],
        });
        async.elapse(const Duration(minutes: 1));

        expect(loop.askedChunks.toSet(), {_b.hash}, reason: 'An older reload does not bring back older chunks');
      });
    });
  });

  group('F8: a request of the user goes first', () {
    test('Should leave after a request of the user reserved while it waited', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
        );
        async.elapse(const Duration(seconds: 28));
        expect(loop.x.sent, hasLength(1), reason: 'The next request of the refresh waits for the normal rhythm');

        loop.x.fetch.get(Uri.https('x.com', '/i/api/graphql/q/SearchTimeline'));
        async.elapse(const Duration(seconds: 30));

        expect(
          _gap(loop, 1, 2),
          greaterThanOrEqualTo(const Duration(seconds: 2)),
          reason: 'The request of the user pushed the refresh back, as two searches of an account are spaced',
        );
      });
    });
  });

  group('F23: a feed that shows or changes is caught up', () {
    test('Should catch up a group when it opens', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
            'group': [_b],
          },
          times: {_b.hash: _refreshedAgo(const Duration(minutes: 20))},
        );
        async.elapse(const Duration(seconds: 1));
        expect(loop.askedChunks, [_a.hash], reason: 'The shown feed was never loaded, so it goes first');

        loop.shown.openGroup('group');
        async.elapse(const Duration(seconds: 12));

        expect(loop.askedChunks, [
          _a.hash,
          _b.hash,
        ], reason: 'The late group opened is asked at once, not 29 s after the last request');
      });
    });

    test('Should catch up a chunk added to the shown feed', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
        );
        async.elapse(const Duration(seconds: 1));

        loop.feeds = {
          followingFeedId: [_a, _b],
        };
        FeedChunksChanged.emit();
        async.elapse(const Duration(seconds: 12));

        expect(loop.askedChunks, [
          _a.hash,
          _b.hash,
        ], reason: 'A subscription just added loads at once, not 29 s after the last request');
      });
    });
  });

  group('F25: a catch-up goes on while its budget lasts', () {
    test('Should send 15 catch-up requests of an account, then go on at the normal rhythm', () {
      fakeAsync((async) {
        final loop = _startLoop(async, feeds: {followingFeedId: List.generate(17, (i) => _chunkOf('c$i'))});
        async.elapse(const Duration(minutes: 5));

        final gaps = List.generate(16, (i) => _gap(loop, i, i + 1));
        expect(
          gaps.take(14),
          everyElement(lessThan(normalRhythmFloor)),
          reason: 'The first 15 requests catch up at the pace of the regulator',
        );
        expect(
          gaps[14],
          greaterThanOrEqualTo(normalRhythmFloor),
          reason: 'Past 15 catch-up requests in the window, the refresh goes back to the normal rhythm',
        );
      });
    });
  });

  test('Should make each chunk shared by several feeds one chunk to refresh', () {
    final chunks = refreshChunksOf({
      followingFeedId: [_a, _b],
      'group': [_a],
    });

    expect(
      {for (final chunk in chunks) chunk.hash: chunk.feeds},
      {
        _a.hash: {followingFeedId, 'group'},
        _b.hash: {followingFeedId},
      },
      reason: 'A chunk is asked once for all the feeds made of it',
    );
  });
}

import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_feed_chunk.dart';
import 'package:quax/client/refresh/x_feed_refresher.dart';
import 'package:quax/client/x_feed_chunk.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/refresh/direct_refresher.dart';

import '../helpers/recording_feed_cache.dart';
import '../helpers/refreshers.dart';
import '../helpers/regulated_fetch.dart';
import '../subscriptions/fixtures.dart';
import 'bluesky_fixtures.dart';

final _bluesky = BlueskyFeedChunk([account('bob')], includeReplies: true);
final _fromX = SharedSearchFeedChunk([account('alice')], (includeReplies: true, includeReposts: true));

typedef _Opened = ({BackgroundRefreshModel model, ScriptedX x, RecordingFeedCache cache, List<Uri> sent});

/// Opens a feed made of [chunks], where Bluesky answers unless it is [down].
_Opened _open(FakeAsync async, List<FeedChunk> chunks, {List<Account>? accounts, bool down = false}) {
  final sent = answerAsBluesky(down ? {} : {'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts')}, failure: 500);
  final x = ScriptedX(accounts: accounts, answer: (_, _) => xResponse(500), random: Random(2));
  final cache = RecordingFeedCache();
  final model = BackgroundRefreshModel(
    cache: cache,
    feeds: () async => {followingFeedId: chunks},
    shownFeed: ShownFeedId()..showHomePage('feed'),
    onAuthors: (_) {},
    clock: clock.now,
    refresherOf: refreshersOn(x),
  );
  addTearDown(model.destroy);
  model.start(AppLifecycleState.resumed);
  async.elapse(const Duration(seconds: 1));
  return (model: model, x: x, cache: cache, sent: sent);
}

void main() {
  test('Should load the Bluesky accounts of a feed without any X account', () => fakeAsync((async) {
    final feed = _open(async, [_bluesky], accounts: []);

    expect(feed.sent.searches, hasLength(1), reason: 'Bluesky needs no account');
    expect(feed.x.sent, isEmpty, reason: 'X has nothing to answer in this feed');
    expect(feed.model.state.toLoad, isEmpty, reason: 'The posts are there, so the skeleton should go');
    expect(feed.model.state.missingAccount, isNull, reason: 'No account of X is needed');
  }));

  test('Should load Bluesky again on a pull, even when X fails', () => fakeAsync((async) {
    final feed = _open(async, [_fromX, _bluesky]);

    bool? answered;
    feed.model.refreshFeed({_fromX.hash, _bluesky.hash}).then((value) => answered = value);
    async.elapse(const Duration(minutes: 1));

    expect(feed.sent.searches, hasLength(2), reason: 'The feed loads when it opens, then on the pull');
    expect(answered, isTrue, reason: 'The posts of Bluesky should show, whatever X answers');
  }));

  test('Should never send Bluesky in the loop that spares the X accounts', () => fakeAsync((async) {
    final feed = _open(async, [_fromX, _bluesky]);

    for (var i = 0; i < 6; i++) {
      feed.model.userActive();
      async.elapse(const Duration(seconds: 30));
    }

    expect(feed.sent.searches, hasLength(1), reason: 'Bluesky only loads with the feed or on a pull');
    expect(feed.x.sent.every((request) => request.uri.host.contains('x.com')), isTrue,
        reason: 'An X account should never be sent to Bluesky');
  }));

  test('Should refresh each network its own way', () {
    final host = BackgroundRefreshModel(
      cache: RecordingFeedCache(),
      feeds: () async => const {},
      shownFeed: ShownFeedId(),
      onAuthors: (_) {},
    );

    expect(
      {for (final network in networks) network.key: network.refresherFor(host).runtimeType},
      {'x': XFeedRefresher, 'bluesky': DirectRefresher, 'mastodon': DirectRefresher},
      reason: 'Only X suspends the accounts that ask too often',
    );
    expect(host.needsAccount([_bluesky]), isFalse, reason: 'The errors of the X accounts do not matter to Bluesky');
    expect(host.needsAccount([_bluesky, _fromX]), isTrue, reason: 'An account of X loads a part of this feed');
  });

  test('Should tell when Bluesky fails, and load again on a retry', () => fakeAsync((async) {
    final feed = _open(async, [_bluesky], accounts: [], down: true);

    final failure = feed.model.state.chunkErrors[_bluesky.hash];
    expect(failure, isNotNull, reason: 'The error card of the feed reads it there');

    final retried = answerAsBluesky({'app.bsky.feed.searchPostsV2': blueskyFixture('search_posts')});
    feed.model.retry(failure!);
    async.elapse(const Duration(seconds: 1));

    expect(retried.searches, hasLength(1), reason: 'The button of the card sends the request again');
    expect(feed.model.state.chunkErrors, isEmpty, reason: 'The card goes once Bluesky answered');
  }));
}

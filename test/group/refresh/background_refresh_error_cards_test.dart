import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/refresh/background_refresh_error_cards.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/ui/errors.dart';

import '../../helpers/recording_feed_cache.dart';
import '../../helpers/regulated_fetch.dart';
import '../../subscriptions/fixtures.dart';
import '../../ui/pump_app.dart';

final _list = ListFeedChunk(followedList('Dart news'), includeReplies: true, includeRetweets: true);

RefreshFailure _failure(Object error, {String account = 'alice', String? hash}) =>
    (error: error, hash: hash ?? _list.hash, account: account, endpoint: searchTimelinePath, sent: 1);

Future<void> _pump(WidgetTester tester, BackgroundRefreshState state) {
  final refresh = BackgroundRefreshModel(
    cache: RecordingFeedCache(),
    fetch: ScriptedX().fetch,
    accounts: () => const [],
    accountsChanged: const Stream.empty(),
    feeds: () async => const {},
    shownFeed: ShownFeedId(),
    tabFeeds: () => const {},
    onAuthors: (_) {},
    random: Random(1),
  )..update(state);
  return pumpInApp(
    tester,
    Provider<BackgroundRefreshModel?>.value(
      value: refresh,
      child: BackgroundRefreshErrorCards(chunks: [_list]),
    ),
  );
}

void main() {
  group('F55, F56: the cards of the errors of the refresh', () {
    testWidgets('Should name the account that failed, with its last successful refresh', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {
            'alice': _failure(const SocketException('No network')),
            'bob': _failure(TimeoutException('X took too long'), account: 'bob'),
          },
          lastSuccess: {'alice': DateTime.now().subtract(const Duration(minutes: 5))},
        ),
      );

      expect(find.byType(ErrorCard), findsNWidgets(2), reason: 'F56: the accounts failed differently, one card each');
      expect(find.textContaining('@alice'), findsOneWidget, reason: 'The card names the account');
      expect(
        find.textContaining('Last successful refresh'),
        findsOneWidget,
        reason: 'The card of alice tells when the feeds last refreshed with it',
      );
    });

    testWidgets('Should show one card without name when every account failed the same way', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {
            'alice': _failure(const SocketException('No network')),
            'bob': _failure(const SocketException('No network'), account: 'bob'),
          },
        ),
      );

      expect(find.byType(ErrorCard), findsOneWidget, reason: 'F56: one card is enough for the same error');
      expect(find.textContaining('alice'), findsNothing, reason: 'It names no account');
    });

    testWidgets('Should show a card per account when their HTTP errors differ', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {
            'alice': _failure(HttpException(xResponse(503))),
            'bob': _failure(HttpException(xResponse(500)), account: 'bob'),
          },
        ),
      );

      expect(find.byType(ErrorCard), findsNWidgets(2), reason: 'F56: a 503 and a 500 are not the same error');
      expect(find.textContaining('@bob'), findsOneWidget, reason: 'Each card names its account');
    });

    testWidgets('Should name the subscription of a chunk that failed', (tester) async {
      await _pump(tester, BackgroundRefreshState(chunkErrors: {_list.hash: _failure(NotFoundException())}));

      expect(find.textContaining('Dart news'), findsOneWidget, reason: 'The card says which subscription failed');
    });

    testWidgets('F58 Should not offer Retry while its request is on its way', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {'alice': _failure(const SocketException('No network'))},
          retrying: {_list.hash},
        ),
      );

      expect(find.text('Retry'), findsNothing, reason: 'The request is being sent again');
    });

    testWidgets('Should name a single account in error', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(accountErrors: {'alice': _failure(const SocketException('No network'))}),
      );

      expect(find.textContaining('@alice'), findsOneWidget, reason: 'A single account in error keeps its name');
    });

    testWidgets('F58 Should offer Retry, which sends the request again', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(accountErrors: {'alice': _failure(const SocketException('No network'))}),
      );

      expect(find.text('Retry'), findsOneWidget, reason: 'The request can be sent again');
    });
  });
}

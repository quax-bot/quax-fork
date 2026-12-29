import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_account.dart';
import 'package:quax/bluesky/bluesky_account_row.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_feed_chunk.dart';
import 'package:quax/group/feed_chunks.dart';
import 'package:quax/network/network_http.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/bluesky/bluesky_server.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/group_icon.dart';

import '../ui/pump_app.dart';
import 'bluesky_fixtures.dart';

const _appPassword = 'abcd-efgh-ijkl-mnop';
const _ownServer = 'https://pds.example.com';

/// Plays the server of an account and Bluesky. Only the tokens of the last login or refresh are good.
class _Server {
  final List<Request> sent = [];
  int _tokens = 0;
  bool refusesRefresh = false;

  _Server() {
    NetworkHttp.client = MockClient((request) async {
      sent.add(request);
      return _answer(request);
    });
  }

  void expireAccessToken() => _expired = true;
  bool _expired = false;

  List<Request> to(String method) => sent.where((request) => request.url.path.endsWith(method)).toList();

  Response _answer(Request request) => switch (request.url.pathSegments.last) {
    'com.atproto.identity.resolveHandle' => _json({'did': 'did:plc:bob'}),
    'did:plc:bob' => _json({
      'service': [
        {'type': 'AtprotoPersonalDataServer', 'serviceEndpoint': _ownServer},
      ],
    }),
    'com.atproto.server.createSession' =>
      (jsonDecode(request.body) as Map)['password'] == _appPassword ? _session() : _refusal(401, 'AuthenticationRequired'),
    'com.atproto.server.refreshSession' =>
      refusesRefresh || request.headers['authorization'] != 'Bearer refresh$_tokens'
          ? _refusal(400, 'ExpiredToken')
          : _session(),
    _ => _search(request),
  };

  Response _search(Request request) {
    final token = request.headers['authorization'];
    if (token == null || !_expired && token == 'Bearer access$_tokens') return _json(blueskyFixture('search_posts'));
    return _refusal(400, 'ExpiredToken');
  }

  Response _session() {
    _expired = false;
    _tokens++;
    return _json({'handle': 'bob.bsky.social', 'accessJwt': 'access$_tokens', 'refreshJwt': 'refresh$_tokens'});
  }

  Response _refusal(int status, String error) => Response(jsonEncode({'error': error, 'message': error}), status);

  Response _json(Object body) => Response.bytes(utf8.encode(jsonEncode(body)), 200);
}

SubscriptionGroupGet _groupOf(int accounts) => SubscriptionGroupGet(
  id: 'group',
  name: 'group',
  icon: defaultGroupIcon,
  subscriptions: [
    for (var i = 0; i < accounts; i++)
      UserSubscription(
        id: 'did:plc:$i',
        screenName: '$i.bsky.social',
        name: '$i',
        profileImageUrlHttps: null,
        verified: false,
        createdAt: DateTime(2026),
        inFeed: true,
      ),
  ],
  includeReplies: true,
  includeRetweets: true,
);

void main() {
  late _Server server;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await blueskyAccount.load();
    server = _Server();
  });
  tearDown(() => blueskyAccount.logOut());

  test('Should send the password to the server that holds the account only', () async {
    await blueskyAccount.logIn('@Bob', _appPassword);

    final login = server.to('createSession').single;
    expect(login.url.origin, _ownServer, reason: 'The account may not be on a server of Bluesky');
    expect(jsonDecode(login.body)['identifier'], 'bob.bsky.social', reason: 'The usual end may be left out');
    expect(server.sent.where((request) => request.body.contains(_appPassword)), hasLength(1),
        reason: 'No one else should see the password');
  });

  test('Should keep the session after a restart, without the password', () async {
    await blueskyAccount.logIn('bob', _appPassword);
    final stored = await const FlutterSecureStorage().readAll();
    await blueskyAccount.load();

    expect(blueskyAccount.isConnected, isTrue, reason: 'The user should not log in at each launch');
    expect(stored.values.join(), isNot(contains(_appPassword)), reason: 'The tokens are enough');
  });

  test('Should load the next page of a search with an account', () async {
    await blueskyAccount.logIn('bob', _appPassword);
    final page = await Bluesky.searchPosts('flutter', SearchTab.latest);
    await Bluesky.searchPosts('flutter', SearchTab.latest, cursor: page.nextCursor);

    final searches = server.to(blueskySearchMethod);
    expect(page.nextCursor, blueskyFixture('search_posts')['cursor'], reason: 'The next page needs it');
    expect(searches.last.url.queryParameters['cursor'], page.nextCursor, reason: 'The next page starts there');
    expect(searches.last.url.origin, _ownServer, reason: 'The server of the account hands the search over');
    expect(searches.last.headers['atproto-proxy'], contains('api.bsky.app'), reason: 'It has to know to whom');
  });

  test('Should refresh the tokens once for the searches sent together', () async {
    await blueskyAccount.logIn('bob', _appPassword);
    server.expireAccessToken();

    final pages = await Future.wait([for (var i = 0; i < 3; i++) Bluesky.searchPosts('flutter', SearchTab.top)]);

    expect(server.to('refreshSession'), hasLength(1), reason: 'A refresh token works once');
    expect(pages.map((page) => page.conversations.length), everyElement(greaterThan(0)), reason: 'Each search is sent again');
  });

  test('Should go on without the account once its session ended', () async {
    await blueskyAccount.logIn('bob', _appPassword);
    server
      ..expireAccessToken()
      ..refusesRefresh = true;

    final page = await Bluesky.searchPosts('flutter', SearchTab.top);

    expect(page.conversations, isNotEmpty, reason: 'The first page needs no account');
    expect(page.nextCursor, isNull, reason: 'The next one does');
    expect(blueskyAccount.state.isExpired, isTrue, reason: 'The page of the accounts offers to log in again');
  });

  test('Should give pages to the feeds once logged in', () async {
    final before = feedChunksOf(_groupOf(250));
    await blueskyAccount.logIn('bob', _appPassword);
    final after = feedChunksOf(_groupOf(250));

    expect(before, hasLength(1), reason: 'Without an account, the feed has a single page');
    expect(after.map((chunk) => (chunk as BlueskyFeedChunk).accounts.length), [200, 50],
        reason: 'A search takes up to 200 accounts');
    expect(after.map((chunk) => chunk.hash), isNot(contains(before.single.hash)),
        reason: 'The cache of the feed without pages ends too early');
    expect((await after.first.load(null)).nextCursor, isNotNull, reason: 'The feed goes on');
  });

  test('Should not send the password elsewhere than over HTTPS', () async {
    NetworkHttp.client = MockClient((request) async => Response(
        request.url.host == 'plc.directory'
            ? '{"service":[{"type":"AtprotoPersonalDataServer","serviceEndpoint":"http://pds.example.com"}]}'
            : '{"did":"did:plc:bob"}',
        200));

    expect(await serverOfBlueskyHandle('bob.example.com'), startsWith('https://'), reason: 'Anyone could read it');
  });

  group('Accounts page', () {
    Future<void> submit(WidgetTester tester, String password) async {
      await tester.enterText(find.byType(TextFormField).last, password);
      await tester.tap(find.widgetWithText(FilledButton, 'Login'));
      await tester.pumpAndSettle();
    }

    Future<void> openLogin(WidgetTester tester) async {
      await pumpInApp(tester, const BlueskyAccountRow());
      await tester.tap(find.text('Log in to Bluesky'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'bob');
    }

    testWidgets('Should log in, then log out', (tester) async {
      await openLogin(tester);
      await submit(tester, _appPassword);

      expect(find.byType(AlertDialog), findsNothing, reason: 'The dialog closes once logged in');
      expect(find.text('@bob.bsky.social'), findsOneWidget, reason: 'The account should show');

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Log in to Bluesky'), findsOneWidget, reason: 'The account is gone');
    });

    testWidgets('Should refuse the main password of the account', (tester) async {
      await openLogin(tester);
      await submit(tester, 'my main password');

      expect(server.sent, isEmpty, reason: 'It should not leave the phone');
      expect(find.textContaining('looks like'), findsOneWidget, reason: 'The user has to know what to type');
    });

    testWidgets('Should tell when Bluesky refuses the password', (tester) async {
      await openLogin(tester);
      await submit(tester, 'aaaa-aaaa-aaaa-aaaa');

      expect(find.text('Wrong username or app password'), findsOneWidget, reason: 'The user can correct it');
      expect(blueskyAccount.isConnected, isFalse, reason: 'Nothing should be saved');
    });
  });
}

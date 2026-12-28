import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:quax/bluesky/bluesky_http.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/bluesky/bluesky_server.dart';
import 'package:quax/bluesky/bluesky_session.dart';
import 'package:quax/catcher/exceptions.dart';

final blueskyAccount = BlueskyAccountModel();

/// The server no longer accepts the session of the Bluesky account.
class BlueskySessionExpired implements Exception {}

/// The Bluesky account of the user, or [BlueskySession.none]. It only unlocks the next pages of the searches: the
/// subscriptions stay those of QuaX.
class BlueskyAccountModel extends Store<BlueskySession> {
  static final _log = Logger('BlueskyAccountModel');
  static const _storage = FlutterSecureStorage();
  static const _storageKey = 'bluesky/session';

  Future<BlueskySession>? _refreshing;

  BlueskyAccountModel() : super(BlueskySession.none);

  bool get isConnected => !state.isExpired;

  Future<void> load() async {
    try {
      final saved = await _storage.read(key: _storageKey);
      update(saved == null ? BlueskySession.none : BlueskySession.fromJson(jsonDecode(saved) as Json));
    } catch (error, stackTrace) {
      _log.severe('Could not read the Bluesky account', error, stackTrace);
    }
  }

  Future<void> logIn(String typedHandle, String appPassword) async {
    final handle = fullBlueskyHandle(typedHandle);
    final server = await serverOfBlueskyHandle(handle);
    final answer = await BlueskyHttp.post(
      _methodOf(server, 'com.atproto.server.createSession'),
      body: {'identifier': handle, 'password': appPassword.trim()},
    );
    await _save(BlueskySession.fromServer(server, BlueskyHttp.read(answer)));
  }

  Future<void> logOut() async {
    await _storage.delete(key: _storageKey);
    update(BlueskySession.none);
  }

  /// Asks Bluesky for [method] as the user. Throws [BlueskySessionExpired] when they have to log in again.
  Future<Json> get(String method, Map<String, Object> parameters) async {
    final session = state;
    if (session.isExpired) throw BlueskySessionExpired();
    final answer = await _send(session, method, parameters);
    if (!_refusesToken(answer)) return BlueskyHttp.read(answer);
    return BlueskyHttp.read(await _send(await _refreshed(session), method, parameters));
  }

  Future<http.Response> _send(BlueskySession session, String method, Map<String, Object> parameters) => BlueskyHttp.get(
    _methodOf(session.server, method, parameters),
    headers: {
      'authorization': 'Bearer ${session.accessToken}',
      // The server of the account hands the request over to Bluesky
      'atproto-proxy': 'did:web:api.bsky.app#bsky_appview',
    },
  );

  /// The session with new tokens. The requests sent together share one refresh, as a refresh token works once.
  Future<BlueskySession> _refreshed(BlueskySession refused) {
    final current = state;
    if (!current.isExpired && current.accessToken != refused.accessToken) {
      return Future.value(current);
    }
    return _refreshing ??= _refresh(refused).whenComplete(() => _refreshing = null);
  }

  Future<BlueskySession> _refresh(BlueskySession session) async {
    final answer = await BlueskyHttp.post(
      _methodOf(session.server, 'com.atproto.server.refreshSession'),
      headers: {'authorization': 'Bearer ${session.refreshToken}'},
    );
    // The user may have logged out meanwhile
    if (state.refreshToken != session.refreshToken) throw BlueskySessionExpired();
    if (_refusesToken(answer)) {
      await _save(session.expired());
      throw BlueskySessionExpired();
    }
    final refreshed = BlueskySession.fromServer(session.server, BlueskyHttp.read(answer));
    await _save(refreshed);
    return refreshed;
  }

  Future<void> _save(BlueskySession session) async {
    await _storage.write(key: _storageKey, value: jsonEncode(session.toJson()));
    update(session);
  }

  static bool _refusesToken(http.Response answer) =>
      answer.statusCode == 401 ||
      answer.statusCode == 400 && (answer.body.contains('"ExpiredToken"') || answer.body.contains('"InvalidToken"'));

  static Uri _methodOf(String server, String method, [Map<String, Object>? parameters]) =>
      Uri.parse(server).replace(path: '/xrpc/$method', queryParameters: parameters);
}

/// Whether [error] tells that the handle or the password of a login is wrong.
bool isWrongBlueskyLogin(Object error) => error is HttpException && (error.statusCode == 400 || error.statusCode == 401);

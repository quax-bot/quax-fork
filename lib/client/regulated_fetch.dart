import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/account_selector.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client_regular_account.dart';
import 'package:quax/client/client_unauthenticated.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/request_log.dart';

typedef SendToX = Future<http.Response> Function(Uri uri, {Map<String, String>? headers, Account? account});

const Duration requestTimeout = Duration(seconds: 30);

/// The time of the app: the clock at launch, then a stopwatch, so it never jumps.
DateTime appTime() => _launch.add(_sinceLaunch.elapsed);

final _launch = clock.now();
final _sinceLaunch = Stopwatch()..start();

/// Sends the requests of `Twitter` to X, at a human pace, with an account that has credits left.
class RegulatedFetch {
  static final log = Logger('RegulatedFetch');

  static RegulatedFetch _instance = RegulatedFetch(
    accounts: getAccounts,
    send: _sendToX,
    regulator: RequestRegulator(Random()),
    now: appTime,
  );

  static RegulatedFetch get instance => _instance;

  @visibleForTesting
  static set instance(RegulatedFetch fetch) => _instance = fetch;

  final Future<List<Account>> Function() accounts;
  final SendToX send;
  final RequestRegulator regulator;
  final AccountEndpointStatus status;
  final DateTime Function() now;
  int _sent = 0;
  final _successes = StreamController<RequestSucceeded>.broadcast();

  RegulatedFetch({
    required this.accounts,
    required this.send,
    required this.regulator,
    required this.now,
    AccountEndpointStatus? status,
  }) : status = status ?? AccountEndpointStatus();

  Future<http.Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) async {
    final request = _Request(uri, headers, timeout ?? requestTimeout);
    if (mockXServer.isNotEmpty) {
      return _sendToMock(uri).timeout(request.timeout);
    }
    if ((await accounts()).isEmpty) {
      return _sendAsGuest(request);
    }
    final tried = <String>{};
    for (
      var account = await _nextAccount(request, tried);
      account != null;
      account = await _nextAccount(request, tried)
    ) {
      final response = await _sendWith(account, request);
      final saved = await _saved(account) != null;
      if (response.statusCode == 401 && saved) {
        throw SessionRejectedException(account.screenName);
      }
      if (response.statusCode != 429 && response.statusCode != 401) {
        return response;
      }
    }
    if ((await accounts()).isEmpty) {
      return _sendAsGuest(request);
    }
    throw RateLimitedException(await _earliestReset(request.endpoint));
  }

  /// The number of the last request sent: each request sent gets the next one.
  int get lastSent => _sent;

  /// Tells each answer of X that is a success, for the account and endpoint it came on.
  Stream<RequestSucceeded> get successes => _successes.stream;

  /// Sends [uri] as a request of the user with [account], at the pace of the regulator, and tells [onSent] its number.
  /// Throws [AccountGoneException] when the account was deleted meanwhile, and [RateLimitedException] without sending
  /// when it has no credit left on the endpoint.
  Future<http.Response> sendAs(Account account, Uri uri, {void Function(int sent)? onSent}) async {
    if (mockXServer.isNotEmpty) {
      onSent?.call(++_sent);
      return _sendToMock(uri);
    }
    final request = _Request(uri, null, requestTimeout);
    await _waitUntil(regulator.reserve(request.of(account), RequestOrigin.user, now()));
    // A new login during the wait gives the account a new id
    final saved = await _saved(account);
    if (saved == null) throw AccountGoneException();
    if (!status.hasCredit(request.of(saved), now())) throw RateLimitedException(await _earliestReset(request.endpoint));
    final answer = _sendWith(saved, request, origin: 'retry');
    // The request got its number before the first await of the send
    onSent?.call(_sent);
    return answer;
  }

  /// Sends [uri] for the background refresh with [account], at once: the caller checked the account and reserved its
  /// turn. Throws [AccountGoneException] when the account was deleted before X answered.
  Future<http.Response> sendInBackground(Account account, Uri uri) async {
    if (mockXServer.isNotEmpty) {
      // Numbered like any request, so that an answer of the mock of X drops the card of an earlier failure
      _sent++;
      return _sendToMock(uri);
    }
    final accountEndpoint = AccountEndpoint(account: accountKey(account), endpoint: uri.path);
    // Counts the credit down before the first await, so that a request planned meanwhile sees it spent
    final answer = await _sendAndRecord(account, accountEndpoint, uri, null, origin: 'background');
    if (!answer.stillSaved) {
      throw AccountGoneException();
    }
    return answer.response;
  }

  Future<Account?> _nextAccount(_Request request, Set<String> tried) async {
    while (true) {
      final now = this.now();
      final account = _selector(await accounts(), request, now).pick(tried: tried);
      if (account == null) {
        return null;
      }
      await _waitUntil(regulator.reserve(request.of(account), RequestOrigin.user, now));
      final stillSaved = await _saved(account);
      if (stillSaved != null && await _isStillInPool(stillSaved, request, tried)) {
        // A new login during the wait gives the account a new id
        tried.addAll({account.id, stillSaved.id});
        return stillSaved;
      }
    }
  }

  AccountSelector _selector(List<Account> saved, _Request request, DateTime now) => AccountSelector(
    saved,
    hasCredit: (account) => status.hasCredit(request.of(account), now),
    isRefused: (account) => status.isRefused(request.of(account), loginId: account.id),
  );

  /// Whether [account] would still be picked after its wait.
  Future<bool> _isStillInPool(Account account, _Request request, Set<String> tried) async =>
      _selector(await accounts(), request, now()).pool(tried: tried).any((saved) => saved.id == account.id);

  Future<Account?> _saved(Account account) async =>
      (await accounts()).firstWhereOrNull((saved) => accountKey(saved) == accountKey(account));

  Future<http.Response> _sendWith(Account account, _Request request, {String origin = 'user'}) =>
      _sendAndRecord(account, request.of(account), request.uri, request.headers, origin: origin)
          .then((answer) => answer.response)
          .timeout(request.timeout);

  /// Sends [uri] with [account], and records the answer unless the account was deleted meanwhile.
  Future<({http.Response response, bool stillSaved})> _sendAndRecord(
    Account account,
    AccountEndpoint accountEndpoint,
    Uri uri,
    Map<String, String>? headers, {
    required String origin,
  }) async {
    status.consume(accountEndpoint, now());
    final sent = ++_sent;
    logRequest('$origin @${accountEndpoint.account} ${accountEndpoint.endpoint.split('/').last} #$sent');
    final response = await send(uri, headers: headers, account: account);
    final stillSaved = await _saved(account) != null;
    // It would bring back a deleted account
    if (stillSaved) {
      status.record(accountEndpoint, response, sent: sent, now: now(), loginId: account.id);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        _successes.add((accountEndpoint: accountEndpoint, sent: sent));
      }
    }
    return (response: response, stillSaved: stillSaved);
  }

  Future<http.Response> _sendToMock(Uri uri) =>
      http.get(Uri.parse('$mockXServer/${uri.host}${uri.path}').replace(query: uri.hasQuery ? uri.query : null));

  Future<http.Response> _sendAsGuest(_Request request) async {
    final guest = AccountEndpoint(account: guestKey, endpoint: request.endpoint);
    await _waitUntil(regulator.reserve(guest, RequestOrigin.user, now()));
    logRequest('guest ${request.endpoint.split('/').last}');
    final response = await send(request.uri, headers: request.headers).timeout(request.timeout);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    throw NoAccountAvailableException();
  }

  Future<void> _waitUntil(DateTime start) async {
    final wait = start.difference(now());
    if (wait > Duration.zero) {
      await Future.delayed(wait);
    }
  }

  Future<DateTime?> _earliestReset(String endpoint) async => status.earliestReset(
    (await accounts()).map((account) => AccountEndpoint(account: accountKey(account), endpoint: endpoint)),
    now(),
  );
}

class _Request {
  final Uri uri;
  final Map<String, String>? headers;
  final Duration timeout;

  _Request(this.uri, this.headers, this.timeout);

  String get endpoint => uri.path;

  AccountEndpoint of(Account account) => AccountEndpoint(account: accountKey(account), endpoint: endpoint);
}

Future<http.Response> _sendToX(Uri uri, {Map<String, String>? headers, Account? account}) => account == null
    ? fetchUnauthenticated(uri, headers: headers, log: RegulatedFetch.log)
    : XRegularAccount().fetch(
        uri,
        headers: headers,
        log: RegulatedFetch.log,
        authHeader: json.decode(account.authHeader),
      );

/// A success of X for [accountEndpoint], on the request numbered [sent].
typedef RequestSucceeded = ({AccountEndpoint accountEndpoint, int sent});

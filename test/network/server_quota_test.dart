import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/network/rate_limit.dart';
import 'package:quax/network/server_quota.dart';

/// An answer of Mastodon at 13:05 with [remaining] requests left until 13:10.
Response _answer(int remaining, {String fraction = '971445'}) => Response('{}', 200, headers: {
  'date': 'Tue, 29 Dec 2026 13:05:00 GMT',
  'x-ratelimit-remaining': '$remaining',
  'x-ratelimit-reset': '2026-12-29T13:10:00.${fraction}Z',
});

void main() {
  late DateTime now;
  late ServerQuota quota;
  setUp(() {
    now = DateTime.utc(2026, 12, 29, 13, 5);
    quota = ServerQuota('mastodon.social', RateLimit.fromMastodonHeaders, now: () => now);
  });

  Future<void> answer(int remaining, {int reserve = 0, String fraction = '971445'}) =>
      quota.send(() async => _answer(remaining, fraction: fraction), reserve: reserve);

  final isLimited = throwsA(isA<RateLimitedException>().having((e) => e.server, 'server', 'mastodon.social'));

  test('Should send nothing once the server takes no more requests, until it counts again', () async {
    await answer(0);
    await expectLater(answer(9), isLimited, reason: 'The server would refuse it');

    now = now.add(const Duration(minutes: 5));
    await expectLater(answer(299), completes, reason: 'The server counts again from there');
  });

  test('Should leave the reserve to the other requests', () async {
    await answer(40);

    await expectLater(answer(39, reserve: 40), isLimited, reason: 'The feeds should leave requests to the user');
    await expectLater(answer(39), completes, reason: 'The user may still open a page');
  });

  test('Should count the requests on their way', () async {
    await answer(2);
    final onTheirWay = Completer<Response>();
    unawaited(quota.send(() => onTheirWay.future));
    unawaited(quota.send(() => onTheirWay.future));

    await expectLater(answer(0), isLimited, reason: 'Two requests left and none was answered yet');
    onTheirWay.complete(_answer(0));
  });

  test('Should keep the lowest count when the answers come out of order', () async {
    await answer(1);
    await answer(0, fraction: '100000');
    now = now.add(const Duration(seconds: 1));

    await expectLater(answer(5), isLimited, reason: 'The window is the same, whatever the part of a second');
  });

  test('Should count the end of the window from the clock of the server', () async {
    now = DateTime.utc(2026, 12, 29, 15);
    await answer(0);

    await expectLater(
      answer(1),
      throwsA(isA<RateLimitedException>().having((e) => e.availableAt, 'availableAt', DateTime.utc(2026, 12, 29, 15, 5))),
      reason: 'The clock of the phone may be wrong, and the window ends in 5 minutes',
    );
  });

  test('Should send as usual to a server that does not count', () async {
    await quota.send(() async => Response('{}', 200));

    await expectLater(answer(1), completes, reason: 'An unknown quota counts as enough');
  });
}

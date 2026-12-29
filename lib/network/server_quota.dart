import 'package:http/http.dart' as http;
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/network/rate_limit.dart';

/// Reads how many requests a server still takes from the headers of its answers.
typedef RateLimitReader = RateLimit? Function(Map<String, String> headers, DateTime now);

/// Counts the requests sent without an account to [server], so that it never has to refuse one.
class ServerQuota {
  final String server;
  final RateLimitReader _read;
  final DateTime Function() _now;
  RateLimit? _limit;

  ServerQuota(this.server, this._read, {required this._now});

  /// Sends [request], unless only [reserve] requests are left until the server counts again. An unknown quota counts as
  /// enough.
  Future<http.Response> send(Future<http.Response> Function() request, {int reserve = 0}) async {
    final limit = _current;
    if (limit != null && limit.remaining <= reserve) throw RateLimitedException(limit.resetAt, server);
    // Counted as it leaves, as others may leave before the answer
    _limit = limit?.spent;
    final response = await request();
    _limit = _read(response.headers, _now())?.lowestWith(_current) ?? _limit;
    return response;
  }

  RateLimit? get _current => switch (_limit) {
    final limit? when !limit.isOver(_now()) => limit,
    _ => null,
  };
}

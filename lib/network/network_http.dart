import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/utils/json.dart';

/// Sends the requests to the networks other than X, and reads their answers.
class NetworkHttp {
  static const _timeout = Duration(seconds: 30);

  static http.Client client = http.Client();

  static Future<http.Response> get(Uri uri, {Map<String, String>? headers}) =>
      client.get(uri, headers: headers).timeout(_timeout);

  static Future<http.Response> post(Uri uri, {Map<String, String>? headers, Json? body}) => client
      .post(
        uri,
        headers: {if (body != null) 'content-type': 'application/json', ...?headers},
        body: body == null ? null : jsonEncode(body),
      )
      .timeout(_timeout);

  static Json read(http.Response response) => readAny(response) as Json;

  static dynamic readAny(http.Response response) {
    if (response.statusCode != 200) throw _errorOf(response);
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  static Object _errorOf(http.Response response) {
    final server = response.request?.url.host;
    if (response.statusCode == 429) return RateLimitedException(_resetOf(response.headers), server);
    final isMissing = response.statusCode == 404 || response.body.contains('"NotFound"');
    return isMissing ? NotFoundException(server) : HttpException(response);
  }

  /// Bluesky counts in seconds, and Mastodon sends a date.
  static DateTime? _resetOf(Map<String, String> headers) {
    final seconds = int.tryParse(headers['ratelimit-reset'] ?? '');
    return seconds == null
        ? DateTime.tryParse(headers['x-ratelimit-reset'] ?? '')
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }
}

/// The parameters of a request that have a value.
Map<String, Object> setParameters(Map<String, Object?> parameters) => {
  for (final MapEntry(:key, :value) in parameters.entries) key: ?value,
};

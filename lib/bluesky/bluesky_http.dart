import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/catcher/exceptions.dart';

/// Sends the requests to the servers of Bluesky, and reads their answers.
class BlueskyHttp {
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

  static Json read(http.Response response) {
    if (response.statusCode != 200) throw _errorOf(response);
    return jsonDecode(utf8.decode(response.bodyBytes)) as Json;
  }

  static Object _errorOf(http.Response response) {
    if (response.statusCode == 429) {
      final reset = int.tryParse(response.headers['ratelimit-reset'] ?? '');
      return RateLimitedException(reset == null ? null : DateTime.fromMillisecondsSinceEpoch(reset * 1000));
    }
    final isMissing = response.statusCode == 404 || response.body.contains('"NotFound"');
    return isMissing ? NotFoundException() : HttpException(response);
  }
}

/// The parameters of a request that have a value.
Map<String, Object> setParameters(Map<String, Object?> parameters) => {
  for (final MapEntry(:key, :value) in parameters.entries) key: ?value,
};

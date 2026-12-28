import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:quax/network/network_http.dart';

/// An answer of the public API of Mastodon, recorded as `test/mastodon/fixtures/<name>.json`.
dynamic mastodonFixture(String name) => jsonDecode(File('test/mastodon/fixtures/$name.json').readAsStringSync());

/// Answers each request with what [answer] gives for its address, or with a 404, and returns the requests sent.
List<Uri> answerAsMastodon(Object? Function(Uri uri) answer, {Map<String, String> headers = const {}}) {
  final sent = <Uri>[];
  NetworkHttp.client = MockClient((request) async {
    sent.add(request.url);
    final body = answer(request.url);
    return body == null
        ? Response('{"error":"Record not found"}', 404, request: request)
        : Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: headers);
  });
  return sent;
}

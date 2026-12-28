import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_http.dart';

/// An answer of the public API of Bluesky, recorded as `test/bluesky/fixtures/<name>.json`.
Map<String, dynamic> blueskyFixture(String name) =>
    jsonDecode(File('test/bluesky/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;

/// Answers each request with what [answers] holds for its method, or with the status [failure], and returns the list of
/// the requests sent.
List<Uri> answerAsBluesky(Map<String, Map<String, dynamic>> answers, {int failure = 400}) {
  final sent = <Uri>[];
  BlueskyHttp.client = MockClient((request) async {
    sent.add(request.url);
    final answer = answers[request.url.pathSegments.last];
    return answer == null
        ? Response('{"error":"InvalidRequest","message":"Profile not found"}', failure, request: request)
        : Response.bytes(utf8.encode(jsonEncode(answer)), 200);
  });
  return sent;
}

extension BlueskySearches on List<Uri> {
  /// The searches sent, without the requests for the names of the accounts they answer.
  List<Uri> get searches => where((uri) => uri.pathSegments.last == blueskySearchMethod).toList();
}

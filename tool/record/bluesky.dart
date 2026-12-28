// ignore_for_file: avoid_print
//
// Saves what the public API of Bluesky answers to each scenario of tool/record/bluesky_links.json as a fixture,
// test/bluesky/fixtures/<name>.json. It needs neither Chrome nor an account.
//
//   fvm dart run tool/record/bluesky.dart                  records every scenario
//   fvm dart run tool/record/bluesky.dart --only quote     records only the scenarios whose name contains the text

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

Future<bool> _record(Json scenario) async {
  final name = scenario['name'] as String;
  final parameters = (scenario['parameters'] as Json).cast<String, String>();
  final response = await http.get(Uri.https(scenario['host'] as String? ?? 'public.api.bsky.app', '/xrpc/${scenario['method']}', parameters));
  if (response.statusCode != 200) {
    print('FAILED $name: ${response.statusCode} ${response.body}');
    return false;
  }
  final body = const JsonEncoder.withIndent(' ').convert(jsonDecode(utf8.decode(response.bodyBytes)));
  await File('test/bluesky/fixtures/$name.json').writeAsString('$body\n');
  print('$name: ${body.length ~/ 1024} KB');
  return true;
}

Future<void> main(List<String> args) async {
  final only = args.length == 2 && args.first == '--only' ? args.last : '';
  final file = jsonDecode(await File('tool/record/bluesky_links.json').readAsString()) as Json;
  final scenarios = (file['scenarios'] as List<dynamic>).cast<Json>();
  final recorded = await Future.wait(
    scenarios.where((scenario) => (scenario['name'] as String).contains(only)).map(_record),
  );
  exitCode = recorded.contains(false) ? 1 : 0;
}

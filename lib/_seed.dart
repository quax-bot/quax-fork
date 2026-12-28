import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:quax/constants.dart';
import 'package:quax/database/repository.dart';
import 'package:sqflite/sqflite.dart';

/// Fills the app with the subscriptions and groups of the store screenshots, given by the mock of X.
Future<void> seedForScreenshots() async {
  final answer = await http.get(Uri.parse('$mockXServer/seed.json'));
  final seed = jsonDecode(answer.body) as Map<String, dynamic>;
  final database = await Repository.writable();
  for (final MapEntry(key: table, value: rows) in seed.entries) {
    for (final row in rows as List) {
      await database.insert(table, (row as Map).cast<String, Object?>(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }
}

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/network/networks.dart';

void main() {
  test('Should ship the font that draws the logos of the networks', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    final shipped = manifest.map((font) => font['family']);
    final logos = networks.map((network) => network.look?.icon).nonNulls.toList();

    expect(logos.toSet(), hasLength(logos.length), reason: 'Each network has its own logo');
    expect(shipped, containsAll(logos.map((logo) => logo.fontFamily).toSet()), reason: 'A missing font shows an empty square');
  });
}

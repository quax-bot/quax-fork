import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/network_badge.dart';
import 'package:quax/network/networks.dart';

void main() {
  test('Should ship the font that draws the logos of the networks', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    final shipped = manifest.map((font) => font['family']);
    final logos = networks.map((network) => network.logo).nonNulls.toList();

    expect(logos.toSet(), hasLength(logos.length), reason: 'Each network has its own logo');
    expect(
      shipped,
      containsAll(logos.map((logo) => logo.fontFamily).toSet()),
      reason: 'A missing font shows an empty square',
    );
  });

  for (final (brightness, color) in [(Brightness.dark, Colors.white), (Brightness.light, Colors.black)]) {
    testWidgets('Should only show a logo in the color its brand allows on a ${brightness.name} theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          localizationsDelegates: const [L10n.delegate],
          home: Column(children: [for (final network in networks) NetworkBadge(network)]),
        ),
      );
      await tester.pumpAndSettle();
      final colors = tester.widgetList<Icon>(find.byType(Icon)).map((icon) => icon.color);

      expect(colors, [color, color], reason: 'Bluesky and Mastodon forbid to recolor their logo');
    });
  }
}

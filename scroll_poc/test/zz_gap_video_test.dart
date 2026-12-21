import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _fonts = '/opt/sdk/flutter/bin/cache/artifacts/material_fonts';

class _Item {
  final String label;
  final Color color;
  final double height;
  const _Item(this.label, this.color, [this.height = 120]);
}

Widget _box(_Item i) => Container(
      height: i.height,
      margin: const EdgeInsets.only(bottom: 4),
      color: i.color,
      alignment: Alignment.center,
      child: Text(i.label, style: const TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold)),
    );

const _line = _Item('— TROU : charger —', Colors.black87, 70);
const _gap = [_Item('trou A', Colors.orange), _Item('trou B', Colors.orange)];
const _news = [_Item('nouveau 1', Colors.blue), _Item('nouveau 2', Colors.blue), _Item('nouveau 3', Colors.blue), _Item('nouveau 4', Colors.blue)];
const _olds = [_Item('ancien 1', Colors.grey), _Item('ancien 2', Colors.grey)];
const _p = _Item('P (reprise)', Colors.green);

/// [above] top to bottom, then [below] top to bottom; the reference sits between them.
Widget _list(ScrollController c, List<_Item> above, List<_Item> below, String title) {
  final key = UniqueKey();
  return Column(children: [
    Container(width: double.infinity, color: Colors.white, padding: const EdgeInsets.all(8),
        child: Text(title, style: const TextStyle(fontSize: 18, color: Colors.black))),
    Expanded(
      child: CustomScrollView(controller: c, center: key, slivers: [
        SliverList.builder(itemCount: above.length, itemBuilder: (_, i) => _box(above[above.length - 1 - i])),
        SliverToBoxAdapter(key: key, child: Container(height: 3, color: Colors.red)),
        SliverList.builder(itemCount: below.length, itemBuilder: (_, i) => _box(below[i])),
      ]),
    ),
  ]);
}

void main() {
  testWidgets('gap video', (tester) async {
    await tester.runAsync(() async {
      final l = FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(File('$_fonts/Roboto-Bold.ttf').readAsBytesSync())));
      await l.load();
    });
    tester.view.physicalSize = const Size(820, 560);
    tester.view.devicePixelRatio = 1;
    final c1 = ScrollController(), c2 = ScrollController();
    var loaded = false;
    final key = GlobalKey();
    Widget build() {
      // Case 1: reference just under the gap line
      final above1 = [..._news, _line];
      final below1 = [if (loaded) ..._gap, ..._olds, _p];
      // Case 2: reference on P
      final above2 = [..._news, _line, if (loaded) ..._gap, ..._olds];
      final below2 = [_p];
      return RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Roboto'),
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Row(children: [
              Expanded(child: _list(c1, above1, below1, 'Cas 1 : référence sous la ligne')),
              Container(width: 6, color: Colors.black),
              Expanded(child: _list(c2, above2, below2, 'Cas 2 : référence sur P')),
            ]),
          ),
        ),
      );
    }

    await tester.pumpWidget(build());
    // Both screens show "nouveau 3", "nouveau 4" and the line at the bottom
    c1.jumpTo(-500.0);
    await tester.pump();
    c2.jumpTo(-748.0);
    await tester.pump();
    var n = 0;
    Future<void> shot(int times) async {
      for (var i = 0; i < times; i++) {
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
          final b = await img.toByteData(format: ui.ImageByteFormat.png);
          File('gapframes/${(n++).toString().padLeft(4, '0')}.png').writeAsBytesSync(b!.buffer.asUint8List());
        });
      }
    }

    await shot(45);
    loaded = true;
    await tester.pumpWidget(build());
    await shot(60);
  });
}

import 'dart:io';
import 'dart:typed_data';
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

const _line = _Item('— TROU : charger —', Colors.black87, 70);
const _gap = [_Item('trou A', Colors.orange), _Item('trou B', Colors.orange)];
const _news = [_Item('nouveau 1', Colors.blue), _Item('nouveau 2', Colors.blue), _Item('nouveau 3', Colors.blue), _Item('nouveau 4', Colors.blue)];
const _olds = [_Item('ancien 1', Colors.grey), _Item('ancien 2', Colors.grey)];
const _p = _Item('P (reprise)', Colors.green);

/// Top to bottom: [above], then the reference, then [below].
class Scene extends StatefulWidget {
  final ScrollController controller;
  const Scene({super.key, required this.controller});
  @override
  State<Scene> createState() => SceneState();
}

class SceneState extends State<Scene> {
  final lineKey = GlobalKey();
  final viewportKey = GlobalKey();
  bool onLine = false;
  bool loaded = false;

  Widget _box(_Item i) => Container(
        key: identical(i, _line) ? lineKey : null,
        height: i.height,
        margin: const EdgeInsets.only(bottom: 4),
        color: i.color,
        alignment: Alignment.center,
        child: Text(i.label, style: const TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold)),
      );

  /// Moves the reference onto the gap line, keeping it where it is on the screen.
  void reanchorOnLine() {
    final line = lineKey.currentContext!.findRenderObject() as RenderBox;
    final viewport = viewportKey.currentContext!.findRenderObject() as RenderBox;
    final y = line.localToGlobal(Offset.zero, ancestor: viewport).dy;
    setState(() => onLine = true);
    widget.controller.jumpTo(-y);
  }

  void load() => setState(() => loaded = true);

  @override
  Widget build(BuildContext context) {
    final above = onLine ? _news : [..._news, _line, if (loaded) ..._gap, ..._olds];
    final below = onLine ? [_line, if (loaded) ..._gap, ..._olds, _p] : [_p];
    final center = ValueKey(onLine);
    return CustomScrollView(key: viewportKey, controller: widget.controller, center: center, slivers: [
      SliverList.builder(itemCount: above.length, itemBuilder: (_, i) => _box(above[above.length - 1 - i])),
      SliverList.builder(key: center, itemCount: below.length, itemBuilder: (_, i) => _box(below[i])),
    ]);
  }
}

void main() {
  testWidgets('re-anchor on the gap line', (tester) async {
    await tester.runAsync(() async {
      final l = FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(File('$_fonts/Roboto-Bold.ttf').readAsBytesSync())));
      await l.load();
    });
    tester.view.physicalSize = const Size(410, 520);
    tester.view.devicePixelRatio = 1;
    final c = ScrollController();
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'Roboto'),
            home: Scaffold(body: Scene(controller: c)))));
    final scene = tester.state<SceneState>(find.byType(Scene));
    // The gap line sits at the bottom of the screen, P is below it, off screen
    c.jumpTo(-(520 + 248 - 30.0));
    await tester.pump();

    var n = 0;
    Future<Uint8List> shot() async {
      late Uint8List raw;
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('reframes/${(n++).toString().padLeft(4, '0')}.png').writeAsBytesSync(png!.buffer.asUint8List());
        raw = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
      });
      return raw;
    }

    final before = await shot();
    for (var i = 0; i < 29; i++) {
      await shot();
    }
    scene.reanchorOnLine();
    // The very next frame after the move
    await tester.pump();
    final afterMove = await shot();
    expect(afterMove, before, reason: 'Moving the reference should not change a single pixel');
    for (var i = 0; i < 29; i++) {
      await shot();
    }

    scene.load();
    await tester.pump();
    final afterLoad = await shot();
    final lineTop = (scene.lineKey.currentContext!.findRenderObject() as RenderBox).localToGlobal(Offset.zero).dy.round();
    final aboveLine = lineTop * 410 * 4;
    expect(afterLoad.sublist(0, aboveLine), before.sublist(0, aboveLine),
        reason: 'Nothing above the line should move when the gap loads');
    for (var i = 0; i < 44; i++) {
      await shot();
    }
    // ignore: avoid_print
    print('line top: $lineTop px, offset after move: ${c.offset}');
  });
}

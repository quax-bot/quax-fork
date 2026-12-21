import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_poc/feed.dart';

const _fonts = '/opt/sdk/flutter/bin/cache/artifacts/material_fonts';

void main() {
  testWidgets('video', (tester) async {
    await tester.runAsync(() async {
      final loader = FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(File('$_fonts/Roboto-Bold.ttf').readAsBytesSync())));
      await loader.load();
    });
    tester.view.physicalSize = const Size(412, 800);
    tester.view.devicePixelRatio = 1;
    final controller = ScrollController();
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
            theme: ThemeData(fontFamily: 'Roboto'),
            home: Scaffold(body: Feed(controller: controller, initial: List.generate(600, (i) => 1000 + i))))));
    final feed = tester.state<FeedState>(find.byType(Feed));
    var n = 0;
    Future<void> shot() async {
      await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('frames/${(n++).toString().padLeft(4, '0')}.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    for (var i = 0; i < 6; i++) {
      controller.jumpTo(controller.offset + 450);
      await tester.pump();
    }
    for (var i = 0; i < 20; i++) {
      await shot();
    }
    feed.prepend(List.generate(15, (i) => i));
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await shot();
    }
    final done = controller.animateTo(controller.position.minScrollExtent,
        duration: const Duration(milliseconds: 1200), curve: Curves.easeInOut);
    var finished = false;
    done.then((_) => finished = true);
    while (!finished) {
      await tester.pump(const Duration(milliseconds: 1000 ~/ 30));
      await shot();
    }
    feed.mergeAtTop();
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await shot();
    }
  });
}

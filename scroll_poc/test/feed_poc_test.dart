import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_poc/feed.dart';

const _screen = Size(412, 900);

Future<(ScrollController, FeedState)> _pumpFeed(WidgetTester tester, {int older = 500}) async {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1;
  final controller = ScrollController();
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Feed(controller: controller, initial: List.generate(older, (i) => 1000 + i)))));
  return (controller, tester.state<FeedState>(find.byType(Feed)));
}

/// Posts drawn on the screen, top to bottom, with their top edge.
List<(int, double)> _onScreen(WidgetTester tester) {
  final posts = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('post-'));
  return posts.evaluate()
      .map((e) => (int.parse((e.widget.key as ValueKey<String>).value.substring(5)), tester.getTopLeft(find.byWidget(e.widget)).dy))
      .where((p) => p.$2 > -postHeight(p.$1) && p.$2 < _screen.height)
      .toList()
    ..sort((a, b) => a.$2.compareTo(b.$2));
}

/// Scrolls down like a reader, one screen at a time, so every post above was laid out once.
Future<void> _readDown(WidgetTester tester, ScrollController controller, double distance) async {
  for (var done = 0.0; done < distance; done += 700) {
    controller.jumpTo(controller.offset + 700);
    await tester.pump();
  }
}

/// The posts on screen follow each other with no gap, overlap or post out of order.
void _expectContiguous(List<(int, double)> shown, List<int> order, String when) {
  for (var i = 1; i < shown.length; i++) {
    final prev = shown[i - 1], next = shown[i];
    expect(order.indexOf(next.$1), order.indexOf(prev.$1) + 1, reason: '$when: post ${next.$1} should follow ${prev.$1}');
    expect(next.$2, closeTo(prev.$2 + postHeight(prev.$1) + 4, 0.01), reason: '$when: no gap nor overlap after ${prev.$1}');
  }
}

Future<List<String>> _animateToTop(WidgetTester tester, ScrollController controller, FeedState feed) async {
  final order = [...feed.newer, ...feed.older];
  final log = <String>[];
  final done = controller.animateTo(controller.position.minScrollExtent,
      duration: const Duration(milliseconds: 800), curve: Curves.easeInOut);
  var finished = false;
  done.then((_) => finished = true);
  double? last;
  for (var frame = 0; frame < 120 && !finished; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    final offset = controller.offset;
    log.add('frame $frame offset ${offset.toStringAsFixed(1)} min ${controller.position.minScrollExtent.toStringAsFixed(1)}'
        '${last != null && offset > last + 0.01 ? '  <-- moved DOWN' : ''}');
    last = offset;
    _expectContiguous(_onScreen(tester), order, 'frame $frame');
  }
  await tester.pumpAndSettle();
  return log;
}

void main() {
  testWidgets('Inserting posts above the old head should not move anything on screen', (tester) async {
    final (controller, feed) = await _pumpFeed(tester);
    await _readDown(tester, controller, 3000);
    final before = _onScreen(tester);

    feed.prepend(List.generate(15, (i) => i));
    await tester.pump();

    expect(_onScreen(tester), before, reason: 'The same posts should stay at the same pixel');
  });

  for (final (name, depth) in [('at the top', 0.0), ('3 screens down', 2700.0), ('400 posts down', 120000.0)]) {
    testWidgets('Should animate to the newest post from $name', (tester) async {
      final (controller, feed) = await _pumpFeed(tester, older: 600);
      await _readDown(tester, controller, depth);
      feed.prepend(List.generate(15, (i) => i));
      await tester.pump();

      final log = await _animateToTop(tester, controller, feed);
      // ignore: avoid_print
      print('--- $name: ${log.length} frames\n${log.where((l) => l.contains('DOWN')).take(5).join('\n')}');

      expect(_onScreen(tester).first, (0, 0.0), reason: 'The newest post should end exactly at the top of the screen');
      expect(log.where((l) => l.contains('DOWN')), isEmpty, reason: 'The list should only ever move up');
    });
  }

  testWidgets('Merging the new posts into the list at the top should not move anything on screen', (tester) async {
    final (controller, feed) = await _pumpFeed(tester);
    await _readDown(tester, controller, 2700);
    feed.prepend(List.generate(15, (i) => i));
    await tester.pump();
    await _animateToTop(tester, controller, feed);
    final before = _onScreen(tester);

    feed.mergeAtTop();
    await tester.pump();

    expect(_onScreen(tester), before, reason: 'The same posts should stay at the same pixel');
    expect(controller.position.minScrollExtent, 0, reason: 'Nothing should be left above the top');
  });
}

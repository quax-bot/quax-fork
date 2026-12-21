import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scroll_poc/feed.dart';
import 'package:scroll_poc/nested_feed.dart';

const _screen = Size(412, 900);

Future<NestedFeedState> _pump(WidgetTester tester, ScrollController outer, {int count = 600}) async {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: NestedFeed(outer: outer, initial: List.generate(count, (i) => 1000 + i)))));
  return tester.state<NestedFeedState>(find.byType(NestedFeed));
}

/// Scrolls down like a reader, with drags, so that the app bar floats away as it does in the app.
Future<void> _readDown(WidgetTester tester, double distance) async {
  for (var done = 0.0; done < distance; done += 600) {
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pump();
  }
}

/// The posts on the screen, top to bottom, with no gap, overlap or post out of order.
void _expectContiguous(NestedFeedState feed, String when) {
  final shown = feed.laidOut().where((p) => p.$2 > -postHeight(p.$1) && p.$2 < _screen.height).toList();
  for (var i = 1; i < shown.length; i++) {
    final prev = shown[i - 1], next = shown[i];
    expect(feed.posts.indexOf(next.$1), feed.posts.indexOf(prev.$1) + 1,
        reason: '$when: post ${next.$1} should follow ${prev.$1}');
    expect(next.$2, closeTo(prev.$2 + postHeight(prev.$1) + 4, 0.01), reason: '$when: no gap nor overlap');
  }
}

void main() {
  testWidgets('Should keep the posts on screen when new ones come above the head', (tester) async {
    final feed = await _pump(tester, ScrollController());
    await _readDown(tester, 3000);
    final before = feed.laidOut();

    feed.prepend(List.generate(15, (i) => i));
    await tester.pump();

    expect(feed.laidOut().where((p) => p.$1 >= 1000), before, reason: 'Not a pixel should move');
  });

  testWidgets('Should keep the top post at the same pixel when the pin moves on it', (tester) async {
    final feed = await _pump(tester, ScrollController());
    await _readDown(tester, 3000);
    feed.prepend(List.generate(15, (i) => i));
    await tester.pump();
    List<(int, double)> onScreen() => feed.laidOut().where((p) => p.$2 > -postHeight(p.$1) && p.$2 < 900).toList();
    final before = onScreen();

    feed.reanchorOnTop();
    await tester.pump();

    expect(onScreen(), before,
        reason: 'The same call moves the pin and jumps, before the next frame');
  });

  for (final (name, depth) in [('3 screens down', 2700.0), ('30 posts down', 9000.0)]) {
    testWidgets('Should animate up to the newest post from $name, through the floating app bar', (tester) async {
      final feed = await _pump(tester, ScrollController());
      await _readDown(tester, depth);
      feed.prepend(List.generate(15, (i) => i));
      await tester.pump();
      feed.reanchorOnTop();
      await tester.pump();

      final animation = scrollToNewest(feed.inner, feed);
      var finished = false;
      animation.then((_) => finished = true);
      var frames = 0;
      double? last;
      final down = <String>[];
      for (; frames < 120 && !finished; frames++) {
        await tester.pump(const Duration(milliseconds: 16));
        _expectContiguous(feed, 'frame $frames');
        final offset = feed.inner.offset;
        if (last != null && offset > last + 0.01) down.add('frame $frames: $last -> $offset');
        last = offset;
      }
      await tester.pumpAndSettle();

      expect(feed.laidOut().first, (0, 0.0), reason: 'The newest post ends at the top of the list');
      expect(down, isEmpty, reason: 'The list only ever moves up');
      // ignore: avoid_print
      print('$name: $frames frames, outer offset ${feed.widget.outer.offset}');
    });
  }
}

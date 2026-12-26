import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/system_bar_fade.dart';

void main() {
  testWidgets('Should cover only the navigation bar of Android, and let taps through', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(bottom: 48)),
          child: SystemBarFade(
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
          ),
        ),
      ),
    );

    final fade = find.descendant(
      of: find.byType(SystemBarFade),
      matching: find.byWidgetPredicate((w) => w is DecoratedBox && (w.decoration as BoxDecoration).gradient != null),
    );
    final screen = tester.getRect(find.byType(SystemBarFade));
    expect(
      tester.getRect(fade),
      Rect.fromLTRB(screen.left, screen.bottom - 48, screen.right, screen.bottom),
      reason: 'The fade should not hide the content above the buttons of Android',
    );

    await tester.tapAt(Offset(screen.center.dx, screen.bottom - 20));
    expect(taps, 1, reason: 'What is behind the bar should still react to a tap');
  });
}

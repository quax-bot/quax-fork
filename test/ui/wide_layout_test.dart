import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/wide_layout.dart';

import 'pump_app.dart';

void _useScreen(WidgetTester tester, Size size, {FakeViewPadding padding = FakeViewPadding.zero}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = padding;
  addTearDown(tester.view.reset);
}

void main() {
  const page = Key('page');

  testWidgets('Should center a page on a tablet, and tell it its own width', (tester) async {
    _useScreen(tester, const Size(1180, 740));
    late double width;
    await pumpInApp(
      tester,
      CenteredContent(
        child: Builder(
          builder: (context) {
            width = MediaQuery.widthOf(context);
            return const SizedBox.expand(key: page);
          },
        ),
      ),
    );

    expect(
      tester.getRect(find.byKey(page)),
      const Rect.fromLTWH(200, 0, 780, 740),
      reason: 'The page should keep a readable width, with the same margin on both sides',
    );
    expect(width, 780, reason: 'Banners and bubbles are sized from the width the page reads');
  });

  testWidgets('Should give the whole width to a page on an upright phone', (tester) async {
    _useScreen(tester, const Size(400, 860));
    await pumpInApp(tester, const CenteredContent(child: SizedBox.expand(key: page)));

    expect(
      tester.getSize(find.byKey(page)),
      const Size(400, 860),
      reason: 'Nothing should change on an upright phone',
    );
  });

  testWidgets('Should keep a page away from the notch in landscape', (tester) async {
    _useScreen(tester, const Size(700, 400), padding: const FakeViewPadding(left: 40));
    await pumpInApp(tester, const CenteredContent(child: SizedBox.expand(key: page)));

    expect(
      tester.getRect(find.byKey(page)),
      const Rect.fromLTRB(40, 0, 700, 400),
      reason: 'The notch should hide nothing of the page',
    );
  });

  for (final x in [20.0, 1160.0]) {
    testWidgets('Should scroll the page when the swipe starts beside it, at $x', (tester) async {
      _useScreen(tester, const Size(1180, 740));
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await pumpInApp(
        tester,
        CenteredContent(
          child: ListView(controller: controller, children: const [SizedBox(height: 3000)]),
        ),
      );

      await tester.dragFrom(Offset(x, 600), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(controller.offset, greaterThan(200), reason: 'The empty sides should scroll the page too');
    });
  }

  testWidgets('Should keep room under the banner of a profile in landscape', (tester) async {
    late double height;
    final probe = Builder(
      builder: (context) {
        height = profileBannerHeight(context);
        return const SizedBox();
      },
    );

    _useScreen(tester, const Size(780, 400));
    await pumpInApp(tester, probe);
    expect(height, 160, reason: 'The banner should not fill a screen this low');

    _useScreen(tester, const Size(390, 860));
    await pumpInApp(tester, probe);
    expect(height, 130, reason: 'The banner should keep its 3:1 shape on an upright phone');
  });

  testWidgets('Should limit the height of a picture in landscape only', (tester) async {
    late double height;
    final probe = Builder(
      builder: (context) {
        height = maxMediaHeight(context);
        return const SizedBox();
      },
    );

    _useScreen(tester, const Size(780, 400));
    await pumpInApp(tester, probe);
    expect(height, 320, reason: 'A whole picture should be seen at once');

    _useScreen(tester, const Size(390, 860));
    await pumpInApp(tester, probe);
    expect(height, double.infinity, reason: 'Pictures should keep their size on an upright phone');
  });
}

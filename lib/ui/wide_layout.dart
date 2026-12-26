import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

const _wideScreen = 600.0;
const _maxContentWidth = 780.0;

/// Whether the screen has room for the navigation on its side: a tablet, or a phone in landscape.
bool isWideScreen(BuildContext context) => MediaQuery.widthOf(context) >= _wideScreen;

double profileBannerHeight(BuildContext context) {
  final screen = MediaQuery.sizeOf(context);
  return min(screen.width / 3, screen.height * 0.4);
}

/// The height that lets a whole picture be seen at once in landscape. Upright, the width already limits it.
double maxMediaHeight(BuildContext context) {
  final screen = MediaQuery.sizeOf(context);
  return screen.width > screen.height ? screen.height * 0.8 : double.infinity;
}

/// Centers a page on wide screens, away from the notch. The page reads its own size in [MediaQuery], and still
/// scrolls when the swipe starts beside it.
class CenteredContent extends StatelessWidget {
  final Widget child;

  const CenteredContent({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surface,
    child: SafeArea(
      top: false,
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = min(constraints.maxWidth, _maxContentWidth);
          final media = MediaQuery.of(context);
          return _TouchableSides(
            child: SizedBox(
              width: width,
              child: MediaQuery(
                data: media.copyWith(size: Size(width, media.size.height)),
                child: child,
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Centers [child], which also gets the touches on its left and right, as if they were on its edge.
class _TouchableSides extends SingleChildRenderObjectWidget {
  const _TouchableSides({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTouchableSides();
}

class _RenderTouchableSides extends RenderPositionedBox {
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final content = child!;
    final left = (content.parentData! as BoxParentData).offset.dx;
    final x = position.dx.clamp(left, left + content.size.width - 1);
    return super.hitTestChildren(result, position: Offset(x, position.dy));
  }
}

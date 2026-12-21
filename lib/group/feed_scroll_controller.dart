import 'package:material_ui/material_ui.dart';

/// Scrolls a feed back to its top, letting the list on screen do it its own way first.
class FeedScrollController extends ScrollController {
  Future<bool> Function({required bool animate})? _scrollListToTop;

  /// Lets the list on screen scroll to its top itself: [scrollListToTop] tells whether it did.
  void register(Future<bool> Function({required bool animate}) scrollListToTop) {
    _scrollListToTop = scrollListToTop;
  }

  void unregister(Future<bool> Function({required bool animate}) scrollListToTop) {
    if (identical(_scrollListToTop, scrollListToTop)) {
      _scrollListToTop = null;
    }
  }

  Future<void> scrollToTop({required bool animate}) async {
    if (await _scrollListToTop?.call(animate: animate) ?? false) return;
    if (!hasClients) return;
    if (!animate) {
      jumpTo(0);
      return;
    }
    await animateTo(0, duration: const Duration(seconds: 1), curve: Curves.easeInOut);
  }
}

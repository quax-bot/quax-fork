import 'package:flutter/rendering.dart';

typedef _LaidOutItem = ({int index, double top, double bottom});

/// Returns the first item whose top is visible. If there is none, returns the item that covers the top of the screen.
int? topItemIndex({required RenderBox viewport, required int anchor, RenderObject? above, RenderObject? below}) =>
    topItem(viewport: viewport, anchor: anchor, above: above, below: below)?.index;

/// The first item whose top is visible, or the item that covers the top of the screen, with its top relative to the
/// top of the [viewport]. The items above the [anchor] are either a lazy list ([above]) or a block built at once.
({int index, double top})? topItem({
  required RenderBox viewport,
  required int anchor,
  RenderObject? above,
  RenderObject? below,
}) {
  final top = viewport.localToGlobal(Offset.zero).dy;
  final bottom = top + viewport.size.height;
  final visible = [
    ...switch (above) {
      RenderSliverMultiBoxAdaptor() => _children(above).map(
        (child) => (index: anchor - 1 - child.index, top: child.top, bottom: child.bottom),
      ),
      _ => _blockChildren(above),
    },
    ..._children(below).map((child) => (index: anchor + child.index, top: child.top, bottom: child.bottom)),
  ].where((child) => child.bottom > top);
  final item = _highest(visible.where((child) => child.top >= top && child.top < bottom)) ?? _highest(visible);
  return item == null ? null : (index: item.index, top: item.top - top);
}

/// The items of a block built at once, top to bottom: a sliver holding a column.
Iterable<_LaidOutItem> _blockChildren(RenderObject? sliver) sync* {
  if (sliver is! RenderSliverSingleBoxAdapter) return;
  final column = sliver.child;
  if (column is! RenderFlex) return;
  var index = 0;
  for (var child = column.firstChild; child != null; child = column.childAfter(child)) {
    final top = child.localToGlobal(Offset.zero).dy;
    yield (index: index++, top: top, bottom: top + child.size.height);
  }
}

_LaidOutItem? _highest(Iterable<_LaidOutItem> items) =>
    items.fold<_LaidOutItem?>(null, (highest, item) => highest == null || item.top < highest.top ? item : highest);

Iterable<_LaidOutItem> _children(RenderObject? sliver) sync* {
  if (sliver is! RenderSliverMultiBoxAdaptor) return;
  for (var child = sliver.firstChild; child != null; child = sliver.childAfter(child)) {
    final top = child.localToGlobal(Offset.zero).dy;
    yield (
      index: (child.parentData as SliverMultiBoxAdaptorParentData).index!,
      top: top,
      bottom: top + child.size.height
    );
  }
}

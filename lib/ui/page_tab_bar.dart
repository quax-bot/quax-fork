import 'package:material_ui/material_ui.dart';

/// The tabs of a page: their names, with a line under the one shown.
class PageTabBar extends StatelessWidget implements PreferredSizeWidget {
  final TabController? controller;
  final List<Widget> labels;
  final ValueChanged<int>? onTap;

  const PageTabBar({super.key, this.controller, required this.labels, this.onTap});

  static const double height = 48;
  static const double _lineHeight = 3;

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TabBar(
      controller: controller,
      onTap: onTap,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      labelPadding: const EdgeInsets.symmetric(horizontal: 12),
      // The same for every tab: a weight that changes during a swipe lays the names out again at each frame
      labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      labelColor: colors.onSurface,
      unselectedLabelColor: colors.onSurfaceVariant,
      indicatorWeight: _lineHeight,
      dividerColor: colors.surfaceContainerHigh,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      tabs: [for (final label in labels) Tab(height: height - _lineHeight, child: label)],
    );
  }
}

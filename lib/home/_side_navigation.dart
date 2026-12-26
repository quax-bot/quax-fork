import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';

/// The navigation of the home screen on wide screens: its pages, and the settings apart at the bottom.
class SideNavigation extends StatelessWidget {
  static const _width = 88.0;

  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final bool showLabels;
  final ValueChanged<int> onDestinationSelected;

  const SideNavigation({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.showLabels,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = DefaultTextStyle.of(context).style.copyWith(fontSize: 12);
    return NavigationRail(
      minWidth: _width,
      groupAlignment: 0,
      scrollable: true,
      labelType: showLabels ? NavigationRailLabelType.all : NavigationRailLabelType.none,
      unselectedLabelTextStyle: label.copyWith(color: colors.onSurfaceVariant),
      selectedLabelTextStyle: label.copyWith(color: colors.onSurface, fontWeight: FontWeight.w700),
      selectedIndex: selectedIndex,
      onDestinationSelected: onDestinationSelected,
      destinations: [
        for (final destination in destinations)
          NavigationRailDestination(
            padding: EdgeInsets.symmetric(vertical: showLabels ? 4 : 8),
            icon: destination.icon,
            selectedIcon: destination.selectedIcon,
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _width - 8),
              child: Text(destination.label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
      ],
      trailingAtBottom: true,
      trailing: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: IconButton(
          icon: const Icon(Icons.settings_outlined),
          tooltip: L10n.of(context).settings,
          onPressed: () => Navigator.pushNamed(context, routeSettings),
        ),
      ),
    );
  }
}

/// Tells the pages of the home screen that [SideNavigation] is beside them.
class BesideNavigation extends InheritedWidget {
  final bool isShown;

  const BesideNavigation({super.key, required this.isShown, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BesideNavigation>()?.isShown ?? false;

  @override
  bool updateShouldNotify(BesideNavigation oldWidget) => isShown != oldWidget.isShown;
}

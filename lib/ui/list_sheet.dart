import 'package:material_ui/material_ui.dart';

/// The height of a row of a popup menu.
const menuItemHeight = 40.0;

/// The padding of a row that ends with a checkbox, whose own margin puts it as far from the edge as the start.
const checkboxRowPadding = EdgeInsetsDirectional.only(start: 16, end: 5);

const listSheetTilePadding = EdgeInsets.symmetric(horizontal: 20);

Future<T?> showListSheet<T>(BuildContext context, WidgetBuilder builder, {bool useRootNavigator = false}) =>
    showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: useRootNavigator,
      builder: (_) => listSheetTiles(builder),
    );

/// Gives the rows of [builder] the size they have in a list sheet.
Widget listSheetTiles(WidgetBuilder builder) => ListTileTheme.merge(
  minTileHeight: 48,
  minVerticalPadding: 8,
  horizontalTitleGap: 12,
  child: Builder(builder: builder),
);

class ListSheet extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final Widget footer;

  const ListSheet({super.key, required this.title, required this.children, required this.footer});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListSheetTitle(title),
          Flexible(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
          const Divider(),
          footer,
        ],
      ),
    );
  }
}

class ListSheetTitle extends StatelessWidget {
  final String title;

  const ListSheetTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
  );
}

/// The choices of a list sheet, which closes with the one picked.
class ListSheetChoices<T> extends StatelessWidget {
  final String title;
  final Map<T, String> choices;
  final T? selected;

  const ListSheetChoices({super.key, required this.title, required this.choices, required this.selected});

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListSheetTitle(title),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (final MapEntry(key: value, value: label) in choices.entries)
                  ListTile(
                    contentPadding: listSheetTilePadding,
                    title: Text(label),
                    selected: value == selected,
                    trailing: value == selected ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.pop(context, value),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

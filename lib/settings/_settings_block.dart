import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/action_row.dart';

/// Settings that go together, on one card.
class SettingsBlock extends StatelessWidget {
  final List<Widget> children;

  const SettingsBlock({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: children),
    ),
  );
}

/// Opens a page or starts an action.
class SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      minTileHeight: 60,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      horizontalTitleGap: 14,
      leading: Icon(icon, color: colors.onSurface),
      title: Text(title, style: rowTitleStyle),
      subtitle: detail == null ? null : Text(detail!, style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
      trailing: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

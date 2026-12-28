import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';

const blueskyIcon = Icons.cloud;

/// Marks a handle as one of Bluesky.
class BlueskyBadge extends StatelessWidget {
  final EdgeInsetsGeometry padding;

  const BlueskyBadge({super.key, this.padding = const EdgeInsetsDirectional.only(start: 4)});

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Icon(blueskyIcon, size: 14, color: const Color(0xFF1185FE), semanticLabel: L10n.of(context).bluesky),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/app_theme.dart';

/// The logo of a network, in the color its brand allows.
class NetworkLogo extends StatelessWidget {
  final IconData logo;
  final double? size;
  final String? semanticLabel;

  const NetworkLogo(this.logo, {super.key, this.size, this.semanticLabel});

  @override
  Widget build(BuildContext context) => Icon(
    logo,
    size: size,
    color: Theme.of(context).colorScheme.networkLogo,
    semanticLabel: semanticLabel,
  );
}

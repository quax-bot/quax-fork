import 'package:material_ui/material_ui.dart';

/// The logo of a network, in black or white: the brands allow no other color beside each other.
class NetworkLogo extends StatelessWidget {
  final IconData logo;
  final double? size;
  final String? semanticLabel;

  const NetworkLogo(this.logo, {super.key, this.size, this.semanticLabel});

  @override
  Widget build(BuildContext context) => Icon(
    logo,
    size: size,
    color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black,
    semanticLabel: semanticLabel,
  );
}

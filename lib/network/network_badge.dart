import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/social_network.dart';

/// Marks a handle as one of [network].
class NetworkBadge extends StatelessWidget {
  final SocialNetwork network;
  final EdgeInsetsGeometry padding;

  const NetworkBadge(this.network, {super.key, this.padding = const EdgeInsetsDirectional.only(start: 4)});

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Icon(network.icon, size: 14, color: network.color, semanticLabel: network.nameIn(L10n.of(context))),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/network_logo.dart';
import 'package:quax/network/social_network.dart';

/// Marks a handle as one of [network]. Nothing for a network that needs no badge.
class NetworkBadge extends StatelessWidget {
  final SocialNetwork? network;
  final EdgeInsetsGeometry padding;

  const NetworkBadge(this.network, {super.key, this.padding = const EdgeInsetsDirectional.only(start: 4)});

  @override
  Widget build(BuildContext context) => switch (network?.logo) {
    null => const SizedBox.shrink(),
    final logo => Padding(
      padding: padding,
      child: NetworkLogo(logo, size: 14, semanticLabel: network?.nameIn(L10n.of(context))),
    ),
  };
}

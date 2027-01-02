import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/network_logo.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/ui/list_sheet.dart';
import 'package:quax/ui/pills.dart';

/// The names of the networks that can be searched, by their keys in the settings.
Map<String, String> networkNames(L10n l10n) => {
  for (final network in searchableNetworks) network.key: network.nameIn(l10n),
};

/// The network picked on the search page. It starts with the one of the settings, and follows it when it changes.
class SearchNetworkModel extends Store<SocialNetwork> {
  final BasePrefService _prefs;

  SearchNetworkModel(this._prefs) : super(_preferred(_prefs)) {
    _prefs.addKeyListener(optionSearchNetwork, _followSettings);
  }

  static SocialNetwork _preferred(BasePrefService prefs) => searchableNetworkNamed(prefs.get(optionSearchNetwork));

  void _followSettings() => pick(_preferred(_prefs));

  void pick(SocialNetwork network) => update(network);

  @override
  Future destroy() {
    _prefs.removeKeyListener(optionSearchNetwork, _followSettings);
    return super.destroy();
  }
}

/// Shows the network searched, and opens the choice of another one.
class SearchNetworkButton extends StatelessWidget {
  final SocialNetwork network;
  final ValueChanged<SocialNetwork> onPicked;

  const SearchNetworkButton({super.key, required this.network, required this.onPicked});

  Future<void> _pick(BuildContext context) async {
    final l10n = L10n.of(context);
    final picked = await showListSheet<String>(
      context,
      (_) => ListSheetChoices(title: l10n.search_network, choices: networkNames(l10n), selected: network.key),
    );
    if (picked != null) onPicked(searchableNetworkNamed(picked));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final name = network.nameIn(l10n);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: IconButton(
        tooltip: '${l10n.search_network} $name',
        style: discStyle(context),
        onPressed: () => _pick(context),
        icon: switch (network.logo) {
          final logo? => NetworkLogo(logo),
          null => ExcludeSemantics(child: Text(name, style: const TextStyle(fontSize: 17))),
        },
      ),
    );
  }
}

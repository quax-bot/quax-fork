import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/ui/list_sheet.dart';
import 'package:quax/ui/pills.dart';

/// The social network a search is sent to.
enum SearchNetwork {
  x,
  bluesky(BlueskyNetwork()),
  mastodon(MastodonNetwork());

  const SearchNetwork([this.source]);

  /// Where the search is sent, null for X.
  final SocialNetwork? source;

  static SearchNetwork named(String? name) => values.asNameMap()[name] ?? x;

  static Map<String, String> namesOf(L10n l10n) => {
    for (final network in values) network.name: network.source?.nameIn(l10n) ?? l10n.x,
  };
}

/// The network picked on the search page. It starts with the one of the settings, and follows it when it changes.
class SearchNetworkModel extends Store<SearchNetwork> {
  final BasePrefService _prefs;

  SearchNetworkModel(this._prefs) : super(_preferred(_prefs)) {
    _prefs.addKeyListener(optionSearchNetwork, _followSettings);
  }

  static SearchNetwork _preferred(BasePrefService prefs) => SearchNetwork.named(prefs.get(optionSearchNetwork));

  void _followSettings() => pick(_preferred(_prefs));

  void pick(SearchNetwork network) => update(network);

  @override
  Future destroy() {
    _prefs.removeKeyListener(optionSearchNetwork, _followSettings);
    return super.destroy();
  }
}

/// Shows the network searched, and opens the choice of another one.
class SearchNetworkButton extends StatelessWidget {
  final SearchNetwork network;
  final ValueChanged<SearchNetwork> onPicked;

  const SearchNetworkButton({super.key, required this.network, required this.onPicked});

  Future<void> _pick(BuildContext context) async {
    final l10n = L10n.of(context);
    final picked = await showListSheet<String>(
      context,
      (_) => ListSheetChoices(
        title: l10n.search_network,
        choices: SearchNetwork.namesOf(l10n),
        selected: network.name,
      ),
    );
    if (picked != null) onPicked(SearchNetwork.named(picked));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: IconButton(
        tooltip: '${l10n.search_network} ${SearchNetwork.namesOf(l10n)[network.name]}',
        style: discStyle(context),
        onPressed: () => _pick(context),
        icon: switch (network.source) {
          null => ExcludeSemantics(child: Text(l10n.x, style: const TextStyle(fontSize: 17))),
          final source => Icon(source.icon, color: source.color),
        },
      ),
    );
  }
}

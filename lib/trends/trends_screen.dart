import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/search/search_arguments.dart';
import 'package:quax/search/search_filter_labels.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_filters_button.dart';
import 'package:quax/search/search_filters_screen.dart';
import 'package:quax/search/search_network.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/search/supported_filters.dart';
import 'package:quax/trends/_list.dart';
import 'package:quax/trends/_settings.dart';
import 'package:quax/trends/_tabs.dart';
import 'package:quax/trends/network_trends_list.dart';
import 'package:quax/ui/page_tab_bar.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/ui/search_field.dart';

class TrendsScreen extends StatefulWidget {
  final ScrollController scrollController;
  final FocusNode focusNode;

  const TrendsScreen({super.key, required this.scrollController, required this.focusNode});

  @override
  State<TrendsScreen> createState() => _TrendsScreenState();
}

class _TrendsScreenState extends State<TrendsScreen> with AutomaticKeepAliveClientMixin<TrendsScreen> {
  @override
  bool get wantKeepAlive => true;
  final TextEditingController _queryController = TextEditingController();
  late final SearchNetworkModel _network = SearchNetworkModel(PrefService.of(context, listen: false));

  @override
  void dispose() {
    _network.destroy();
    _queryController.dispose();
    super.dispose();
  }

  void _openResults(String query, [SearchFilters filters = SearchFilters.none]) => openSearch(
    context,
    SearchArguments(_network.state, null, query: query, filters: filters),
  );

  /// Opens the filters with the operators typed in the bar, then the results once they are set.
  Future<void> _openFilters() async {
    final supported = _network.state.search?.filters ?? SupportedFilters.none;
    final typed = SearchQuery.parse(_queryController.text, appSearchLanguage(), supported);
    final filters = await SearchFiltersScreen.open(context, typed.filters, supported);
    if (filters != null && mounted) {
      _openResults(typed.text, filters);
    }
  }

  void _addLocation() => showModalBottomSheet(context: context, builder: (context) => const TrendsSettings());

  Widget _searchBar(SocialNetwork network) => SearchField(
    controller: _queryController,
    focusNode: widget.focusNode,
    onSubmitted: _openResults,
    trailing: (network.search?.filters.kinds.isNotEmpty ?? false) ? SearchFiltersButton(count: 0, onPressed: _openFilters) : null,
  );

  /// The places X has trends for.
  PreferredSizeWidget _places() => PreferredSize(
    preferredSize: const Size.fromHeight(PageTabBar.height),
    // Carries the line of the tabs on under the button
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.surfaceContainerHigh)),
      ),
      child: Row(
        children: [
          const Expanded(child: TrendsTabBar()),
          DiscButton(icon: Icons.add, label: L10n.of(context).add_location, onPressed: _addLocation),
          const SizedBox(width: 8),
        ],
      ),
    ),
  );

  Widget _page(SocialNetwork network) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 12,
      title: _searchBar(network),
      actions: [SearchNetworkButton(network: network, onPicked: _network.pick)],
      bottom: network.trends is TrendsByPlace ? _places() : null,
    ),
    body: switch (network.trends) {
      null => null,
      TrendsByPlace() => TrendsList(scrollController: widget.scrollController),
      WorldTrends(:final load) => NetworkTrendsList(
        key: ValueKey(network),
        network: network,
        load: load,
        scrollController: widget.scrollController,
      ),
    },
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return ScopedBuilder<SearchNetworkModel, SocialNetwork>(
      store: _network,
      onState: (_, network) => _page(network),
    );
  }
}

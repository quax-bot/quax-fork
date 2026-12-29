import 'package:flutter/widgets.dart';
import 'package:quax/constants.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/search/search_filters.dart';

/// The search to open.
class SearchArguments {
  final SocialNetwork network;

  /// Null for the first tab of the network.
  final SearchTab? initialTab;
  final String? query;
  final SearchFilters filters;
  final bool focusInputOnOpen;

  const SearchArguments(
    this.network,
    this.initialTab, {
    this.query,
    this.filters = SearchFilters.none,
    this.focusInputOnOpen = false,
  });
}

Future<void> openSearch(BuildContext context, SearchArguments arguments) =>
    Navigator.pushNamed(context, routeSearch, arguments: arguments);

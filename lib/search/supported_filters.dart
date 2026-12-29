import 'package:quax/search/search_filters.dart';

/// The filters the searches of a network can apply, among those QuaX knows.
class SupportedFilters {
  final Set<SearchFilterKind> kinds;

  /// Reads a handle of the network, with or without its @. Null when the network cannot have such a handle.
  final String? Function(String text) readHandle;

  const SupportedFilters(this.kinds, {required this.readHandle});

  static const none = SupportedFilters({}, readHandle: _noHandle);

  static String? _noHandle(String _) => null;

  bool supports(ActiveFilter filter) =>
      kinds.contains(filter.kind) &&
      switch (filter) {
        FromFilter(:final account) ||
        ToFilter(:final account) ||
        MentionFilter(:final account) => readHandle(account) != null,
        _ => true,
      };

  /// Those of [filters] the network applies.
  SearchFilters keptOf(SearchFilters filters) => _without(filters, (filter) => !supports(filter));

  /// Those of [filters] the network does not know, such as the ones set for another network.
  SearchFilters ignoredOf(SearchFilters filters) => _without(filters, supports);

  static SearchFilters _without(SearchFilters filters, bool Function(ActiveFilter) dropped) =>
      filters.active.where(dropped).fold(filters, (kept, filter) => kept.without(filter));
}

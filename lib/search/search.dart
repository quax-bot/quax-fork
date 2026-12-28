import 'dart:async';
import 'dart:math';

import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/client/client.dart';
import 'package:quax/community/community.dart';
import 'package:quax/community/community_tile.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/lists/x_list_tile.dart';
import 'package:quax/search/search_filter_chips.dart';
import 'package:quax/search/search_filter_labels.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_filters_button.dart';
import 'package:quax/search/search_filters_screen.dart';
import 'package:quax/search/search_media_grid.dart';
import 'package:quax/search/search_model.dart';
import 'package:quax/search/search_network.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/search_field.dart';
import 'package:quax/ui/banner_tile.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/ui/skeleton_builder.dart';
import 'package:quax/user.dart';
import 'package:quax/ui/kept_alive.dart';
import 'package:quax/ui/page_tab_bar.dart';

/// The tabs of the search results, in the order they are shown.
enum SearchTab {
  top(filterable: true),
  latest(filterable: true),
  media(filterable: true),
  // X ignores the filters when it searches accounts
  people(filterable: false),
  // X only searches lists by their name and description
  lists(filterable: false),
  // X only searches communities by their name and description
  communities(filterable: false);

  const SearchTab({required this.filterable});

  /// Whether the filters of the search apply to the results of this tab.
  final bool filterable;

  static List<SearchTab> of(SearchNetwork network) => switch (network) {
        SearchNetwork.x => values,
        SearchNetwork.bluesky => const [top, latest, media, people],
        SearchNetwork.mastodon => const [latest, media, people],
      };
}

class SearchArguments {
  final SearchNetwork network;
  final SearchTab initialTab;
  final String? query;
  final SearchFilters filters;
  final bool focusInputOnOpen;

  SearchArguments(this.initialTab,
      {this.network = SearchNetwork.x,
      this.query,
      this.filters = SearchFilters.none,
      this.focusInputOnOpen = false});
}

/// The search shown, opened again on another network when the user picks it.
class SearchArgumentsModel extends Store<SearchArguments> {
  SearchArgumentsModel(super.initialState);

  void open(SearchArguments arguments) => update(arguments);
}

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key});

  @override
  State<ResultsScreen> createState() => _SearchedNetworkState();
}

class _SearchedNetworkState extends State<ResultsScreen> {
  late final _search = SearchArgumentsModel(ModalRoute.of(context)!.settings.arguments as SearchArguments);

  @override
  void dispose() {
    _search.destroy();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScopedBuilder<SearchArgumentsModel, SearchArguments>(
        store: _search,
        onState: (_, arguments) => _ResultsScreen(
          key: ValueKey(arguments.network),
          network: arguments.network,
          initialTab: arguments.initialTab,
          query: arguments.query,
          filters: arguments.filters,
          focusInputOnOpen: arguments.focusInputOnOpen,
          onNetworkPicked: _search.open,
        ),
      );
}

class _ResultsScreen extends StatefulWidget {
  final SearchNetwork network;
  final SearchTab initialTab;
  final String? query;
  final SearchFilters filters;
  final bool focusInputOnOpen;

  /// Called with the same search, on the network picked.
  final ValueChanged<SearchArguments> onNetworkPicked;

  const _ResultsScreen(
      {super.key,
      required this.network,
      required this.initialTab,
      this.query,
      this.filters = SearchFilters.none,
      this.focusInputOnOpen = false,
      required this.onNetworkPicked});

  @override
  State<_ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<_ResultsScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _queryController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final String _appLanguage = appSearchLanguage();

  late final List<SearchTab> _tabs = SearchTab.of(widget.network);
  late final TabController _tabController;
  late final SearchTweetsPagination _topTweets;
  late final SearchTweetsPagination _latestTweets;
  late final SearchMediaPagination _mediaResults;
  late final SearchCommunitiesPagination _communities;
  late final SearchListsPagination _lists;
  late final SearchUsersModel _searchUsersModel;
  late final SearchFiltersModel _filters;
  late final SentQuery _sentQuery;

  Timer? _debounce;

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: _tabs.length, vsync: this, initialIndex: max(0, _tabs.indexOf(widget.initialTab)));

    final parsed = _parse(widget.query ?? '');
    final opened = SearchQuery(parsed.text, widget.filters.merge(parsed.filters));
    final initialQuery = _isOnX ? opened.compose(_appLanguage) : opened.text;
    _filters = SearchFiltersModel(opened.filters);
    final source = widget.network.source;
    final searchPosts = source?.searchPosts ?? searchPostsOfX;
    final searchUsers = source?.searchUsers ?? Twitter.searchUsers;
    _topTweets = SearchTweetsPagination(product: 'Top', search: searchPosts, initialQuery: initialQuery);
    _latestTweets = SearchTweetsPagination(product: 'Latest', search: searchPosts, initialQuery: initialQuery);
    _mediaResults = SearchMediaPagination(search: searchPosts, initialQuery: initialQuery);
    _communities = SearchCommunitiesPagination(initialQuery: opened.text);
    _lists = SearchListsPagination(initialQuery: opened.text);
    _searchUsersModel = SearchUsersModel(searchUsers);

    _queryController.text = opened.text;
    _sentQuery = SentQuery(initialQuery);
    _queryController.addListener(_onQueryChanged);
    _tabController.addListener(_loadPeopleIfShown);

    // TODO: Focussing makes the selection go to the start?!

    _loadPeopleIfShown();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    _focusNode.dispose();
    _tabController.dispose();
    _topTweets.dispose();
    _latestTweets.dispose();
    _mediaResults.dispose();
    _communities.dispose();
    _lists.dispose();
    _searchUsersModel.destroy();
    _filters.destroy();
    _sentQuery.destroy();
    super.dispose();
  }

  bool get _isOnX => widget.network == SearchNetwork.x;

  /// Reads the filters of X typed in [text]. The other networks get the text as typed.
  SearchQuery _parse(String text) => _isOnX ? SearchQuery.parse(text, _appLanguage) : SearchQuery(text.trim());

  /// What is sent to the network: the bar text, with the operators typed in it, and the filters.
  String _effectiveQuery() {
    if (!_isOnX) return _queryController.text.trim();
    final typed = _parse(_queryController.text);
    return SearchQuery(typed.text, _filters.state.merge(typed.filters)).compose(_appLanguage);
  }

  void _onQueryChanged() {
    if (_effectiveQuery() == _sentQuery.state) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 750), _dispatchQuery);
  }

  void _dispatchQuery() {
    _debounce?.cancel();
    if (!mounted) return;
    final query = _effectiveQuery();
    if (query == _sentQuery.state) return;
    _sentQuery.update(query);
    _topTweets.updateQuery(query);
    _latestTweets.updateQuery(query);
    _mediaResults.updateQuery(query);
    final words = _parse(_queryController.text).text;
    _communities.updateQuery(words);
    _lists.updateQuery(words);
    _loadPeopleIfShown();
  }

  /// Loads the accounts found if their tab is the one shown.
  void _loadPeopleIfShown() {
    if (_tabs[_tabController.index] == SearchTab.people) {
      _searchUsersModel.load(_parse(_queryController.text).text);
    }
  }

  /// Moves the operators typed in the bar to the filters, so only the words stay in the bar.
  void _moveTypedFilters() {
    final typed = _parse(_queryController.text);
    if (typed.filters.active.isNotEmpty) {
      _filters.set(_filters.state.merge(typed.filters));
      _queryController.text = typed.text;
    }
    _dispatchQuery();
  }

  Future<void> _openFilters() async {
    _moveTypedFilters();
    final edited = await SearchFiltersScreen.open(context, _filters.state);
    if (edited != null) {
      _filters.set(edited);
      _dispatchQuery();
    }
  }

  /// Shows the same words on [network]. The filters are kept for when the user comes back to X.
  void _openOn(SearchNetwork network) {
    if (network == widget.network) return;
    final typed = _parse(_queryController.text);
    widget.onNetworkPicked(SearchArguments(
      _tabs[_tabController.index],
      network: network,
      query: typed.text,
      filters: _filters.state.merge(typed.filters),
    ));
  }

  void _removeFilter(ActiveFilter filter) {
    _filters.remove(filter);
    _dispatchQuery();
  }

  Widget _filtersButton() {
    return ScopedBuilder<SearchFiltersModel, SearchFilters>(
      store: _filters,
      onState: (_, filters) => SearchFiltersButton(count: filters.active.length, onPressed: _openFilters),
    );
  }

  Widget _followButton() {
    return ValueListenableBuilder(
      valueListenable: _queryController,
      builder: (context, _, _) => ScopedBuilder<SearchFiltersModel, SearchFilters>(
        store: _filters,
        onState: (_, _) =>
            FollowButton(subscription: SearchSubscription(id: _effectiveQuery(), createdAt: DateTime.now())),
      ),
    );
  }

  /// Shows [child] only on the tabs whose results the filters apply to.
  Widget _whenFilterable(Widget child) => ListenableBuilder(
        listenable: _tabController,
        builder: (context, _) => _isOnX && _tabs[_tabController.index].filterable ? child : const SizedBox.shrink(),
      );

  Widget _filterChips() {
    return ScopedBuilder<SearchFiltersModel, SearchFilters>(
      store: _filters,
      onState: (_, filters) => filters.active.isEmpty
          ? const SizedBox.shrink()
          : SearchFilterChips(filters: filters, onRemoved: _removeFilter, onTap: _openFilters),
    );
  }

  String _tabName(SearchTab tab) {
    final l10n = L10n.of(context);
    return switch (tab) {
      SearchTab.top => l10n.search_tab_top,
      SearchTab.latest => l10n.search_tab_latest,
      SearchTab.media => l10n.media,
      SearchTab.people => l10n.search_tab_people,
      SearchTab.lists => l10n.search_tab_lists,
      SearchTab.communities => l10n.search_tab_communities,
    };
  }

  Widget _tweets(SearchTweetsPagination pagination) => PaginatedTweetList(
        feed: pagination.feed,
        loadPage: pagination.loadPage,
        username: null,
        firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_search_results,
        newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        emptyMessage: L10n.of(context).no_results,
      );

  Widget _results(SearchTab tab) => switch (tab) {
        SearchTab.top => _tweets(_topTweets),
        SearchTab.latest => _tweets(_latestTweets),
        SearchTab.media => SearchMediaGrid(model: _mediaResults),
        SearchTab.people => _UserSearchResultList(store: _searchUsersModel, onRetry: _searchUsersModel.reload),
        SearchTab.lists => PagedResults<XList>(
          controller: _lists.pagingController,
          itemBuilder: (context, list) => XListTile(list: list),
          skeleton: const BannerTileSkeleton(),
          errorPrefix: (l10n) => l10n.unable_to_load_the_search_results,
        ),
        SearchTab.communities => PagedResults<Community>(
          controller: _communities.pagingController,
          itemBuilder: (context, community) => CommunityTile(community: community),
          skeleton: const BannerTileSkeleton(),
          errorPrefix: (l10n) => l10n.unable_to_load_the_search_results,
        ),
      };

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      // Needed as we're nesting Scaffolds, which causes Flutter to calculate keyboard height incorrectly
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 12,
        title: SearchField(
          controller: _queryController,
          focusNode: _focusNode,
          onSubmitted: (_) => _moveTypedFilters(),
          onBack: () => Navigator.pop(context),
          trailing: _whenFilterable(_filtersButton()),
        ),
        actions: [
          _whenFilterable(Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: _followButton())),
          SearchNetworkButton(network: widget.network, onPicked: _openOn),
        ],
        bottom: FullWidthTabBar(controller: _tabController, names: _tabs.map(_tabName).toList()),
      ),
      body: TweetContextScope(
        // The chips scroll away with the results, so hiding them does not resize the list under the finger
        child: ExtendedNestedScrollView(
          onlyOneScrollInBody: true,
          floatHeaderSlivers: true,
          headerSliverBuilder: (context, _) => [
            // The header asserts when its render child changes, as when the first chip appears
            SliverFloatingHeader(child: SizedBox(width: double.infinity, child: _whenFilterable(_filterChips()))),
          ],
          body: ScopedBuilder<SentQuery, String>(
            store: _sentQuery,
            onState: (_, query) => TabBarView(
              // Closes the tabs kept, or each of them would send the new search to X
              key: ValueKey(query),
              controller: _tabController,
              children: [for (final tab in _tabs) KeptAlive(child: _results(tab))],
            ),
          ),
        ),
      ),
    );
  }
}

class _UserSearchResultList extends StatelessWidget {
  final SearchUsersModel store;
  final VoidCallback onRetry;

  const _UserSearchResultList({required this.store, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return SkeletonBuilder<SearchUsersModel, List<UserWithExtra>>(
      store: store,
      onLoading: (_) => const SkeletonPage(UserTileSkeleton()),
      onError: (_, error) => FullPageErrorWidget(
        error: error,
        stackTrace: null,
        prefix: (l10n) => l10n.unable_to_load_the_search_results,
        onRetry: onRetry,
      ),
      onState: (_, items) {
        if (items.isEmpty) {
          return Center(child: Text(L10n.of(context).no_results));
        }
        return ListView.builder(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          itemCount: items.length,
          itemBuilder: (context, index) {
            return UserTile(user: UserSubscription.fromUser(items[index]));
          },
        );
      },
    );
  }
}

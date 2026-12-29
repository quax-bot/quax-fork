import 'package:flutter_triple/flutter_triple.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:quax/client/client.dart';
import 'package:quax/community/community.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/profile/media_grid/media_grid_item.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/utils/paging.dart';

/// The last search sent to the network.
class SentQuery extends Store<String> {
  SentQuery(super.initialState);
}

/// The posts found for a search, whose query can change.
class SearchPostsPagination {
  final PostLoader Function(String query) _search;
  final TweetFeedController feed = TweetFeedController();
  String _query;
  late PostLoader _load = _loaderOf(_query);

  SearchPostsPagination(this._search, {String initialQuery = ''}) : _query = initialQuery;

  PostLoader _loaderOf(String query) => query.isEmpty ? (_) async => PostPage.empty : _search(query);

  Future<PostPage> loadPage(String? cursor) => _load(cursor);

  void updateQuery(String newQuery) {
    if (newQuery == _query) return;
    _query = newQuery;
    _load = _loaderOf(newQuery);
    feed.controller.refresh();
  }

  void dispose() => feed.dispose();
}

/// A paged list of search results whose query can change, like the Media tab.
class SearchPagination<T> {
  late final CursorPagingController<String, T> _paging = CursorPagingController((cursor) => _load(cursor));
  final CursorPageFetcher<String, T> Function(String query) _search;
  String _query;
  late CursorPageFetcher<String, T> _load = _loaderOf(_query);

  SearchPagination(this._search, {String initialQuery = ''}) : _query = initialQuery;

  PagingController<int, T> get pagingController => _paging.pagingController;

  CursorPageFetcher<String, T> _loaderOf(String query) =>
      query.isEmpty ? (_) async => (items: <T>[], nextCursor: null) : _search(query);

  void updateQuery(String newQuery) {
    if (newQuery == _query) return;
    _query = newQuery;
    _load = _loaderOf(newQuery);
    _paging.pagingController.refresh();
  }

  void dispose() => _paging.dispose();
}

class SearchMediaPagination extends SearchPagination<MediaGridItem> {
  SearchMediaPagination(NetworkSearch search, {super.initialQuery})
    : super((query) => search.posts(query, SearchTab.media).mediaPages);
}

class SearchCommunitiesPagination extends SearchPagination<Community> {
  SearchCommunitiesPagination({super.initialQuery})
    : super(
        (query) =>
            (cursor) => Twitter.searchCommunities(query, cursor: cursor),
      );
}

class SearchListsPagination extends SearchPagination<XList> {
  SearchListsPagination({super.initialQuery})
    : super(
        (query) =>
            (cursor) => Twitter.searchLists(query, cursor: cursor),
      );
}

/// The people found for a search.
class SearchUsersModel extends Store<List<Author>> {
  final Future<List<Author>> Function(String query) _fetch;

  SearchUsersModel(this._fetch) : super([]) {
    // Until the first search
    setLoading(true);
  }

  String? _query;
  bool _failed = false;

  /// Loads the people found for [query], unless they are already loaded.
  Future<void> load(String query) async {
    if (query == _query && !_failed) return;
    _query = query;
    await reload();
  }

  /// Loads the people found for the last query again.
  Future<void> reload() async {
    final query = _query ?? '';
    _failed = false;
    // The people of the last query would show until the new ones load
    setLoading(true);
    await execute(() => _search(query));
  }

  Future<List<Author>> _search(String query) async {
    if (query.isEmpty) return [];
    try {
      return await _fetch(query);
    } catch (_) {
      // A search replaced meanwhile does not count
      if (query == _query) _failed = true;
      rethrow;
    }
  }
}

class SearchFiltersModel extends Store<SearchFilters> {
  SearchFiltersModel([super.initialState = SearchFilters.none]);

  void set(SearchFilters filters) => update(filters);

  void remove(ActiveFilter filter) => update(state.without(filter));
}

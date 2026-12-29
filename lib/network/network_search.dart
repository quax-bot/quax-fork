import 'package:quax/network/post_loader.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';

/// The tabs of the search results, in the order they are shown.
enum SearchTab {
  top(filterable: true),
  latest(filterable: true),
  media(filterable: true),
  // X ignores the filters when it searches accounts, and only searches lists and communities by their name and description
  people(filterable: false),
  lists(filterable: false),
  communities(filterable: false);

  const SearchTab({required this.filterable});

  /// Whether the filters of the search apply to the results of this tab.
  final bool filterable;
}

/// How a network searches.
abstract class NetworkSearch {
  const NetworkSearch();

  /// Those of [SearchTab] it can fill, one at least. A search opens on the first one.
  List<SearchTab> get tabs;

  /// Whether a query can hold the filters QuaX knows. A search that can is worth following too.
  bool get hasFilters => false;

  /// The search that finds the quotes of [post]. Null when the network has none.
  String? quotesOf(Post post) => null;

  /// The search that finds the posts of [author]. Null when the network has none.
  String? postsOf(Author author) => null;

  PostLoader posts(String query, SearchTab tab);

  Future<List<Author>> accounts(String query);
}

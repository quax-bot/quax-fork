import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/supported_filters.dart';

final xFilters = SupportedFilters(
  SearchFilterKind.values.toSet().difference(const {SearchFilterKind.trend}),
  readHandle: _readHandle,
);

final _handlePattern = RegExp(r'^@?(\w{1,50})$');

String? _readHandle(String text) => _handlePattern.firstMatch(text)?.group(1);

class XSearch extends NetworkSearch {
  const XSearch();

  @override
  List<SearchTab> get tabs => SearchTab.values;

  @override
  SupportedFilters get filters => xFilters;

  @override
  bool get canFollow => true;

  @override
  String quotesOf(Post post) => '(${quotesTerms(post.id).join(' OR ')})';

  @override
  String postsOf(Author author) => 'from:@${author.handle}';

  @override
  PostLoader posts(String query, SearchTab tab) => (cursor) async {
    try {
      final page = await Twitter.searchPosts(query, product: _productOf(tab), cursor: cursor);
      return PostPage(page.conversations, nextCursor: page.nextCursor, error: _typedSearchError(page.error));
    } on XApiError catch (error, stackTrace) {
      Error.throwWithStackTrace(_typedSearchError(error)!, stackTrace);
    }
  };

  @override
  Future<List<Author>> accounts(String query) => Twitter.searchUsers(query);

  /// The name X gives to a tab of posts.
  static String _productOf(SearchTab tab) => switch (tab) {
    SearchTab.latest => 'Latest',
    SearchTab.media => 'Media',
    _ => 'Top',
  };
}

/// The user typed the search: when X refuses to run it, the query is at fault, not QuaX.
Object? _typedSearchError(Object? error) =>
    error is XApiError && error.isRejectedSearch ? RejectedSearchException(error) : error;

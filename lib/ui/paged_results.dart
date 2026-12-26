import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/utils/paging.dart';

/// A list that loads its items page by page, with an error card when a page fails.
class PagedResults<T> extends StatelessWidget {
  final PagingController<int, T> controller;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Widget skeleton;

  /// The outline of the whole first page, by default [skeleton] over and over.
  final Widget? firstPageSkeleton;
  final ErrorPrefix errorPrefix;

  /// By default the same as [errorPrefix].
  final ErrorPrefix? newPageErrorPrefix;
  final String? errorScreenName;

  /// By default, tells there are no results.
  final String? emptyMessage;

  const PagedResults({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.skeleton,
    this.firstPageSkeleton,
    required this.errorPrefix,
    this.newPageErrorPrefix,
    this.errorScreenName,
    this.emptyMessage,
  });

  @override
  Widget build(BuildContext context) {
    return PagingListener<int, T>(
      controller: controller,
      builder: (context, state, fetchNextPage) => FadeFromSkeleton(
        loading: state.status == PagingStatus.loadingFirstPage,
        child: PagedListView<int, T>(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          state: state,
          fetchNextPage: fetchNextPage,
          addAutomaticKeepAlives: false,
          builderDelegate: PagedChildBuilderDelegate(
            itemBuilder: (context, item, index) => itemBuilder(context, item),
            firstPageProgressIndicatorBuilder: (_) => firstPageSkeleton ?? SkeletonPage(skeleton),
            newPageProgressIndicatorBuilder: (_) => LoadingSkeleton(child: skeleton),
            firstPageErrorIndicatorBuilder: (context, error) => FullPageErrorWidget(
              error: pagingErrorOf(error)?.error,
              stackTrace: pagingErrorOf(error)?.stackTrace,
              prefix: errorPrefix,
              screenName: errorScreenName,
              onRetry: fetchNextPage,
            ),
            newPageErrorIndicatorBuilder: (context, error) => ErrorCard(
              error: pagingErrorOf(error)?.error,
              stackTrace: pagingErrorOf(error)?.stackTrace,
              prefix: newPageErrorPrefix ?? errorPrefix,
              screenName: errorScreenName,
              onRetry: fetchNextPage,
            ),
            noItemsFoundIndicatorBuilder: (context) => Center(child: Text(emptyMessage ?? L10n.of(context).no_results)),
          ),
        ),
      ),
    );
  }
}

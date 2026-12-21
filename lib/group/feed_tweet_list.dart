import 'dart:math';

import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/group/feed_refresh_controller.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/new_posts_pill.dart';
import 'package:quax/group/refresh/background_refresh_error_cards.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/group/unrelated_tweets_warning.dart';
import 'package:quax/release_notes/release_notes_banner.dart';
import 'package:quax/release_notes/release_notes_model.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/top_item.dart';
import 'package:quax/ui/errors.dart';

/// How close to the bottom of the list the next page starts loading, in posts.
const _loadMoreAhead = 5;

/// The list of a feed: its cache on screen, rebuilt by a pull or the pill, never sending a request but for next pages.
class FeedTweetList extends StatefulWidget {
  final ShownFeedModel model;
  final Widget? header;
  final String emptyMessage;

  /// The post to open the list on, when the user keeps the feed position.
  final String? initialTopItem;
  final ValueChanged<String>? onTopItemChanged;

  const FeedTweetList({
    super.key,
    required this.model,
    required this.emptyMessage,
    this.header,
    this.initialTopItem,
    this.onTopItemChanged,
  });

  @override
  State<FeedTweetList> createState() => _FeedTweetListState();
}

class _FeedTweetListState extends State<FeedTweetList> {
  final GlobalKey<RefreshIndicatorState> _refreshKey = GlobalKey<RefreshIndicatorState>();
  final GlobalKey _aboveKey = GlobalKey();
  final GlobalKey _belowKey = GlobalKey();
  final Key _centerKey = UniqueKey();
  FeedRefreshController? _refreshController;
  FeedScrollController? _scrollController;

  /// Index of the post laid out first, the newer ones above it built only once scrolled to.
  int _anchor = 0;
  bool _anchorPlaced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrollController = context.read<FeedScrollController?>();
    if (!identical(scrollController, _scrollController)) {
      _scrollController?.unregister(_moveAnchorToTop);
      _scrollController = scrollController?..register(_moveAnchorToTop);
    }
    final refreshController = context.read<FeedRefreshController?>();
    if (!identical(refreshController, _refreshController)) {
      _refreshController?.unregister(_showRefresh);
      _refreshController = refreshController?..register(_showRefresh);
    }
  }

  @override
  void dispose() {
    _refreshController?.unregister(_showRefresh);
    _scrollController?.unregister(_moveAnchorToTop);
    super.dispose();
  }

  Future<void> _moveAnchorToTop() async {
    if (_anchor == 0) return;
    setState(() => _anchor = 0);
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _showRefresh() async => _refreshKey.currentState?.show();

  /// Builds the list again from the cache, with no request, and shows its newest post at the top.
  Future<void> _rebuild() async {
    final releaseNotes = context.read<ReleaseNotesModel?>();
    await widget.model.rebuild();
    releaseNotes?.hide();
    if (!mounted) return;
    await _moveAnchorToTop();
    await _scrollController?.scrollToTop(animate: false);
  }

  bool _onScrollEnd(ScrollEndNotification notification) {
    final viewport = notification.context?.findRenderObject();
    if (notification.depth != 0 || widget.onTopItemChanged == null || viewport is! RenderBox) return false;
    // Waits for the layout of the last scroll
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportTopItem(viewport));
    WidgetsBinding.instance.ensureVisualUpdate();
    return false;
  }

  void _reportTopItem(RenderBox viewport) {
    if (!mounted || !viewport.attached) return;
    final index = topItemIndex(
      viewport: viewport,
      anchor: _anchor,
      above: _aboveKey.currentContext?.findRenderObject(),
      below: _belowKey.currentContext?.findRenderObject(),
    );
    final posts = widget.model.feed.shown;
    if (index != null && index < posts.length) widget.onTopItemChanged?.call(posts[index].id);
  }

  @override
  Widget build(BuildContext context) {
    return ScopedBuilder<ShownFeedModel, ShownFeedView>(
      store: widget.model,
      onState: (context, view) {
        // The list opens once it is built from the cache
        if (view.feed.generation == 0) return const Center(child: CircularProgressIndicator());
        _placeAnchorOnce(view.feed.shown);
        return Stack(
          children: [
            RefreshIndicator(
              key: _refreshKey,
              onRefresh: _rebuild,
              child: NotificationListener<ScrollEndNotification>(
                onNotification: _onScrollEnd,
                child: _scrollView(view),
              ),
            ),
            NewPostsPill(count: view.feed.pillCount, onTap: _rebuild),
          ],
        );
      },
    );
  }

  /// Opens the list on the post kept, or at the top when it is no longer listed.
  void _placeAnchorOnce(List<TweetChain> posts) {
    if (_anchorPlaced) return;
    _anchorPlaced = true;
    _anchor = max(0, posts.indexWhere((chain) => chain.id == widget.initialTopItem));
  }

  Widget _scrollView(ShownFeedView view) {
    final posts = view.feed.shown;
    if (posts.isEmpty) return _EmptyFeed(view: view, chunks: widget.model.chunks, emptyMessage: widget.emptyMessage);
    // The list can shrink before the anchor is reset
    final anchor = _anchor < posts.length ? _anchor : 0;
    final warnUnrelated =
        view.hasUnrelatedPosts &&
        !(PrefService.of(context).get<bool>(optionDisableWarningsForUnrelatedPostsInFeed) ?? false);
    final top = [
      if (widget.header case final header?) SliverToBoxAdapter(child: header),
      if (warnUnrelated) const SliverToBoxAdapter(child: UnrelatedTweetsWarning()),
      const SliverToBoxAdapter(child: ReleaseNotesBanner()),
    ];
    return CustomScrollView(
      // Everything before the center is laid out above it: the cards of errors show up without moving the posts
      center: _centerKey,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: BackgroundRefreshErrorCards(chunks: widget.model.chunks)),
        if (anchor > 0) ...[
          ...top,
          SliverList.builder(
            key: _aboveKey,
            itemCount: anchor,
            itemBuilder: (context, index) => _post(posts[anchor - 1 - index]),
          ),
        ],
        SliverMainAxisGroup(
          key: _centerKey,
          slivers: [
            if (anchor == 0) ...top,
            SliverPadding(
              padding: EdgeInsets.only(top: 4, bottom: MediaQuery.of(context).padding.bottom),
              sliver: SliverList.builder(
                key: _belowKey,
                itemCount: posts.length - anchor + 1,
                itemBuilder: (context, index) => _below(view, anchor + index),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// The post at [index], or the bottom of the list past the last one.
  Widget _below(ShownFeedView view, int index) {
    final posts = view.feed.shown;
    if (index >= posts.length - _loadMoreAhead && view.feed.hasMore && view.bottomError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.model.loadMore());
    }
    if (index < posts.length) return _post(posts[index]);
    return _BottomOfFeed(view: view, onRetry: widget.model.loadMore);
  }

  Widget _post(TweetChain chain) =>
      TweetConversation(id: chain.id, tweets: chain.tweets, username: null, isPinned: chain.isPinned);
}

/// The loading or the error of the next page, at the bottom of the list.
class _BottomOfFeed extends StatelessWidget {
  final ShownFeedView view;
  final VoidCallback onRetry;

  const _BottomOfFeed({required this.view, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final error = view.bottomError;
    if (error != null) {
      return ErrorCard(
        error: error,
        stackTrace: null,
        prefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        onRetry: onRetry,
      );
    }
    if (!view.loadingMore) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

/// An empty list: loading while the refresh can still load a chunk never loaded, otherwise its errors or a message.
class _EmptyFeed extends StatelessWidget {
  final ShownFeedView view;
  final List<FeedChunk> chunks;
  final String emptyMessage;

  const _EmptyFeed({required this.view, required this.chunks, required this.emptyMessage});

  @override
  Widget build(BuildContext context) {
    final refresh = context.read<BackgroundRefreshModel?>();
    if (refresh == null) return _content(context, const BackgroundRefreshState());
    return ScopedBuilder<BackgroundRefreshModel, BackgroundRefreshState>(
      store: refresh,
      onState: (context, state) => _content(context, state),
    );
  }

  Widget _content(BuildContext context, BackgroundRefreshState refresh) {
    final hashes = view.feed.hashes;
    // X may have answered a chunk with no post, which leaves nothing in the cache: only the refresh knows
    final neverLoaded = refresh.known
        ? hashes.where(refresh.neverLoaded.contains)
        : hashes.where((hash) => !view.feed.positions.containsKey(hash));
    final loading = neverLoaded.any((hash) => !refresh.unloadable.contains(hash));
    final failed = refresh.accountErrors.isNotEmpty || hashes.any(refresh.chunkErrors.containsKey);
    final guestError = refresh.guestError;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (failed)
          BackgroundRefreshErrorCards(chunks: chunks)
        else if (guestError != null)
          ErrorCard(error: guestError, stackTrace: null, prefix: (l10n) => l10n.unable_to_load_the_tweets_for_the_feed)
        else
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(emptyMessage, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}

import 'dart:math';

import 'package:flutter/rendering.dart';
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

/// Past this many new posts above the post at the top, the pill jumps to the top rather than animate.
const maxPostsToAnimate = 30;

const double _postsTopPadding = 4;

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

class _FeedTweetListState extends State<FeedTweetList> with SingleTickerProviderStateMixin {
  final GlobalKey<RefreshIndicatorState> _refreshKey = GlobalKey<RefreshIndicatorState>();
  final GlobalKey _aboveKey = GlobalKey();
  final GlobalKey _belowKey = GlobalKey();
  final GlobalKey _viewportKey = GlobalKey();
  final GlobalKey _topEdgeKey = GlobalKey();
  late final AnimationController _toNewest = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  // A new key at each move of the anchor: the list kept would correct the scroll with the offsets of its old children
  Key _centerKey = UniqueKey();
  // The posts above the anchor are built at once after a tap on the pill, so that their height is exact
  bool _aboveBuiltAtOnce = false;
  // Its last frame included, as the ticker stops before it tells it
  bool _goingUpToNewest = false;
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
      _scrollController?.unregister(_scrollListToTop);
      _scrollController = scrollController?..register(_scrollListToTop);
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
    _scrollController?.unregister(_scrollListToTop);
    _toNewest.dispose();
    super.dispose();
  }

  /// Lays the list out from post [index], under a new center key, the posts above it built at once or lazily.
  void _moveAnchor(int index, {bool builtAtOnce = false}) => setState(() {
    _anchor = index;
    _aboveBuiltAtOnce = builtAtOnce;
    _centerKey = UniqueKey();
  });

  bool get _animationsEnabled => !(PrefService.of(context, listen: false).get<bool>(optionDisableAnimations) ?? false);

  /// F48: the tab and the arrow do what the pill does when it shows. A list opened on the post kept that never went back
  /// to the top jumps there, one moved by the pill scrolls up. Tells whether it scrolled the list.
  Future<bool> _scrollListToTop({required bool animate}) async {
    if (widget.model.feed.pillCount > 0) {
      await _showNewPosts(animate: animate);
      return true;
    }
    if (_anchor == 0) return false;
    final inner = _inner;
    if (animate && _aboveBuiltAtOnce && inner != null) {
      await _scrollUpToNewest(inner);
    } else {
      await _jumpToTop();
    }
    return true;
  }

  ScrollController? get _inner {
    final inner = PrimaryScrollController.maybeOf(context);
    return inner != null && inner.hasClients ? inner : null;
  }

  /// F47: builds the list again and, when the post at the top is still listed with at most [maxPostsToAnimate] posts
  /// above it, keeps it at its pixel and scrolls up to the newest post. Otherwise shows the newest post at once.
  Future<void> _showNewPosts({required bool animate}) async {
    _toNewest.stop(canceled: true);
    final shownBefore = widget.model.feed.shown;
    await _rebuildFromCache();
    if (!mounted) return;
    // Measured on the list still on screen, laid out before the rebuild
    final kept = _topPost(shownBefore);
    final index = kept == null ? -1 : widget.model.feed.shown.indexWhere((chain) => chain.id == kept.id);
    final inner = _inner;
    if (!animate || index < 0 || index > maxPostsToAnimate || inner == null) return _jumpToTop();
    // Still the newest post: nothing above it to lay out
    if (index == 0) return _scrollUpToNewest(inner);
    _moveAnchor(index, builtAtOnce: true);
    // In the same call as the move of the anchor, before the next frame draws, and without a scroll, which would move
    // the floating bar of the feed's NestedScrollView
    inner.position.correctPixels(-kept!.top);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted && inner.hasClients) await _scrollUpToNewest(inner);
  }

  /// The outer scroll of the feed's NestedScrollView, which floats its bar, when the list is in one.
  ScrollPosition? get _outer {
    final outer = _scrollController;
    if (outer == null || outer.positions.length != 1) return null;
    return identical(outer.position, _inner?.position) ? null : outer.position;
  }

  /// How much of the floating bar above the feed shows.
  double get _barShown => _outer == null ? 0 : _outer!.maxScrollExtent - _outer!.pixels;

  /// The post at the top of the list laid out from [posts], and its top on the screen.
  ({String id, double top})? _topPost(List<TweetChain> posts) {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox) return null;
    final item = topItem(
      viewport: viewport,
      anchor: _anchor,
      above: _aboveKey.currentContext?.findRenderObject(),
      below: _belowKey.currentContext?.findRenderObject(),
    );
    if (item == null || item.index >= posts.length) return null;
    return (id: posts[item.index].id, top: item.top);
  }

  /// Scrolls up to the top of the list, aiming at it as it is laid out on each frame, and shows the floating bar again
  /// on the way. Then lays the list out from its newest post, unless the user took the list back on the way.
  Future<void> _scrollUpToNewest(ScrollController inner) async {
    // A second tap on the way up lets the first one go on
    if (_goingUpToNewest) return;
    // The first frame hides the floating bar of the feed: the list starts lower by the part of it that showed
    final start = inner.offset - _barShown;
    final bar = _barHeight;
    final curve = CurvedAnimation(parent: _toNewest, curve: Curves.easeInOut);
    void follow() {
      if (!inner.hasClients) return;
      final top = inner.position.minScrollExtent;
      final offset = start + (top - bar - start) * curve.value;
      // Past the top of the list, the rest of the way shows the bar
      if (offset >= top || bar == 0) return inner.jumpTo(max(offset, top));
      _scrollController?.jumpTo(offset - top + bar);
    }

    _toNewest.addListener(follow);
    _goingUpToNewest = true;
    try {
      await _toNewest.forward(from: 0).orCancel;
    } on TickerCanceled {
      return;
    } finally {
      _goingUpToNewest = false;
      _toNewest.removeListener(follow);
      curve.dispose();
    }
    if (!mounted) return;
    _layOutFromTop();
    _reportTopItemLater();
  }

  double get _barHeight => _outer == null ? 0 : _outer!.maxScrollExtent - _outer!.minScrollExtent;

  /// Lays the list out from its newest post again, without moving it.
  void _layOutFromTop() {
    final edge = _topEdgeKey.currentContext?.findRenderObject();
    final inner = _inner;
    if (_anchor == 0 || edge is! RenderSliver || inner == null) return;
    final pixels = inner.position.pixels;
    _moveAnchor(0);
    // Set without a scroll, which would move the floating bar of the feed's NestedScrollView
    inner.position.correctPixels(pixels + edge.constraints.precedingScrollExtent);
  }

  /// Lays the list out from its newest post again once scrolled to its top, so that scrolling back up animates.
  void _layOutFromTopOnceThere(ScrollMetrics metrics) {
    final edge = _topEdgeKey.currentContext?.findRenderObject();
    if (edge is RenderSliver && metrics.pixels <= -edge.constraints.precedingScrollExtent) _layOutFromTop();
  }

  Future<void> _jumpToTop() async {
    _toNewest.stop(canceled: true);
    if (_anchor != 0) {
      _moveAnchor(0);
      // The top of the list moves with the anchor
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final controller = _scrollController;
    if (controller != null && controller.hasClients) controller.jumpTo(0);
  }

  Future<void> _showRefresh() async => _refreshKey.currentState?.show();

  Future<void> _rebuildFromCache() async {
    final releaseNotes = context.read<ReleaseNotesModel?>();
    await widget.model.rebuild();
    releaseNotes?.hide();
  }

  /// Builds the list again from the cache, with no request, and shows its newest post at the top.
  Future<void> _rebuild() async {
    await _rebuildFromCache();
    if (mounted) await _jumpToTop();
  }

  bool _onScrollStart(ScrollStartNotification notification) {
    if (notification.dragDetails != null) _toNewest.stop(canceled: true);
    return false;
  }

  bool _onScrollEnd(ScrollEndNotification notification) {
    // The way up to the newest post ends its own way
    if (notification.depth != 0 || _goingUpToNewest) return false;
    _layOutFromTopOnceThere(notification.metrics);
    _reportTopItemLater();
    return false;
  }

  /// Tells the post at the top once the list is laid out.
  void _reportTopItemLater() {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (widget.onTopItemChanged == null || viewport is! RenderBox) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportTopItem(viewport));
    WidgetsBinding.instance.ensureVisualUpdate();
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
              child: NotificationListener<ScrollStartNotification>(
                onNotification: _onScrollStart,
                child: NotificationListener<ScrollEndNotification>(
                  onNotification: _onScrollEnd,
                  child: _scrollView(view),
                ),
              ),
            ),
            NewPostsPill(count: view.feed.pillCount, onTap: () => _showNewPosts(animate: _animationsEnabled)),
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
      // Above the newest post only, so that the list keeps its heights when laid out from another post
      const SliverToBoxAdapter(child: SizedBox(height: _postsTopPadding)),
    ];
    return CustomScrollView(
      key: _viewportKey,
      // Everything before the center is laid out above it: the cards of errors show up without moving the posts
      center: _centerKey,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: BackgroundRefreshErrorCards(chunks: widget.model.chunks)),
        if (anchor > 0) ...[
          SliverToBoxAdapter(key: _topEdgeKey),
          ...top,
          if (_aboveBuiltAtOnce)
            SliverToBoxAdapter(
              key: _aboveKey,
              child: Column(children: posts.take(anchor).map(_post).toList()),
            )
          else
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
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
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

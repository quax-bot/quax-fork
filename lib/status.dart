import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/status_arguments.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/tweet/unavailable_tweet.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/paging.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

class StatusScreen extends StatelessWidget {
  const StatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final arguments = ModalRoute.of(context)!.settings.arguments as StatusScreenArguments;

    return _StatusScreen(
      // Another post is another conversation
      key: ValueKey(arguments.id),
      arguments: arguments,
    );
  }
}

class _StatusScreen extends StatefulWidget {
  final StatusScreenArguments arguments;

  const _StatusScreen({super.key, required this.arguments});

  @override
  State<_StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<_StatusScreen> {
  StatusScreenArguments get _arguments => widget.arguments;

  late final PostLoader _load = networkOf(_arguments.id)?.thread(_arguments.id) ?? (_) async => PostPage.empty;
  late final CursorPagingController<String, Conversation> _paging;
  PagingController<int, Conversation> get _pagingController => _paging.pagingController;
  final _scrollController = AutoScrollController();

  bool _firstLoadStarted = false;

  @override
  void initState() {
    super.initState();

    _paging = CursorPagingController<String, Conversation>(_fetchPage);
    // While the instant preview is shown the PagedListView isn't mounted, so we
    // rebuild to swap it in as soon as the first page (or an error) arrives.
    _pagingController.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _pagingController.removeListener(_onControllerChanged);
    _paging.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  bool get _showingPreview {
    final state = _pagingController.value;
    return _arguments.initialPost != null && !state.hasFetched && state.error == null;
  }

  void _maybeStartFirstLoad() {
    if (_firstLoadStarted) return;
    final state = _pagingController.value;
    if (state.hasFetched || state.error != null) return;
    _firstLoadStarted = true;
    // Deferred: we're called from build() and fetchNextPage() mutates the
    // controller synchronously, which would setState() mid-build via our listener.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pagingController.fetchNextPage();
    });
  }

  void _scrollToFocalTweet(List<Conversation> conversations) {
    // Find the conversation holding the opened tweet. Ancestors arrive as earlier
    // conversations, so index 0 means there's nothing above it (a top-level tweet,
    // already at the top) — leave the view and highlight alone.
    final index = conversations.indexWhere((one) => one.posts.any((post) => post.id == _arguments.id));
    if (index <= 0) return;
    // Defer one frame: the instant preview is still on screen here; the
    // PagedListView (and its scroll controller) only mounts after the rebuild
    // triggered by the new items. scrollToIndex then handles lazy-list scrolling.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scrollController.hasClients) return;
      await _scrollController.scrollToIndex(index, preferPosition: AutoScrollPosition.begin);
      await _scrollController.highlight(index);
    });
  }

  void _openFocalTweetMedia(List<Conversation> conversations) {
    final post = conversations.expand((one) => one.posts).firstWhereOrNull((post) => post.id == _arguments.id)?.shown;
    if (post == null || post.media.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.push(
        context,
        MediaViewRoute(
          builder: (context) => TweetMediaView(
            initialIndex: _arguments.initialMediaIndex.clamp(0, post.media.length - 1),
            media: post.media,
            username: post.author.handle,
            tweetId: post.id,
          ),
        ),
      );
    });
  }

  Future<CursorPage<String, Conversation>> _fetchPage(String? cursor) async {
    final page = await _load.pages(cursor);
    // On the first page, anchor the view on the opened post
    if (cursor == null) {
      _scrollToFocalTweet(page.items);
      if (_arguments.openMediaFullScreen) _openFocalTweetMedia(page.items);
    }
    return page;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: TweetContextScope(
        child: _showingPreview ? _buildPreview(context) : _buildConversation(context),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    _maybeStartFirstLoad();
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      children: [
        TweetConversation(
          Conversation.of(_arguments.initialPost!),
          openedId: _arguments.id,
          articleLoading: true,
          initialMediaIndex: _arguments.initialMediaIndex,
        ),
        const TweetSeparator(),
        const NextTweetsSkeleton(),
      ],
    );
  }

  Widget _buildConversation(BuildContext context) {
    return PagingListener<int, Conversation>(
      controller: _pagingController,
      builder: (context, state, fetchNextPage) => PagedListView<int, Conversation>.separated(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        state: state,
        fetchNextPage: fetchNextPage,
        separatorBuilder: (_, _) => const TweetSeparator(),
        scrollController: _scrollController,
        shrinkWrap: true,
        builderDelegate: pagedBuilderDelegate(
          itemBuilder: (context, conversation, index) {
            return AutoScrollTag(
              key: ValueKey(conversation.id),
              controller: _scrollController,
              index: index,
              builder: (context, highlight) => _Highlighted(
                highlight: highlight,
                child: conversation.id == _arguments.id && conversation.posts.first.isUnavailable
                    ? _buildUnavailable(conversation.posts.first.text)
                    : TweetConversation(
                        conversation,
                        openedId: _arguments.id,
                        initialMediaIndex: _arguments.initialMediaIndex,
                      ),
              ),
            );
          },
          firstPageSkeleton: const LoadingSkeleton(child: TweetsSkeleton()),
          newPageSkeleton: const NextTweetsSkeleton(),
          firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweet,
          newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_replies,
          onRetry: fetchNextPage,
          empty: _buildUnavailable(PostText.empty),
        ),
      ),
    );
  }

  /// The opened post, which its network does not show. Its author is known when it was opened from a link or a quote
  Widget _buildUnavailable(PostText reason) => UnavailableTweetCard(
    post: Post.unavailable(
      _arguments.id,
      reason: reason,
      author: Author(id: '', name: '', handle: _arguments.handle ?? ''),
    ),
  );
}

/// Covers [child] with a light tint while [highlight] runs.
class _Highlighted extends StatelessWidget {
  final Animation<double> highlight;
  final Widget child;

  const _Highlighted({required this.highlight, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBoxTransition(
    position: DecorationPosition.foreground,
    decoration: DecorationTween(
      begin: const BoxDecoration(),
      end: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)),
    ).animate(highlight),
    child: child,
  );
}

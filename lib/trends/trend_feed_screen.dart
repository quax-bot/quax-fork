import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/tweet/timeline_pagination.dart';
import 'package:quax/tweet/tweet_context_scope.dart';

/// The posts of a trend that has a feed of its own.
class TrendFeedScreen extends StatefulWidget {
  final String name;
  final PostLoader load;

  const TrendFeedScreen({super.key, required this.name, required this.load});

  @override
  State<TrendFeedScreen> createState() => _TrendFeedScreenState();
}

class _TrendFeedScreenState extends State<TrendFeedScreen> {
  late final _posts = TimelinePagination(widget.load);

  @override
  void dispose() {
    _posts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.name)),
    body: TweetContextScope(
      child: PaginatedTweetList(
        feed: _posts.feed,
        loadPage: _posts.loadPage,
        firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
        newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        emptyMessage: L10n.of(context).no_results,
        onRefresh: () async {},
      ),
    ),
  );
}

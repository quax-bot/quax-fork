import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/tweet/tweet_context_scope.dart';

/// The posts of a feed of Bluesky, such as the one of a trend.
class BlueskyFeedScreen extends StatefulWidget {
  final String name;
  final String uri;

  const BlueskyFeedScreen({super.key, required this.name, required this.uri});

  @override
  State<BlueskyFeedScreen> createState() => _BlueskyFeedScreenState();
}

class _BlueskyFeedScreenState extends State<BlueskyFeedScreen> {
  final _feed = TweetFeedController();

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  Future<TweetPageResult> _loadPage(String? cursor) async {
    final page = await Bluesky.getFeed(widget.uri, cursor: cursor);
    return (chains: page.chains, nextCursor: page.chains.isEmpty ? null : page.cursorBottom);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.name)),
    body: TweetContextScope(
      child: PaginatedTweetList(
        feed: _feed,
        loadPage: _loadPage,
        username: null,
        firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
        newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        emptyMessage: L10n.of(context).no_results,
      ),
    ),
  );
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/tweet/tweet_context_scope.dart';

class ForYouTweets extends StatefulWidget {
  final TweetFeedController feed;

  const ForYouTweets(this.feed, {super.key});

  @override
  State<ForYouTweets> createState() => _ForYouTweetsState();
}

class _ForYouTweetsState extends State<ForYouTweets> with AutomaticKeepAliveClientMixin<ForYouTweets> {
  late final PostLoader _load = endingWhenSparse((cursor) => Twitter.getHomePosts(cursor: cursor));
  late final StreamSubscription<void> _accountsChanges;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _accountsChanges = accountsChanged.listen((_) => _loadOnceLoggedIn());
  }

  @override
  void dispose() {
    _accountsChanges.cancel();
    super.dispose();
  }

  void _loadOnceLoggedIn() {
    if (widget.feed.items.isEmpty) widget.feed.controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TweetContextScope(
      child: PaginatedTweetList(
        feed: widget.feed,
        loadPage: _load,
        onRefresh: () async {},
        firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
        newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        emptyMessage: L10n.of(context).unable_to_load_the_tweets_for_the_feed,
      ),
    );
  }
}

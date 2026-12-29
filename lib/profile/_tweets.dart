import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/utils/paging.dart';

/// The posts of [author] that [load] gives.
class ProfileTweets extends StatefulWidget {
  final Author author;
  final PostLoader load;

  const ProfileTweets({super.key, required this.author, required this.load});

  @override
  State<ProfileTweets> createState() => _ProfileTweetsState();
}

class _ProfileTweetsState extends State<ProfileTweets> with AutomaticKeepAliveClientMixin<ProfileTweets> {
  late final _paging = CursorPagingController<String, Conversation>(widget.load.pages);

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _paging.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: () async => _paging.pagingController.refresh(),
      child: PagedResults<Conversation>(
        controller: _paging.pagingController,
        itemBuilder: (_, conversation) => TweetConversation(conversation, profileId: widget.author.id),
        separator: const TweetSeparator(),
        skeleton: const TweetsSkeleton(count: 2),
        firstPageSkeleton: const TweetsSkeletonPage(),
        errorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
        newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        profileUrl: profileUrlOf(widget.author),
        emptyMessage: L10n.of(context).could_not_find_any_tweets_by_this_user,
      ),
    );
  }
}

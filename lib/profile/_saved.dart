import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/home/_saved.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/paging.dart';
import 'package:provider/provider.dart';

class ProfileSaved extends StatefulWidget {
  final UserWithExtra user;

  const ProfileSaved({super.key, required this.user});

  @override
  State<ProfileSaved> createState() => _ProfileSavedState();
}

class _ProfileSavedState extends State<ProfileSaved> {
  late final CursorPagingController<int, SavedTweet> _paging;

  @override
  void initState() {
    super.initState();
    _paging = CursorPagingController<int, SavedTweet>(_loadTweets);
  }

  @override
  void dispose() {
    _paging.dispose();
    super.dispose();
  }

  // Saved tweets are a single, non-paginated page (nextCursor always null).
  Future<CursorPage<int, SavedTweet>> _loadTweets(int? cursor) async {
    var model = context.read<SavedTweetModel>();
    await model.listSavedTweets();

    final saved = model.state.where((tweet) => tweet.user == widget.user.idStr).toList();
    return (items: saved, nextCursor: null);
  }

  @override
  Widget build(BuildContext context) => PagedResults<SavedTweet>(
    controller: _paging.pagingController,
    itemBuilder: (_, saved) => SavedTweetTile(id: saved.id, content: saved.content),
    skeleton: const TweetsSkeleton(count: 2),
    firstPageSkeleton: const TweetsSkeletonPage(),
    errorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
    errorScreenName: widget.user.screenName,
    emptyMessage: L10n.of(context).you_have_not_saved_any_tweets_yet,
  );
}

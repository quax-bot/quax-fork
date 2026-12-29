import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/home/_saved.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/post/author.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton_builder.dart';

/// The posts of [author] that are saved.
class ProfileSaved extends StatefulWidget {
  final Author author;

  const ProfileSaved({super.key, required this.author});

  @override
  State<ProfileSaved> createState() => _ProfileSavedState();
}

class _ProfileSavedState extends State<ProfileSaved> {
  late final _savedTweets = context.read<SavedTweetModel>();

  Widget _list(BuildContext context, List<SavedTweet> saved) => CustomScrollView(
    slivers: [
      if (saved.isEmpty)
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: Text(L10n.of(context).you_have_not_saved_any_tweets_yet)),
        )
      else
        SliverPadding(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          sliver: SliverList.separated(
            itemCount: saved.length,
            separatorBuilder: (_, _) => const TweetSeparator(),
            itemBuilder: (_, index) => SavedTweetTile(id: saved[index].id, content: saved[index].content),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => SkeletonBuilder<SavedTweetModel, List<SavedTweet>>(
    store: _savedTweets,
    onLoading: (_) => const TweetsSkeletonPage(),
    onError: (_, error) => FullPageErrorWidget(
      error: error,
      stackTrace: null,
      prefix: (l10n) => l10n.unable_to_load_the_tweets,
      profileUrl: profileUrlOf(widget.author),
      onRetry: _savedTweets.listSavedTweets,
    ),
    onState: (context, tweets) => _list(context, tweets.where((tweet) => tweet.user == widget.author.id).toList()),
  );
}

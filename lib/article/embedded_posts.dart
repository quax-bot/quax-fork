import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/_card_frame.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/unavailable_tweet.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/ui/skeleton_builder.dart';
import 'package:quax/utils/loaded_store.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// The posts embedded in an article, by id. They load once, together, when the article first shows one.
typedef EmbeddedPostsStore = LoadedStore<Map<String, TweetWithCard>>;

class EmbeddedPost extends StatelessWidget {
  final String id;

  const EmbeddedPost(this.id, {super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.read<EmbeddedPostsStore>();
    return SkeletonBuilder<EmbeddedPostsStore, Map<String, TweetWithCard>>(
      store: store,
      onLoading: (_) => const _PostSkeleton(),
      onError: (_, error) => ErrorCard(
        error: error,
        stackTrace: null,
        prefix: (l10n) => l10n.unable_to_load_the_tweet,
        onRetry: store.load,
      ),
      onState: (_, posts) => switch (posts[id]) {
        final post? => TweetTile(tweet: post, addSeparator: false, isQuotedTweet: true),
        null => UnavailableTweetCard(id: id, margin: attachmentMargin),
      },
    );
  }
}

class _PostSkeleton extends StatelessWidget {
  const _PostSkeleton();

  @override
  Widget build(BuildContext context) => AttachmentBlock(
    padding: const EdgeInsets.all(12),
    child: LoadingSkeleton(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [Text(BoneMock.name), Text(BoneMock.chars(120))],
      ),
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/post/post.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/unavailable_tweet.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/ui/skeleton_builder.dart';
import 'package:quax/utils/loaded_store.dart';
import 'package:skeletonizer/skeletonizer.dart';

typedef PostsByIdLoader = Future<Map<String, Post>> Function(List<String> ids);

class _EmbeddedPostsStore extends LoadedStore<Map<String, Post>> {
  final List<String> ids;

  _EmbeddedPostsStore(this.ids, PostsByIdLoader load) : super(const {}, () => load(ids));
}

/// Loads the posts embedded in an article once, together, when [child] first shows an [EmbeddedPost].
class EmbeddedPosts extends StatelessWidget {
  final List<String> ids;
  final PostsByIdLoader load;
  final Widget child;

  const EmbeddedPosts({super.key, required this.ids, required this.load, required this.child});

  @override
  Widget build(BuildContext context) =>
      Provider(create: (_) => _EmbeddedPostsStore(ids, load)..load(), dispose: (_, store) => store.destroy(), child: child);
}

class EmbeddedPost extends StatelessWidget {
  final String id;

  const EmbeddedPost(this.id, {super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.read<_EmbeddedPostsStore>();
    return SkeletonBuilder<_EmbeddedPostsStore, Map<String, Post>>(
      store: store,
      onLoading: (_) => const _PostSkeleton(),
      // All the posts failed together: one card is enough
      onError: (_, error) => id != store.ids.first
          ? const SizedBox.shrink()
          : ErrorCard(
              error: error,
              stackTrace: null,
              prefix: (l10n) => l10n.unable_to_load_the_tweet,
              onRetry: store.load,
            ),
      onState: (_, posts) => switch (posts[id]) {
        final post? => TweetTile(tweet: post, isQuotedTweet: true),
        null => UnavailableTweetCard(post: Post.unavailable(id), margin: attachmentMargin),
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

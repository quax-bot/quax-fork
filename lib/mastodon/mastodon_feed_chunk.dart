import 'package:quax/database/entities.dart';
import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/mastodon/mastodon_latest_posts.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/mastodon/mastodon_parser.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/conversation.dart';

/// The latest posts of one Mastodon account, which has no search to share.
class MastodonFeedChunk extends FeedChunk {
  final Subscription account;
  final FeedOptions options;

  const MastodonFeedChunk(this.account, this.options);

  @override
  SocialNetwork get network => const MastodonNetwork();

  @override
  String get key => '${account.id}:${options.includeReplies}:${options.includeReposts}';

  @override
  String get label => account.name;

  @override
  Future<PostPage> load(String? cursor) async {
    final (:includeReplies, :includeReposts) = options;
    final page = cursor == null
        ? await MastodonLatestPosts.load(account.id, includeReplies: includeReplies, includeReposts: includeReposts)
        : parseMastodonPage(
            await Mastodon.getLatestStatuses(
              account.id,
              includeReplies: includeReplies,
              includeReposts: includeReposts,
              cursor: cursor,
            ),
          );
    return page.withoutDeadEnd(cursor);
  }
}

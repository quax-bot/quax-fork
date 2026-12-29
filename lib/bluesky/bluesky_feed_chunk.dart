import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/utils/iterables.dart';

/// The latest posts of Bluesky accounts. They have pages once the user logged in to Bluesky, and a single one otherwise.
class BlueskyFeedChunk extends FeedChunk {
  final List<Subscription> accounts;
  final bool includeReplies;
  final bool hasPages;

  const BlueskyFeedChunk(this.accounts, {required this.includeReplies, this.hasPages = false});

  @override
  SocialNetwork get network => const BlueskyNetwork();

  List<String> get ids => accounts.map((account) => account.id).toList();

  @override
  String get key => 'bluesky:$includeReplies:$hasPages:${ids.join(',')}';

  @override
  String get label => accounts.map((account) => account.name).join(', ');

  @override
  Future<PostPage> load(String? cursor) async {
    if (!hasPages) return Bluesky.searchLatestPosts(ids, includeReplies: includeReplies);
    final page = await Bluesky.searchLatestPage(ids, includeReplies: includeReplies, cursor: cursor);
    return page.withoutDeadEnd(cursor);
  }
}

/// Without an account, one chunk holds them all: it can tell how far back the posts of all of them go.
List<BlueskyFeedChunk> blueskyChunksOf(
  List<Subscription> accounts, {
  required bool includeReplies,
  required bool hasPages,
}) => accounts.isEmpty
    ? const []
    : accounts
          .slices(hasPages ? maxBlueskyAuthors : accounts.length)
          .map((some) => BlueskyFeedChunk(some, includeReplies: includeReplies, hasPages: hasPages))
          .toList();

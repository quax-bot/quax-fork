import 'package:http/http.dart' as http;
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/unrelated_tweets.dart';
import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/mastodon/mastodon_latest_posts.dart';

/// Asks X, or the network of [chunk], for its page at [cursor], the first one without, and does not store it. A page that
/// leads nowhere has no next cursor.
Future<TweetStatus> fetchChunkPage(
  FeedChunk chunk,
  String? cursor, {
  Future<http.Response> Function(Uri uri)? send,
}) async {
  final page = await _askChunkPage(chunk, cursor, send);
  final next = page.cursorBottom;
  final leadsNowhere = page.chains.isEmpty || next == '' || next == cursor;
  return leadsNowhere ? TweetStatus(chains: page.chains, cursorBottom: null, cursorTop: null, error: page.error) : page;
}

Future<TweetStatus> _askChunkPage(FeedChunk chunk, String? cursor, Future<http.Response> Function(Uri uri)? send) =>
    switch (chunk) {
      SearchFeedChunk(:final query) => Twitter.searchTweets(query, cursor: cursor, send: send),
      CommunityFeedChunk(:final community) =>
        Twitter.getCommunityTweets(community.id, cursor: cursor, ranking: CommunityRanking.latest, send: send),
      BlueskyFeedChunk(:final ids, :final includeReplies, hasPages: true) =>
        Bluesky.searchLatestPage(ids, includeReplies: includeReplies, cursor: cursor),
      BlueskyFeedChunk(:final ids, :final includeReplies) =>
        Bluesky.searchLatestPosts(ids, includeReplies: includeReplies),
      MastodonFeedChunk(:final account, :final includeReplies, :final includeReposts) => cursor == null
          ? MastodonLatestPosts.load(account.id, includeReplies: includeReplies, includeReposts: includeReposts)
          : Mastodon.getLatestPosts(
              account.id,
              includeReplies: includeReplies,
              includeReposts: includeReposts,
              cursor: cursor,
            ),
    };

/// The endpoint the pages of [chunk] are asked for on. X counts its quota.
String endpointOf(FeedChunk chunk) => switch (chunk) {
      SearchFeedChunk() => searchTimelinePath,
      CommunityFeedChunk() => communityTweetsPath,
      BlueskyFeedChunk() => blueskySearchMethod,
      MastodonFeedChunk() => 'accounts/statuses',
    };

/// Whether [page] holds posts of accounts the chunk does not search.
bool containsUnrelatedTweets(FeedChunk chunk, TweetStatus page) => switch (chunk) {
      SharedSearchFeedChunk(:final subscriptions) => feedContainsUnrelatedTweets(page, subscriptions),
      // Anyone in the community can post there
      CommunityFeedChunk() => false,
      // A list shows its members, who need not be followed in the group
      ListFeedChunk() => false,
      NetworkFeedChunk() => false,
    };

import 'package:http/http.dart' as http;
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/unrelated_tweets.dart';

/// Asks X for one page of [chunk], without storing it.
Future<TweetStatus> fetchChunkPage(FeedChunk chunk, String? cursor, {Future<http.Response> Function(Uri uri)? send}) =>
    switch (chunk) {
      SearchFeedChunk(:final query) => Twitter.searchTweets(query, cursor: cursor, send: send),
      CommunityFeedChunk(:final community) =>
        Twitter.getCommunityTweets(community.id, cursor: cursor, ranking: CommunityRanking.latest, send: send),
    };

/// The endpoint the pages of [chunk] are asked for on, which X counts the quota of.
String endpointOf(FeedChunk chunk) => switch (chunk) {
      SearchFeedChunk() => searchTimelinePath,
      CommunityFeedChunk() => communityTweetsPath,
    };

/// Whether [page] holds posts of accounts the chunk does not search.
bool containsUnrelatedTweets(FeedChunk chunk, TweetStatus page) => switch (chunk) {
      SharedSearchFeedChunk(:final subscriptions) => feedContainsUnrelatedTweets(page, subscriptions),
      // Anyone in the community can post there
      CommunityFeedChunk() => false,
      // A list shows its members, who need not be followed in the group
      ListFeedChunk() => false,
    };

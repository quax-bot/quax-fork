import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/conversation_order.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/search/search_filter_labels.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/utils/json.dart';

/// The trends of Bluesky. The posts of each one are in a feed of its own, which a filter shows:
/// a search of its name finds few.
List<Trend> parseBlueskyTrends(Json body) => jsonObjects(body['trends']).map(_parseTrend).nonNulls.toList();

Trend? _parseTrend(Json trend) {
  final name = trend['displayName'] as String?;
  final feedUri = blueskyFeedUriOf(trend['link'] as String? ?? '');
  if (name == null || feedUri == null) return null;
  return Trend(
    name: name,
    postCount: trend['postCount'] as int?,
    search: SearchQuery('', SearchFilters(trend: (id: feedUri, name: name))),
  );
}

/// The id of the feed whose page is /profile/did:plc:…/feed/….
String? blueskyFeedUriOf(String link) => switch (Uri.tryParse(link)?.pathSegments) {
  ['profile', final did, 'feed', final key] => 'at://$did/app.bsky.feed.generator/$key',
  _ => null,
};

// The feed of a trend stops at 150 posts
const _pagesOfTrend = 3;

/// The posts of the feed [feedUri] of a trend that [query] finds. Bluesky sends the most popular first, and searches
/// nothing in a feed, so all of it is loaded to be sorted or filtered.
PostLoader blueskyTrendPosts(String feedUri, SearchQuery query, SearchTab tab) {
  Future<PostPage> popular(String? cursor) => Bluesky.getFeed(feedUri, cursor: cursor);
  final isFiltered = query.text.isNotEmpty || query.filters.active.length > 1;
  if (!isFiltered && tab != SearchTab.latest) return popular;
  return popular.sortedBy(count: _pagesOfTrend, (posts) {
    final found = posts.where((conversation) => _isFound(conversation.posts.first, query));
    return tab == SearchTab.latest ? sortNewestFirst(found) : found.toList();
  });
}

bool _isFound(Post post, SearchQuery query) {
  final filters = query.filters;
  final language = filters.languageCode(appSearchLanguage());
  return _hasWords(post.text.plain.toLowerCase(), query) &&
      _hasAny(filters.hashtags, post.text.parts.whereType<TagPart>().map((part) => part.tag)) &&
      _hasAny(filters.fromAccounts, [post.author.handle]) &&
      _hasAny(filters.mentions, post.text.parts.whereType<MentionPart>().map((part) => part.handle)) &&
      (language == null || _languageOf(post) == language) &&
      (filters.replies == ContentFilter.include ||
          (post.replyTo != null) == (filters.replies == ContentFilter.only)) &&
      (filters.media != MediaFilter.videos || post.media.any((media) => media is Video)) &&
      _isBetween(post.createdAt, filters.since, filters.until);
}

bool _hasWords(String text, SearchQuery query) {
  bool has(String word) => text.contains(word.toLowerCase());
  final words = query.text.replaceAll('"', ' ').split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
  final SearchFilters(:anyWords, :noneWords) = query.filters;
  return words.every(has) && (anyWords.isEmpty || anyWords.any(has)) && !noneWords.any(has);
}

/// Whether [found] holds one of [wanted], if there is any.
bool _hasAny(List<String> wanted, Iterable<String> found) {
  final lowercase = found.map((value) => value.toLowerCase()).toSet();
  return wanted.isEmpty || wanted.any((value) => lowercase.contains(value.toLowerCase()));
}

/// The language of [post] as the filters write it, which know a single Norwegian.
String? _languageOf(Post post) => switch (post.language?.split('-').first) {
  'nb' || 'nn' => 'no',
  final code => code,
};

bool _isBetween(DateTime? date, DateTime? since, DateTime? until) =>
    (since == null || date != null && !date.isBefore(since)) && (until == null || date != null && date.isBefore(until));

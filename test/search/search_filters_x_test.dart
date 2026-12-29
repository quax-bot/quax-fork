import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_search.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_query.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';

String? _rawQuery(Fixture fixture) => Uri.parse(fixture.sourceUrl).queryParameters['q'];

/// The posts X found for [rawQuery], every recorded page included.
List<Post> _found(String rawQuery) =>
    fixturesOf('SearchTimeline')
        .where((fixture) => _rawQuery(fixture) == rawQuery)
        .expand((page) => postsOf(parsePostSearch(page.body).conversations))
        .where((post) => !post.isUnavailable)
        .toList();

/// A repost has the text of the post it shares.
Iterable<T> _partsOf<T extends TextPart>(Post post) => post.shown.text.parts.whereType<T>();

/// The words of a post as X matches them: Hot-reload is the phrase hot reload.
String _text(Post post) => post.shown.text.plain.toLowerCase().replaceAll(
  RegExp(r'[^\p{L}\p{N}]+', unicode: true),
  ' ',
);

/// X also searches the body of a linked article, which the timeline leaves out.
bool _linksArticle(Post post) => _partsOf<LinkPart>(post).any((link) => link.url.contains('/i/article/'));

bool _isFrom(Post post, List<String> accounts) =>
    accounts.any((account) => post.author.handle.toLowerCase() == account.toLowerCase());

bool _hasMedia<T extends Media>(Post post) => post.media.any((media) => media is T);

bool _hasLink(Post post) => _partsOf<LinkPart>(post).isNotEmpty;

/// A count can drop once X indexed the post, when a reply is deleted or a like taken back.
bool _nearlyAtLeast(int? count, int minimum) => (count ?? 0) >= minimum * 0.8;

/// Shown in every report, passed or not, and as a warning of the run on GitHub Actions.
void _warn(String message) =>
    // ignore: avoid_print
    print(Platform.environment['GITHUB_ACTIONS'] == 'true' ? '::warning title=Expected failure::$message' : message);

String? _quotedId(Post post) => post.attachments.whereType<Quote>().firstOrNull?.post.id;

void _expectEvery(String rawQuery, String filter, bool Function(Post post) matches) {
  final posts = _found(rawQuery);
  expect(posts, isNotEmpty, reason: 'X should find posts for $rawQuery');
  for (final post in posts) {
    expect(matches(post), isTrue, reason: 'Post ${post.id} should be $filter, as $rawQuery asks');
  }
}

void main() {
  test('Should read every recorded filtered search back into the same query', () {
    final queries = fixturesOf('SearchTimeline')
        .where((fixture) => fixture.scenario.startsWith('Search filter'))
        .map(_rawQuery)
        .nonNulls
        .toSet();

    expect(queries, isNotEmpty, reason: 'The filtered searches should be recorded');
    for (final raw in queries) {
      expect(
        SearchQuery.parse(raw, 'fr', xFilters).compose('fr'),
        raw,
        reason: 'The app should send X the very query the website sent for $raw',
      );
    }
  });

  test('Should only find posts with images for filter:images', () {
    _expectEvery('from:FlutterDev filter:images', 'a post with an image', (post) => _hasMedia<Photo>(post));
  });

  test('Should only find posts with a video for filter:videos', () {
    _expectEvery(
      'from:FlutterDev filter:videos',
      'a post with a video',
      (post) => _hasMedia<Video>(post),
    );
  });

  test('Should only find replies for filter:replies', () {
    _expectEvery('from:FlutterDev filter:replies', 'a reply', (post) => post.replyTo?.postId != null);
  });

  test('Should only find posts with a link for filter:links', () {
    _expectEvery('from:FlutterDev filter:links', 'a post with a link', _hasLink);
  });

  test('Should only find posts without a link for -filter:links, as an expected failure', () {
    _warn(
      'Expected failure, to check again after each capture: X answers -filter:links with long posts whose link sits '
      'past the part it shows in timelines, such as 2133259384113295650.',
    );
    expect(
      () => _expectEvery('from:FlutterDev -filter:links', 'a post without a link', (post) => !_hasLink(post)),
      throwsA(isA<TestFailure>()),
      reason: 'X leaves out every post with a link again: drop the expected failure of this test',
    );
  });

  test('Should only find posts in French for lang:fr', () {
    _expectEvery('flutter lang:fr', 'in French', (post) => post.language == 'fr');
  });

  test('Should only find posts between the two dates for since: and until:', () {
    _expectEvery('from:FlutterDev since:2025-01-01 until:2025-07-01', 'from the first half of 2025', (post) {
      final date = post.createdAt!.toUtc();
      return !date.isBefore(DateTime.utc(2025, 1, 1)) && date.isBefore(DateTime.utc(2025, 7, 2));
    });
  });

  test('Should only find posts with enough engagement for min_replies:, min_faves: and min_retweets:', () {
    _expectEvery('from:FlutterDev min_replies:5 min_faves:50 min_retweets:10', 'popular enough', (post) {
      return _nearlyAtLeast(post.counts.replies, 5) &&
          _nearlyAtLeast(post.counts.likes, 50) &&
          _nearlyAtLeast(post.counts.reposts, 10);
    });
  });

  test('Should find no replies and no reposts in a list for -filter:replies and -filter:retweets', () {
    _expectEvery(
      'list:1273859202318864390 -filter:replies -filter:retweets',
      'neither a reply nor a repost',
      (post) => post.replyTo?.postId == null && post.repostOf == null,
    );
  });

  test('Should find the replies and reposts of a list for include:nativeretweets', () {
    final found = _found('list:1273859202318864390 include:nativeretweets');

    expect(found.where((post) => post.repostOf != null), isNotEmpty,
        reason: 'A group that shows reposts should get the reposts of the list members');
    expect(found.where((post) => post.replyTo?.postId != null), isNotEmpty,
        reason: 'A group that shows replies should get the replies of the list members');
  });

  test('Should only find replies to the account for to:', () {
    _expectEvery(
      'to:FlutterDev',
      'a reply to @FlutterDev',
      (post) => post.replyTo?.handle?.toLowerCase() == 'flutterdev',
    );
  });

  test('Should only find posts that mention the account for @', () {
    _expectEvery('@FlutterDev', 'a post mentioning @FlutterDev', (post) {
      return _partsOf<MentionPart>(post).any((mention) => mention.handle.toLowerCase() == 'flutterdev') ||
          _partsOf<TagPart>(post).any((hashtag) => hashtag.tag.toLowerCase() == 'flutterdev') ||
          post.replyTo?.handle?.toLowerCase() == 'flutterdev' ||
          _isFrom(post, ['FlutterDev']);
    });
  });

  test('Should only find posts with the exact phrase, one of the words and none of the excluded ones', () {
    _expectEvery('"hot reload" (flutter OR dart) -kotlin', 'about hot reload without Kotlin', (post) {
      final text = _text(post);
      return (text.contains('hot reload') || _linksArticle(post)) && !text.contains('kotlin');
    });
  });

  test('Should only find posts with one of the hashtags', () {
    _expectEvery('(#Flutter OR #Dart) from:FlutterDev', 'tagged #Flutter or #Dart', (post) {
      final tags = _partsOf<TagPart>(post).map((hashtag) => hashtag.tag.toLowerCase());
      return tags.contains('flutter') || tags.contains('dart');
    });
  });

  test('Should apply every filter of a combined search', () {
    const raw = 'dart (from:FlutterDev OR from:dart_lang) lang:en -filter:replies filter:links since:2025-01-01';
    _expectEvery(raw, 'an English post with a link, not a reply, by one of the accounts, since 2025', (post) {
      return _isFrom(post, ['FlutterDev', 'dart_lang']) &&
          post.language == 'en' &&
          post.replyTo?.postId == null &&
          _hasLink(post) &&
          !post.createdAt!.toUtc().isBefore(DateTime.utc(2025, 1, 1));
    });
  });

  test('Should only find quotes of the post for the quotes filter', () {
    const quotedId = '2026390853309063292';
    final raw = SearchQuery('', SearchFilters(quotedTweetId: quotedId)).compose('fr');

    expect(_found(raw).length, greaterThan(40), reason: 'Each of the three recorded pages should bring quotes');
    _expectEvery(raw, 'a quote of $quotedId', (post) => _quotedId(post) == quotedId);
  });
}

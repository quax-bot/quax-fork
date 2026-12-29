import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_search.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/utils/json.dart';

import 'bluesky_fixtures.dart';

Map<String, Object?> _asked(String raw, [SearchTab tab = SearchTab.top]) =>
    {...blueskySearchParameters(raw, tab)}..removeWhere((_, value) => value == null);

void main() {
  test('Should ask Bluesky for each filter it has', () {
    final filters = SearchFilters(
      language: LanguageChoice.other,
      otherLanguage: 'fr',
      anyWords: ['dart', 'kotlin'],
      noneWords: ['java'],
      hashtags: ['mobile', 'app'],
      fromAccounts: ['bsky.app', 'jay.bsky.team'],
      mentions: ['alice.bsky.social', 'bob.example.com'],
      replies: ContentFilter.exclude,
      media: MediaFilter.videos,
      since: DateTime(2026, 1, 2),
      until: DateTime(2026, 2, 3),
    );

    expect(_asked(SearchQuery('flutter', filters).compose('en'), SearchTab.latest), {
      'query': 'flutter (dart OR kotlin) -java',
      'sort': 'recent',
      'allTime': 'true',
      'hasVideo': 'true',
      'authors': ['bsky.app', 'jay.bsky.team'],
      'mentions': ['alice.bsky.social', 'bob.example.com'],
      'hashtags': ['mobile', 'app'],
      'languages': ['fr'],
      'excludeReplies': 'true',
      'since': '2026-01-02',
      'until': '2026-02-03',
    }, reason: 'Every filter of Bluesky should reach it, in the words or in its parameter');
  });

  test('Should search all the posts in the Top tab once there is a filter', () {
    expect(_asked('flutter'), {'query': 'flutter', 'sort': 'top'}, reason: 'Without filter, Top shows what is hot');
    expect(_asked('app from:jay.bsky.team')['allTime'], 'true', reason: 'The posts of an account may be old');
  });

  test('Should only ask for the replies', () {
    expect(_asked('flutter filter:replies')['repliesOnly'], 'true', reason: 'Bluesky can give the replies only');
  });

  test('Should ask for Norwegian in all its forms', () {
    expect(_asked('ski lang:no')['languages'], ['no', 'nb', 'nn'], reason: 'Most Norwegian posts are marked nb');
  });

  test('Should send a search made of filters only', () {
    expect(_asked('from:bsky.app'), {
      'sort': 'top',
      'allTime': 'true',
      'authors': ['bsky.app'],
    }, reason: 'Bluesky needs no words when an account is given');
  });

  test('Should leave in the words what Bluesky has no filter for', () {
    const raw = 'flutter min_faves:10 filter:links from:jack';
    expect(_asked(raw)['query'], raw, reason: 'Nothing typed should be dropped without a word');
  });

  for (final (text, handle) in [
    ('bsky.app', 'bsky.app'),
    ('@alice.bsky.social', 'alice.bsky.social'),
    ('alice', null),
    ('alice.', null),
    ('alice_b.bsky.social', null),
  ]) {
    test('Should ${handle == null ? 'refuse' : 'read'} the handle $text', () {
      expect(blueskyFilters.readHandle(text), handle, reason: 'A handle of Bluesky is a domain name');
    });
  }

  test('Should tell that Bluesky refused a search, and only then', () async {
    answerAsBluesky(const <String, Json>{});
    await expectLater(
      Bluesky.searchPosts('-dart', SearchTab.top),
      throwsA(isA<RejectedSearchException>().having((e) => e.server, 'server', 'api.bsky.app')),
      reason: 'The search is at fault, not QuaX',
    );

    answerAsBluesky(const <String, Json>{}, failure: 500);
    await expectLater(
      Bluesky.searchPosts('flutter', SearchTab.top),
      throwsA(isA<HttpException>()),
      reason: 'The server is at fault, not the search',
    );
  });
}

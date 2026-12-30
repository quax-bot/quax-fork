import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_ids.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/bluesky/bluesky_search.dart';
import 'package:quax/bluesky/bluesky_trend.dart';
import 'package:quax/client/x_search.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/utils/json.dart';

import 'bluesky_fixtures.dart';

final _trend = parseBlueskyTrends(blueskyFixture('trends')).first.search.filters;

Json _post(
  String key, {
  String text = '',
  String author = 'alice.bsky.social',
  String language = 'en',
  int day = 1,
  bool isReply = false,
}) => {
  'post': {
    'uri': 'at://did:plc:a/app.bsky.feed.post/$key',
    'author': {'did': 'did:plc:a', 'handle': author},
    'indexedAt': '2026-12-0${day}T12:00:00Z',
    'record': {
      'text': text,
      'langs': [language],
      'createdAt': '2026-12-0${day}T12:00:00Z',
    },
  },
  if (isReply)
    'reply': {
      'parent': {
        'uri': 'at://did:plc:b/app.bsky.feed.post/z',
        'author': {'did': 'did:plc:b', 'handle': 'carol.bsky.social'},
      },
    },
};

Future<PostPage> _search(SearchQuery query, [SearchTab tab = SearchTab.top]) =>
    const BlueskyNetwork().search.posts(query.compose('en'), tab)(null);

List<String> _keys(PostPage page) => page.conversations.map((found) => found.id.split('/').last).toList();

void main() {
  test('Should write a trend as a filter, and read it back', () {
    final query = SearchQuery('cuba', _trend);
    final read = SearchQuery.parse(query.compose('en'), 'en', blueskyFilters);

    expect(read.filters.trend, _trend.trend, reason: 'The search holds the feed and the name of the trend');
    expect(read.text, 'cuba', reason: 'The words stay in the bar');
    expect(isBlueskyId(read.filters.trend!.id), isTrue, reason: 'The feed is known by its address');
  });

  test('Should only keep the trend for Bluesky', () {
    expect(xFilters.keptOf(_trend).active, isEmpty, reason: 'X would search the operator as words');
    expect(SearchQuery.parse('trend:broken%', 'en', blueskyFilters).filters.trend, isNull, reason: 'It is not a trend');
  });

  test('Should show the feed of the trend as Bluesky sorts it', () async {
    final sent = answerAsBluesky({
      'app.bsky.feed.getFeed': {'cursor': 'next', 'feed': [_post('old'), _post('new', day: 3)]},
    });
    final page = await _search(SearchQuery('', _trend));

    expect(_keys(page), ['old', 'new'], reason: 'Bluesky puts the most popular first');
    expect(page.nextCursor, 'next', reason: 'The next posts load once scrolled to');
    expect(sent, hasLength(1), reason: 'Nothing has to be sorted');
  });

  test('Should put the newest posts of the trend first in the Latest tab', () async {
    answerAsBluesky({
      'app.bsky.feed.getFeed': {'feed': [_post('old'), _post('new', day: 3), _post('middle', day: 2)]},
    });

    expect(_keys(await _search(SearchQuery('', _trend), SearchTab.latest)), ['new', 'middle', 'old'],
        reason: 'The tab is sorted by date');
  });

  test('Should apply the words and the other filters among the posts of the trend', () async {
    answerAsBluesky({
      'app.bsky.feed.getFeed': {
        'feed': [
          _post('fr', text: 'Le drone de Cuba', language: 'fr-FR'),
          _post('bob', text: 'A drone', author: 'bob.bsky.social', day: 2),
          _post('reply', text: 'Which DRONE?', isReply: true, day: 3),
          _post('other', text: 'Something else', day: 4),
        ],
      },
    });
    Future<List<String>> found(String text, SearchFilters filters) async =>
        _keys(await _search(SearchQuery(text, _trend.merge(filters))));

    expect(await found('drone', SearchFilters.none), ['fr', 'bob', 'reply'], reason: 'The words are searched');
    expect(await found('drone', const SearchFilters(noneWords: ['cuba'])), ['bob', 'reply'], reason: 'Cuba is excluded');
    expect(await found('', const SearchFilters(anyWords: ['cuba', 'else'])), ['fr', 'other'], reason: 'Any word is enough');
    expect(await found('', const SearchFilters(fromAccounts: ['bob.bsky.social'])), ['bob'], reason: 'Only the posts of Bob');
    expect(
      await found('', const SearchFilters(language: LanguageChoice.other, otherLanguage: 'fr')),
      ['fr'],
      reason: 'The region of the language does not count',
    );
    expect(await found('', const SearchFilters(replies: ContentFilter.only)), ['reply'], reason: 'Only the replies');
    expect(await found('', SearchFilters(since: DateTime(2026, 12, 4))), ['other'], reason: 'The others are older');
  });
}

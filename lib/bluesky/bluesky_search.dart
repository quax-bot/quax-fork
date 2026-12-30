import 'package:quax/network/network_search.dart';
import 'package:quax/search/search_filter_labels.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/search/supported_filters.dart';

/// Bluesky cannot tell the replies to an account from its mentions, and knows neither links nor counts.
const blueskyFilters = SupportedFilters({
  ..._wordKinds,
  SearchFilterKind.hashtags,
  SearchFilterKind.from,
  SearchFilterKind.mentions,
  SearchFilterKind.language,
  SearchFilterKind.replies,
  SearchFilterKind.videos,
  SearchFilterKind.since,
  SearchFilterKind.until,
  SearchFilterKind.trend,
}, readHandle: _readHandle);

/// The filters Bluesky reads in the words of the search. It has a parameter for each of the others.
const _wordKinds = {SearchFilterKind.anyWords, SearchFilterKind.noneWords};
const _wordFilters = SupportedFilters(_wordKinds, readHandle: _readHandle);

// A handle is a domain name: bsky.app, or alice.bsky.social
final _handlePattern = RegExp(r'^@?((?:[a-zA-Z0-9-]+\.)+[a-zA-Z][a-zA-Z0-9-]*)$');

String? _readHandle(String text) => _handlePattern.firstMatch(text)?.group(1);

/// What to ask Bluesky for the search [raw], written like any search of QuaX.
Map<String, Object?> blueskySearchParameters(String raw, SearchTab tab) {
  final appLanguage = appSearchLanguage();
  final SearchQuery(:text, :filters) = SearchQuery.parse(raw, appLanguage, blueskyFilters);
  final words = SearchQuery(text, _wordFilters.keptOf(filters)).compose(appLanguage);
  final isFiltered = filters.active.isNotEmpty;
  return {
    'query': _unlessEmpty(words),
    'sort': tab == SearchTab.latest ? 'recent' : 'top',
    // Otherwise Bluesky only searches the last days, which rarely hold what the filters ask for
    'allTime': _flag(tab == SearchTab.latest || isFiltered),
    'hasMedia': _flag(tab == SearchTab.media),
    'hasVideo': _flag(filters.media == MediaFilter.videos),
    'authors': _unlessNone(filters.fromAccounts),
    'mentions': _unlessNone(filters.mentions),
    'hashtags': _unlessNone(filters.hashtags),
    'languages': _languages(filters.languageCode(appLanguage)),
    'repliesOnly': _flag(filters.replies == ContentFilter.only),
    'excludeReplies': _flag(filters.replies == ContentFilter.exclude),
    'since': _date(filters.since),
    'until': _date(filters.until),
  };
}

String? _flag(bool isSet) => isSet ? 'true' : null;

String? _unlessEmpty(String text) => text.isEmpty ? null : text;

List<String>? _unlessNone(List<String> values) => values.isEmpty ? null : values;

String? _date(DateTime? date) => date == null ? null : formatSearchDate(date);

/// Norwegian has a code of its own for each of its written forms on Bluesky.
List<String>? _languages(String? code) => switch (code) {
  null => null,
  'no' => const ['no', 'nb', 'nn'],
  _ => [code],
};

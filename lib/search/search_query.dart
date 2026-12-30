import 'package:quax/search/search_filters.dart';
import 'package:quax/search/supported_filters.dart';

/// A search as the app shows it: the [text] left in the search bar, and the [filters] moved to the filters page.
class SearchQuery {
  final String text;
  final SearchFilters filters;

  const SearchQuery(this.text, [this.filters = SearchFilters.none]);

  /// The search as typed, in the order of X's own advanced search. It is sent as is to X, and read by the others.
  String compose(String appLanguage) =>
      [if (text.trim().isNotEmpty) text.trim(), ...filters.toOperators(appLanguage)].join(' ');

  /// Splits [raw] into the text to keep in the bar and the filters [supported] by its network.
  /// A quoted phrase, such as a trend of several words, is what the user searches for: it stays in the text,
  /// like whatever it does not recognise, in its original order.
  static SearchQuery parse(String raw, String appLanguage, SupportedFilters supported) {
    final (text, filters) = _tokenize(raw).fold(
      (<String>[], SearchFilters.none),
      (acc, token) {
        final read = _readToken(token, acc.$2, appLanguage, supported.readHandle);
        return read == null || !read.active.every(supported.supports) ? ([...acc.$1, token], acc.$2) : (acc.$1, read);
      },
    );
    return SearchQuery(text.join(' '), filters);
  }
}

final _tokenPattern = RegExp(r'"[^"]*"|\([^()]*\)|\S+');
final _operatorPattern = RegExp(r'^(-?)([a-z_]+):(\S+)$');
final _plainWordPattern = RegExp(r'''^[^\s:"()#@-][^\s:"()]*$''');
final _languagePattern = RegExp(r'^[a-z]{2,3}(-[a-z]{2,4})?$');
final _quotesGroupPattern = RegExp(r'^quoted_tweet_id:(\d+) OR url:"status/\1/video" OR url:"status/\1/photo"$');
final _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

List<String> _tokenize(String raw) => _tokenPattern.allMatches(raw).map((match) => match.group(0)!).toList();

typedef _HandleReader = String? Function(String text);

SearchFilters? _readToken(String token, SearchFilters filters, String appLanguage, _HandleReader readHandle) {
  if (token.startsWith('(') && token.endsWith(')')) {
    return _readGroup(token.substring(1, token.length - 1), filters, readHandle);
  }
  if (token.length > 1 && token.startsWith('-') && _plainWordPattern.hasMatch(token.substring(1))) {
    return filters.copyWith(noneWords: [...filters.noneWords, token.substring(1)]);
  }
  final operator = _operatorPattern.firstMatch(token);
  if (operator == null) {
    return null;
  }
  return _readOperator(operator.group(1) == '-', operator.group(2)!, operator.group(3)!, filters, appLanguage, readHandle);
}

/// Reads `(a OR b OR …)` when every term is of the same kind: words, hashtags or accounts, or the quotes of a post.
SearchFilters? _readGroup(String inner, SearchFilters filters, _HandleReader readHandle) {
  if (_quotesGroupPattern.firstMatch(inner.trim())?.group(1) case final tweetId?) {
    return filters.copyWith(quotedTweetId: () => tweetId);
  }
  final parts = inner.trim().split(RegExp(r'\s+'));
  final terms = [for (var i = 0; i < parts.length; i += 2) parts[i]];
  final separators = [for (var i = 1; i < parts.length; i += 2) parts[i]];
  if (parts.length.isEven || terms.length < 2 || separators.any((separator) => separator != 'OR')) {
    return null;
  }

  List<String>? allWithPrefix(String prefix) => terms.every((term) => term.startsWith(prefix))
      ? terms.map((term) => readHandle(term.substring(prefix.length))).nonNulls.toList()
      : null;
  List<String>? complete(List<String>? values) => values?.length == terms.length ? values : null;

  if (complete(allWithPrefix('from:')) case final accounts?) {
    return filters.copyWith(fromAccounts: [...filters.fromAccounts, ...accounts]);
  }
  if (complete(allWithPrefix('to:')) case final accounts?) {
    return filters.copyWith(toAccounts: [...filters.toAccounts, ...accounts]);
  }
  if (complete(allWithPrefix('@')) case final accounts?) {
    return filters.mentions.isEmpty ? filters.copyWith(mentions: accounts) : null;
  }
  if (terms.every((term) => term.length > 1 && term.startsWith('#') && _plainWordPattern.hasMatch(term.substring(1)))) {
    return filters.hashtags.isEmpty ? filters.copyWith(hashtags: terms.map((term) => term.substring(1)).toList()) : null;
  }
  if (terms.every(_plainWordPattern.hasMatch)) {
    return filters.anyWords.isEmpty ? filters.copyWith(anyWords: terms) : null;
  }
  return null;
}

SearchFilters? _readOperator(
  bool negated,
  String name,
  String value,
  SearchFilters filters,
  String appLanguage,
  _HandleReader readHandle,
) {
  return switch ((negated, name, value)) {
    (false, 'from', _) => readHandle(value).let((account) => filters.copyWith(fromAccounts: [...filters.fromAccounts, account])),
    (false, 'to', _) => readHandle(value).let((account) => filters.copyWith(toAccounts: [...filters.toAccounts, account])),
    (false, 'lang', _) when !_languagePattern.hasMatch(value) => null,
    (false, 'lang', _) => value == appLanguage
        ? filters.copyWith(language: LanguageChoice.mine)
        : filters.copyWith(language: LanguageChoice.other, otherLanguage: value),
    (_, 'filter', 'replies') => filters.copyWith(replies: negated ? ContentFilter.exclude : ContentFilter.only),
    (_, 'filter', 'links') => filters.copyWith(links: negated ? ContentFilter.exclude : ContentFilter.only),
    (false, 'filter', 'images') => filters.copyWith(media: MediaFilter.images),
    (false, 'filter', 'videos') => filters.copyWith(media: MediaFilter.videos),
    (false, 'include', 'nativeretweets') => filters.copyWith(reposts: true),
    (false, 'min_replies', _) => _count(value).let((count) => filters.copyWith(minReplies: () => count)),
    (false, 'min_faves', _) => _count(value).let((count) => filters.copyWith(minFaves: () => count)),
    (false, 'min_retweets', _) => _count(value).let((count) => filters.copyWith(minRetweets: () => count)),
    (false, 'since', _) => _date(value).let((date) => filters.copyWith(since: () => date)),
    (false, 'until', _) => _date(value).let((date) => filters.copyWith(until: () => date)),
    (false, 'trend', _) => _trend(value).let((trend) => filters.copyWith(trend: () => trend)),
    _ => null,
  };
}

int? _count(String value) => RegExp(r'^\d{1,9}$').hasMatch(value) ? int.parse(value) : null;

TrendRef? _trend(String value) {
  try {
    return switch (value.split('/')) {
      [final id, final name] => (id: Uri.decodeComponent(id), name: Uri.decodeComponent(name)),
      _ => null,
    };
  } on ArgumentError {
    return null;
  }
}

DateTime? _date(String value) {
  final match = _datePattern.firstMatch(value);
  if (match == null) {
    return null;
  }
  final date = DateTime(int.parse(match.group(1)!), int.parse(match.group(2)!), int.parse(match.group(3)!));
  return formatSearchDate(date) == value ? date : null;
}

extension<T extends Object> on T? {
  R? let<R>(R Function(T value) transform) {
    final value = this;
    return value == null ? null : transform(value);
  }
}

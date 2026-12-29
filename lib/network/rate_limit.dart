import 'dart:io' show HttpDate, HttpException;

/// How many requests a server still takes, and until when it counts them.
class RateLimit {
  final int remaining;

  final DateTime resetAt;

  /// The reset time sent by the server, which names the window.
  final int? window;

  const RateLimit(this.remaining, this.resetAt, {this.window});

  /// Reads the quota and the end of its window from the headers of X.
  static RateLimit? fromHeaders(Map<String, String> headers, DateTime now) =>
      _read(headers['x-rate-limit-remaining'], int.tryParse(headers['x-rate-limit-reset'] ?? ''), headers, now);

  /// Reads them from the headers of Mastodon, which writes the end as a date.
  static RateLimit? fromMastodonHeaders(Map<String, String> headers, DateTime now) {
    final reset = DateTime.tryParse(headers['x-ratelimit-reset'] ?? '');
    // The part of a second changes at each answer of the same window
    final seconds = reset == null ? null : reset.millisecondsSinceEpoch ~/ 1000;
    return _read(headers['x-ratelimit-remaining'], seconds, headers, now);
  }

  static RateLimit? _read(String? remainingText, int? reset, Map<String, String> headers, DateTime now) {
    final remaining = int.tryParse(remainingText ?? '');
    if (remaining == null || reset == null) {
      return null;
    }
    final resetOnServer = DateTime.fromMillisecondsSinceEpoch(reset * 1000);
    final sentAt = _tryParseHttpDate(headers['date']);
    // The clock of the phone can be wrong, so the end is counted from the date of the server
    final resetAt = sentAt == null ? resetOnServer : now.add(resetOnServer.difference(sentAt));
    return RateLimit(remaining, resetAt, window: reset);
  }

  bool isOver(DateTime now) => !resetAt.isAfter(now);

  /// What is left once a request leaves.
  RateLimit get spent => RateLimit(remaining - 1, resetAt, window: window);

  /// What to keep of this limit, just read, and of the one [known]: the lowest count of the current window.
  RateLimit lowestWith(RateLimit? known) {
    final isLower = known?.window != null && known!.window == window && remaining < known.remaining;
    return known == null || isLower ? this : known;
  }
}

DateTime? _tryParseHttpDate(String? date) {
  try {
    return date == null ? null : HttpDate.parse(date);
  } on FormatException {
    return null;
  } on HttpException {
    return null;
  }
}

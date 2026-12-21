import 'dart:math';

import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';
import 'package:quax/utils/iterables.dart';

/// A chunk not refreshed nor tried for this long is late.
const lateAfter = Duration(minutes: 10);

/// A chunk the background refresh keeps up to date, and the feeds made of it.
class RefreshChunk {
  final String hash;
  final String endpoint;
  final Set<String> feeds;

  const RefreshChunk(this.hash, this.endpoint, this.feeds);
}

/// The next request of the background refresh: which chunk, with which account, from when.
typedef PlannedRefresh = ({RefreshChunk chunk, Account account, DateTime start});

/// Whether a chunk with [times] should be refreshed now. A chunk that just failed waits like one just refreshed.
bool isLate(RefreshTimes? times, DateTime now) {
  if (times == null) return true;
  final refreshedAt = times.refreshedAt;
  final recentlyRefreshed = refreshedAt != null && _isRecent(refreshedAt, now);
  return !recentlyRefreshed && !_isRecent(times.attemptedAt, now);
}

/// Whether [time] is less than [lateAfter] ago. A time in the future comes from a clock set back.
bool _isRecent(DateTime time, DateTime now) => !_isFuture(time, now) && now.difference(time) < lateAfter;

bool _isFuture(DateTime time, DateTime now) => time.isAfter(now);

/// What the background refresh knows when it plans its next request.
class RefreshState {
  final List<RefreshChunk> chunks;
  final Map<String, RefreshTimes> times;
  final Set<String> chunksInFlight;
  final Set<String> accountsInFlight;
  final String? shownFeed;
  final List<Account> accounts;
  final AccountEndpointStatus endpointStatus;
  final RequestRegulator regulator;
  final DateTime now;

  const RefreshState({
    required this.chunks,
    required this.times,
    required this.chunksInFlight,
    required this.accountsInFlight,
    required this.shownFeed,
    required this.accounts,
    required this.endpointStatus,
    required this.regulator,
    required this.now,
  });
}

/// Plans the next request of the background refresh, among the chunks of the shown feed only: the late ones first, the
/// ones never loaded first among them, then the one refreshed longest ago. A chunk waiting for the quota of its type of
/// request leaves its turn to chunks of other types.
PlannedRefresh? planNextRefresh(RefreshState state, Random random) {
  final plans = _byPriority(state).map((chunk) => _planFor(chunk, state, random)).nonNulls.toList();
  final ready = plans.where((plan) => plan.hasCredit).firstOrNull;
  final earliest = plans.sorted((a, b) => a.plan.start.compareTo(b.plan.start)).firstOrNull;
  return (ready ?? earliest)?.plan;
}

List<RefreshChunk> _byPriority(RefreshState state) {
  final rankOf = {for (final chunk in state.chunks) chunk.hash: _rank(chunk, state)};
  final candidates = state.chunks.where(
    (chunk) => chunk.feeds.contains(state.shownFeed) && !state.chunksInFlight.contains(chunk.hash),
  );
  return candidates.sorted((a, b) {
    final byRank = rankOf[a.hash]!.index.compareTo(rankOf[b.hash]!.index);
    if (byRank != 0) return byRank;
    return _lastTouched(state.times[a.hash], state.now).compareTo(_lastTouched(state.times[b.hash], state.now));
  }).toList();
}

enum _Rank { late, rest }

_Rank _rank(RefreshChunk chunk, RefreshState state) => isLate(state.times[chunk.hash], state.now) ? _Rank.late : _Rank.rest;

DateTime _lastTouched(RefreshTimes? times, DateTime now) {
  final oldest = DateTime.fromMillisecondsSinceEpoch(0);
  // A chunk never loaded comes before all others
  if (times == null) return oldest;
  final refreshedAt = times.refreshedAt;
  final latest = refreshedAt != null && refreshedAt.isAfter(times.attemptedAt) ? refreshedAt : times.attemptedAt;
  return _isFuture(latest, now) ? oldest : latest;
}

({PlannedRefresh plan, bool hasCredit})? _planFor(RefreshChunk chunk, RefreshState state, Random random) {
  final options = state.accounts
      .where((account) => !state.accountsInFlight.contains(accountKey(account)))
      .where((account) => !state.endpointStatus.isRefused(_accountEndpointOf(account, chunk), loginId: account.id))
      .map((account) => _optionFor(account, chunk, state))
      .toList();
  final best = pickBackgroundOption(options, random);
  if (best == null) return null;
  final plan = (chunk: chunk, account: best.account, start: best.start);
  return (plan: plan, hasCredit: best.hasCredit);
}

// An unknown quota counts as a full one
const _unknownCredits = 1 << 30;

typedef BackgroundOption = ({Account account, DateTime start, int credits, bool hasCredit});

BackgroundOption _optionFor(Account account, RefreshChunk chunk, RefreshState state) {
  final accountEndpoint = _accountEndpointOf(account, chunk);
  final limit = state.endpointStatus.limitOf(accountEndpoint, state.now);
  final last = state.regulator.lastBackground(accountEndpoint.account);
  final paced = normalRhythmStart(last: last, limit: limit, now: state.now);
  final regulated = state.regulator.earliestStart(accountEndpoint, RequestOrigin.background, state.now);
  return (
    account: account,
    start: paced.isAfter(regulated) ? paced : regulated,
    credits: limit?.remaining ?? _unknownCredits,
    hasCredit: backgroundMayUseCredit(limit),
  );
}

AccountEndpoint _accountEndpointOf(Account account, RefreshChunk chunk) =>
    AccountEndpoint(account: accountKey(account), endpoint: chunk.endpoint);

/// The account that can send first, then the one with the most credits left, then one at random.
BackgroundOption? pickBackgroundOption(List<BackgroundOption> options, Random random) {
  if (options.isEmpty) return null;
  final earliest = options.map((option) => option.start).reduce((a, b) => a.isBefore(b) ? a : b);
  final first = options.where((option) => option.start == earliest).toList();
  final mostCredits = first.map((option) => option.credits).reduce(max);
  final richest = first.where((option) => option.credits == mostCredits).toList();
  return richest[random.nextInt(richest.length)];
}

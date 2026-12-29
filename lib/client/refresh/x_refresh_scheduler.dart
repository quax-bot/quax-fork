import 'dart:math';

import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/client/refresh/x_refresh_pacer.dart';
import 'package:quax/network/account_endpoint.dart';
import 'package:quax/network/refresh/feed_refresher.dart';
import 'package:quax/utils/iterables.dart';

/// A chunk the background refresh keeps up to date, and the feeds made of it.
class RefreshChunk {
  final String hash;
  final String endpoint;
  final Set<String> feeds;

  const RefreshChunk(this.hash, this.endpoint, this.feeds);
}

/// The next request of the background refresh: which chunk, with which account, from when.
typedef PlannedRefresh = ({RefreshChunk chunk, Account account, DateTime start});

bool _isFuture(DateTime time, DateTime now) => time.isAfter(now);

/// What the background refresh knows when it plans its next request.
class RefreshState {
  final List<RefreshChunk> chunks;
  final Map<String, RefreshTimes> times;
  final Set<String> chunksInFlight;
  final String? shownFeed;
  final List<Account> accounts;
  final AccountEndpointStatus endpointStatus;
  final RequestRegulator regulator;

  /// When the loop may send again after a search of a gesture, whatever the account.
  final DateTime? opensAt;
  final DateTime now;

  const RefreshState({
    required this.chunks,
    required this.times,
    required this.chunksInFlight,
    required this.shownFeed,
    required this.accounts,
    required this.endpointStatus,
    required this.regulator,
    this.opensAt,
    required this.now,
  });
}

/// Plans the next request of the background refresh, among the chunks of the shown feed only, in the order of
/// [chunksByPriority]. A chunk waiting for the quota of its type of request leaves its turn to chunks of other types.
PlannedRefresh? planNextRefresh(RefreshState state, Random random) {
  final shown = state.chunks.where((chunk) => chunk.feeds.contains(state.shownFeed)).toList();
  // A pull refreshes all of a feed of one chunk, once it loaded
  if (shown.length < 2 && shown.every((chunk) => state.times[chunk.hash]?.refreshedAt != null)) return null;
  final candidates = shown.where((chunk) => !state.chunksInFlight.contains(chunk.hash));
  final plans = chunksByPriority(
    candidates,
    state.times,
    state.now,
  ).map((chunk) => _planFor(chunk, state, random)).nonNulls.toList();
  final ready = plans.where((plan) => plan.hasCredit).firstOrNull;
  final earliest = plans.sorted((a, b) => a.plan.start.compareTo(b.plan.start)).firstOrNull;
  return (ready ?? earliest)?.plan;
}

/// The [chunks] in the order to refresh them: the ones never asked for, then the one asked for longest ago.
List<RefreshChunk> chunksByPriority(Iterable<RefreshChunk> chunks, Map<String, RefreshTimes> times, DateTime now) =>
    chunks.sorted((a, b) => _lastTouched(times[a.hash], now).compareTo(_lastTouched(times[b.hash], now))).toList();

DateTime _lastTouched(RefreshTimes? times, DateTime now) {
  final oldest = DateTime.fromMillisecondsSinceEpoch(0);
  // A chunk never asked for comes before all others
  if (times == null) return oldest;
  return _isFuture(times.attemptedAt, now) ? oldest : times.attemptedAt;
}

({PlannedRefresh plan, bool hasCredit})? _planFor(RefreshChunk chunk, RefreshState state, Random random) {
  final options = state.accounts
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
  final last = state.regulator.lastFeedSearch(accountEndpoint.account);
  final paced = normalRhythmStart(last: last, limit: limit, now: state.now);
  final regulated = state.regulator.earliestStart(accountEndpoint, RequestOrigin.background, state.now);
  return (
    account: account,
    start: [paced, regulated, state.opensAt].nonNulls.reduce((a, b) => a.isAfter(b) ? a : b),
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

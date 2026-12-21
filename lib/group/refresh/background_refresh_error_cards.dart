import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/ui/dates.dart';
import 'package:quax/ui/errors.dart';

/// The errors of the background refresh for a feed made of [chunks]: one card per account, or one for all of them
/// when they all failed the same way, then one card per chunk that failed.
class BackgroundRefreshErrorCards extends StatelessWidget {
  final List<FeedChunk> chunks;

  const BackgroundRefreshErrorCards({super.key, required this.chunks});

  @override
  Widget build(BuildContext context) {
    final refresh = context.read<BackgroundRefreshModel?>();
    if (refresh == null) return const SizedBox.shrink();
    return ScopedBuilder<BackgroundRefreshModel, BackgroundRefreshState>(
      store: refresh,
      onState: (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [..._accountCards(context, state, refresh), ..._chunkCards(context, state, refresh)],
      ),
    );
  }

  List<Widget> _accountCards(BuildContext context, BackgroundRefreshState state, BackgroundRefreshModel refresh) {
    final failures = state.accountErrors.values.toList();
    if (failures.isEmpty) return const [];
    final l10n = L10n.of(context);
    // F56: one card for several accounts that failed the same way; a single account in error keeps its name
    if (failures.length > 1 && failures.every((failure) => _sameError(failure.error, failures.first.error))) {
      return [_card(failures.first, l10n.feeds_could_not_be_refreshed, state, refresh)];
    }
    return [
      for (final failure in failures)
        _card(
          failure,
          _withLastSuccess(
            l10n,
            l10n.feeds_could_not_be_refreshed_with('@${failure.account}'),
            state.lastSuccess[failure.account],
          ),
          state,
          refresh,
        ),
    ];
  }

  List<Widget> _chunkCards(BuildContext context, BackgroundRefreshState state, BackgroundRefreshModel refresh) {
    final l10n = L10n.of(context);
    return [
      for (final chunk in chunks)
        if (state.chunkErrors[chunk.hash] case final failure?)
          _card(failure, l10n.subscription_could_not_be_loaded(chunkLabel(chunk)), state, refresh),
    ];
  }

  /// The card of [failure], under a line saying what failed: the card tells the error, and its report names no one.
  Widget _card(RefreshFailure failure, String title, BackgroundRefreshState state, BackgroundRefreshModel refresh) =>
      Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(title, style: Theme.of(context).textTheme.labelLarge),
            ),
            ErrorCard(
              error: failure.error,
              stackTrace: null,
              prefix: (l10n) => l10n.unable_to_load_the_tweets_for_the_feed,
              // F58: the button is not offered while its request is on its way
              onRetry: state.retrying.contains(failure.hash) ? null : () => refresh.retry(failure),
            ),
          ],
        ),
      );
}

String _withLastSuccess(L10n l10n, String title, DateTime? lastSuccess) =>
    lastSuccess == null ? title : '$title. ${l10n.last_successful_refresh(createRelativeDate(lastSuccess))}';

/// Whether two errors are the same for the user: of the same kind, and of the same HTTP code.
bool _sameError(Object a, Object b) =>
    a.runtimeType == b.runtimeType && (a is! HttpException || (b is HttpException && a.statusCode == b.statusCode));

/// The subscriptions a chunk loads, as the user knows them.
String chunkLabel(FeedChunk chunk) => switch (chunk) {
  CommunityFeedChunk(:final community) => community.name,
  ListFeedChunk(:final list) => list.name,
  SharedSearchFeedChunk(:final subscriptions) => subscriptions.map((subscription) => subscription.name).join(', '),
};

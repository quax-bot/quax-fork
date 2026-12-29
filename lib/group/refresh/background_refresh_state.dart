import 'package:quax/network/refresh/refresh_errors.dart';

/// What the background refresh tells the screens: its errors, and the chunks still to load.
class BackgroundRefreshState {
  /// The errors that come from an account (no network, a timeout, a refusal or an HTTP error), by account key.
  final Map<String, RefreshFailure> accountErrors;

  /// Errors that come from a chunk, such as a list or a community deleted, by hash.
  final Map<String, RefreshFailure> chunkErrors;

  /// The error that tells that an account is needed.
  final Object? missingAccount;

  /// The chunks never answered that can still load. Null until the refresh read the chunks of the feeds.
  final Set<String>? toLoad;

  /// The chunks whose failed request the user sends again.
  final Set<String> retrying;

  const BackgroundRefreshState({
    this.accountErrors = const {},
    this.chunkErrors = const {},
    this.missingAccount,
    this.toLoad,
    this.retrying = const {},
  });
}

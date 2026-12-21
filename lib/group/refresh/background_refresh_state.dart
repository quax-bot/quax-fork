/// A request of the background refresh that failed: its error, its chunk, the account and endpoint it went on, and
/// its number, so that only a success sent after it drops it.
typedef RefreshFailure = ({Object error, String hash, String account, String endpoint, int sent});

/// What the background refresh tells the screens: its errors, and the chunks it never loaded.
class BackgroundRefreshState {
  /// The errors that come from an account (no network, a timeout, a refusal or an HTTP error of X), by account key.
  final Map<String, RefreshFailure> accountErrors;

  /// When each account last refreshed a chunk, by account key.
  final Map<String, DateTime> lastSuccess;

  /// Errors that come from a chunk, such as a list or a community deleted, by hash.
  final Map<String, RefreshFailure> chunkErrors;

  /// The error of the search tried as a guest when there is no account.
  final Object? guestError;

  /// The chunks never loaded: X never answered them.
  final Set<String> neverLoaded;

  /// The chunks never loaded that no account can load anymore.
  final Set<String> unloadable;

  /// Whether the refresh read the chunks of the feeds yet: before, nothing is known of them.
  final bool known;

  /// The chunks whose failed request the user sends again.
  final Set<String> retrying;

  const BackgroundRefreshState({
    this.accountErrors = const {},
    this.lastSuccess = const {},
    this.chunkErrors = const {},
    this.guestError,
    this.neverLoaded = const {},
    this.unloadable = const {},
    this.known = false,
    this.retrying = const {},
  });
}

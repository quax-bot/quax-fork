/// An error of the background refresh that comes from an account: no network, a timeout, a refusal or an HTTP
/// error of X.
typedef AccountRefreshError = ({Object error, String endpoint});

/// What the background refresh tells the screens: its errors, and the chunks it never loaded.
class BackgroundRefreshState {
  /// The errors of the accounts, by account key.
  final Map<String, AccountRefreshError> accountErrors;

  /// When each account last refreshed a chunk, by account key.
  final Map<String, DateTime> lastSuccess;

  /// Errors that come from a chunk, such as a list or a community deleted, by hash.
  final Map<String, Object> chunkErrors;

  /// The error of the search tried as a guest when there is no account.
  final Object? guestError;

  /// The chunks never loaded: X never answered them.
  final Set<String> neverLoaded;

  /// The chunks never loaded that no account can load anymore.
  final Set<String> unloadable;

  /// Whether the refresh read the chunks of the feeds yet: before, nothing is known of them.
  final bool known;

  const BackgroundRefreshState({
    this.accountErrors = const {},
    this.lastSuccess = const {},
    this.chunkErrors = const {},
    this.guestError,
    this.neverLoaded = const {},
    this.unloadable = const {},
    this.known = false,
  });
}

import 'package:quax/catcher/exceptions.dart';
import 'package:quax/network/account_endpoint.dart';

/// A request of the refresh that failed: its error, its chunk, the account and endpoint it went on, null for a
/// network read without an account, and its number, so that only a success sent after it drops it.
typedef RefreshFailure = ({Object error, String hash, AccountEndpoint? sentOn, int sent});

/// The errors of the refresh to show: the last one of each account, and of each chunk at fault.
class RefreshErrors {
  final Map<String, RefreshFailure> _byAccount = {};
  final Map<String, RefreshFailure> _byChunk = {};

  Map<String, RefreshFailure> get byAccount => Map.of(_byAccount);

  Map<String, RefreshFailure> get byChunk => Map.of(_byChunk);

  void add(RefreshFailure failure) {
    final account = failure.sentOn?.account;
    if (account == null || isChunkError(failure.error)) {
      _byChunk[failure.hash] = failure;
    } else {
      _byAccount[account] = failure;
    }
  }

  void remove(RefreshFailure failure) {
    _byAccount.removeWhere((_, shown) => shown == failure);
    _byChunk.removeWhere((_, shown) => shown == failure);
  }

  void chunkAnswered(String hash) => _byChunk.remove(hash);

  /// Drops the error of an account that succeeded, with the request numbered [sent], where it had failed before.
  void accountSucceeded(AccountEndpoint accountEndpoint, int sent) => _byAccount.removeWhere(
    (_, failure) => failure.sentOn == accountEndpoint && failure.sent < sent,
  );

  void accountLoggedInAgain(String account) => _byAccount.remove(account);

  void accountDeleted(String account) {
    _byAccount.remove(account);
    _byChunk.removeWhere((_, failure) => failure.sentOn?.account == account);
  }

  void keepChunks(Set<String> hashes) => _byChunk.removeWhere((hash, _) => !hashes.contains(hash));
}

/// Whether [error] comes from the chunk rather than from the account, such as a list or a community deleted. An error
/// X writes in its answer may come from the account: X answers `ProductDisabled` to every search of a suspended one.
bool isChunkError(Object error) => error is NotFoundException;

/// Whether [error] only asks to wait.
bool isRateLimit(Object error) =>
    error is RateLimitedException || (error is HttpException && error.statusCode == 429);

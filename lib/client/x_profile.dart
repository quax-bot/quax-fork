import 'package:quax/client/x_user.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/author.dart';
import 'package:quax/utils/json.dart';

/// Thrown when X gives an account no profile, with the code of its reason.
class TwitterError {
  static const notFound = 50;
  static const suspended = 63;

  final String uri;
  final int code;
  final String message;

  TwitterError({required this.uri, required this.code, required this.message});

  @override
  String toString() => 'TwitterError{code: $code, message: $message, url: $uri}';
}

/// Reads a UserByScreenName or a UserByRestId body, that [uri] answered.
Profile parseProfile(Json body, String uri) {
  if (body['errors'] != null) {
    final error = jsonObjects(body['errors']).firstOrNull;
    throw TwitterError(
      uri: uri,
      code: error?['code'] as int? ?? 0,
      message: error?['message'] as String? ?? 'Unknown error',
    );
  }
  final user = body['data']?['user']?['result'];
  if (user is! Json) {
    throw TwitterError(uri: uri, code: TwitterError.notFound, message: L10n.current.user_not_found);
  }
  if (user['__typename'] == 'UserUnavailable') {
    final reason = user['reason'] as String? ?? '';
    throw TwitterError(uri: uri, code: reason == 'Suspended' ? TwitterError.suspended : -1, message: reason);
  }
  return profileOfX(user);
}

/// The login of the user on Bluesky.
class BlueskySession {
  /// Without an account. A store ignores null.
  static const none = BlueskySession(handle: '', server: '', accessToken: '', refreshToken: '', isExpired: true);

  final String handle;

  /// The server that holds the account, which is not always one of Bluesky.
  final String server;
  final String accessToken;
  final String refreshToken;

  /// Whether the server no longer accepts the tokens: the user has to log in again.
  final bool isExpired;

  const BlueskySession({
    required this.handle,
    required this.server,
    required this.accessToken,
    required this.refreshToken,
    this.isExpired = false,
  });

  factory BlueskySession.fromJson(Map<String, dynamic> json) => BlueskySession(
    handle: json['handle'] as String? ?? '',
    server: json['server'] as String? ?? '',
    accessToken: json['accessJwt'] as String? ?? '',
    refreshToken: json['refreshJwt'] as String? ?? '',
    isExpired: json['isExpired'] as bool? ?? false,
  );

  /// The session after [server] answered a login or a refresh with [body].
  factory BlueskySession.fromServer(String server, Map<String, dynamic> body) =>
      BlueskySession.fromJson({...body, 'server': server, 'isExpired': false});

  BlueskySession expired() => BlueskySession(
    handle: handle,
    server: server,
    accessToken: '',
    refreshToken: '',
    isExpired: true,
  );

  Map<String, dynamic> toJson() => {
    'handle': handle,
    'server': server,
    'accessJwt': accessToken,
    'refreshJwt': refreshToken,
    'isExpired': isExpired,
  };
}

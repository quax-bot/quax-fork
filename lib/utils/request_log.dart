import 'package:http/http.dart' as http;

/// Writes a line to the log of the app (logcat, kept by the log export) for each request, to debug what X sees.
void logRequest(String message) {
  // ignore: avoid_print
  print('[QuaX request] ${DateTime.now().toIso8601String()} $message');
}

/// An HTTP client that logs each request it sends and the answer it gets.
class RequestLoggingClient extends http.BaseClient {
  final http.Client _inner;

  RequestLoggingClient(this._inner);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final watch = Stopwatch()..start();
    final target = '${request.method} ${request.url.host}${request.url.path}';
    try {
      final response = await _inner.send(request);
      final remaining = response.headers['x-rate-limit-remaining'];
      logRequest(
        '$target -> ${response.statusCode} in ${watch.elapsedMilliseconds} ms'
        '${remaining == null ? '' : ', quota left $remaining'}',
      );
      return response;
    } catch (error) {
      logRequest('$target -> failed in ${watch.elapsedMilliseconds} ms: ${error.runtimeType}');
      rethrow;
    }
  }

  @override
  void close() => _inner.close();
}

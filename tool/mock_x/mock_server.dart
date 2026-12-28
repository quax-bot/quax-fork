import 'dart:convert';
import 'dart:io';

import 'fixture_map.dart';

/// Answers the requests sent to [port] with [fixtures], as if it were X, and reports each answer to [onAnswer].
Future<HttpServer> serveFixtures(FixtureMap fixtures,
    {int port = 8787, required void Function(Uri uri, MockAnswer answer) onAnswer}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  server.listen((request) async {
    if (_audio(request.uri.path) case (final type, final bytes)) {
      request.response
        ..headers.contentType = type
        ..add(bytes);
      await request.response.close();
      return;
    }
    final answer = fixtures.answer(_original(request.uri));
    onAnswer(request.uri, answer);
    request.response
      ..statusCode = answer.status
      ..headers.contentType = answer.matched ? ContentType.json : ContentType.text
      ..write(answer.body);
    await request.response.close();
  });
  return server;
}

/// /x.com/i/api/graphql/... back to https://x.com/i/api/graphql/...
Uri _original(Uri uri) => uri.pathSegments.isEmpty
    ? uri
    : Uri.https(uri.pathSegments.first, uri.pathSegments.skip(1).join('/'))
        .replace(query: uri.hasQuery ? uri.query : null);

/// The sound of the recorded space: silence, as long as the real one.
(ContentType, List<int>)? _audio(String path) {
  final hls = ContentType('application', 'vnd.apple.mpegurl');
  if (path.contains('/live_video_stream/status/')) {
    return (ContentType.json, utf8.encode('{"source":{"location":"http://localhost:8787/space.m3u8"}}'));
  }
  if (path == '/space.m3u8') {
    final parts = List.filled(75, '#EXT-X-DISCONTINUITY\n#EXTINF:59.8,\nsilence.ts').join('\n');
    return (hls, utf8.encode('#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:60\n#EXT-X-PLAYLIST-TYPE:VOD\n$parts\n#EXT-X-ENDLIST\n'));
  }
  if (path == '/seed.json') return (ContentType.json, File('shots/seed.json').readAsBytesSync());
  if (path == '/silence.ts') return (ContentType('video', 'mp2t'), File('tool/mock_x/silence.ts').readAsBytesSync());
  return null;
}

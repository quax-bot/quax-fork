import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_http.dart';
import 'package:quax/bluesky/bluesky_parser.dart';

const _blueskyServer = 'https://bsky.social';

/// The handle as Bluesky knows it: the app of Bluesky too lets people leave the end of the usual ones out.
String fullBlueskyHandle(String typed) {
  final handle = typed.trim().replaceFirst(RegExp('^@'), '').toLowerCase();
  return handle.contains('.') ? handle : '$handle.bsky.social';
}

/// The server that holds the account [handle], as its owner may have picked another one than Bluesky.
Future<String> serverOfBlueskyHandle(String handle) async {
  final did = await Bluesky.resolveHandle(handle);
  if (did == null) return _blueskyServer;
  final document = BlueskyHttp.read(await BlueskyHttp.get(_documentOf(did)));
  final server = jsonObjects(document['service'])
      .where((service) => service['type'] == 'AtprotoPersonalDataServer')
      .map((service) => service['serviceEndpoint'])
      .whereType<String>()
      .firstOrNull;
  // The password goes there
  return server != null && server.startsWith('https://') ? server : _blueskyServer;
}

Uri _documentOf(String did) => did.startsWith('did:web:')
    ? Uri.https(did.substring('did:web:'.length), '/.well-known/did.json')
    : Uri.https('plc.directory', '/$did');

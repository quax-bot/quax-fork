import 'package:flutter/widgets.dart' show IconData;

/// The logos of the networks, drawn by tool/fonts/generate_logo_font.py.
abstract final class NetworkLogos {
  static const _family = 'NetworkLogos';

  static const bluesky = IconData(0xe000, fontFamily: _family);
  static const mastodon = IconData(0xe001, fontFamily: _family);
}

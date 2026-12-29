import 'dart:convert';

import 'package:flutter_iconpicker/flutter_iconpicker.dart';
import 'package:material_ui/material_ui.dart';

const defaultGroupIcon = '{"pack":"custom","key":"rss_feed"}';

IconData deserializeIconData(String iconData) {
  try {
    final icon = deserializeIcon(jsonDecode(iconData));
    if (icon != null) {
      return icon.data;
    }
  } catch (e) {
    // Simply ignore this exception (failed to deserialize icon)
  }

  // Use this as a default;
  return Icons.rss_feed;
}

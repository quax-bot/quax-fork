import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';

/// Links, mentions and hashtags have the accent color, or blue when the accent would look like the text around them.
TextStyle linkStyle(BuildContext context) {
  final accent = Theme.of(context).colorScheme.primary;
  return TextStyle(color: HSLColor.fromColor(accent).saturation == 0 ? twitterBlue : accent);
}

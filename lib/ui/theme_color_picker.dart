import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/app_theme.dart';

/// The accent colors, applied to the whole app as soon as one is picked.
class ThemeColorPicker extends StatelessWidget {
  const ThemeColorPicker({super.key});

  String _label(L10n l10n, String name) => switch (name) {
    'green' => l10n.color_green,
    'turquoise' => l10n.color_turquoise,
    'indigo' => l10n.color_indigo,
    'violet' => l10n.color_violet,
    'pink' => l10n.color_pink,
    'red' => l10n.color_red,
    'orange' => l10n.color_orange,
    'yellow' => l10n.color_yellow,
    'white' => l10n.color_white,
    _ => l10n.color_blue,
  };

  @override
  Widget build(BuildContext context) {
    final prefs = PrefService.of(context);
    final brightness = Theme.of(context).brightness;
    final saved = prefs.get<String>(optionThemeColor);
    final current = themeColors.containsKey(saved) ? saved : defaultThemeColor;
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        for (final name in themeColors.keys)
          _Swatch(
            color: accentNamed(name, brightness),
            label: _label(L10n.of(context), name),
            selected: current == name,
            onTap: () => prefs.set(optionThemeColor, name),
          ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Swatch({required this.color, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: AnimatedContainer(
          width: 48,
          height: 48,
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
              width: 3,
            ),
          ),
          child: selected ? Icon(Icons.check, color: onAccent(color)) : null,
        ),
      ),
    );
  }
}

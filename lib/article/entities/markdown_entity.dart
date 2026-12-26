part of 'entity_value.dart';

class MarkdownEntity extends EntityValue {
  final String language;
  final String code;

  MarkdownEntity._({required this.language, required this.code});

  factory MarkdownEntity({required String markdown}) {
    final (language, code) = _parse(markdown);
    return MarkdownEntity._(language: language, code: code);
  }

  static (String, String) _parse(String markdown) {
    final trimmed = markdown.trim();
    final firstNewline = trimmed.indexOf('\n');
    if (!trimmed.startsWith('```') || firstNewline == -1) {
      return ('', trimmed);
    }
    final language = trimmed.substring(3, firstNewline).trim();
    final withoutOpen = trimmed.substring(firstNewline + 1);
    final code = withoutOpen.endsWith('```')
        ? withoutOpen.substring(0, withoutOpen.length - 3).trimRight()
        : withoutOpen;
    return (language, code);
  }

  Widget toWidget(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: cardRadius,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(language, style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  color: colors.onSurfaceVariant,
                  tooltip: MaterialLocalizations.of(context).copyButtonLabel,
                  onPressed: () => Clipboard.setData(ClipboardData(text: code)),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: SelectableText(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 14, height: 1.45)),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/shown_feed.dart';

/// Tells how many new posts came in since the list was built, and shows them when tapped. Hidden when there is none.
class NewPostsPill extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const NewPostsPill({super.key, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final l10n = L10n.of(context);
    final label = count > maxPillCount ? l10n.new_posts_pill_over_max(maxPillCount) : l10n.new_posts_pill(count);
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: FilledButton.tonalIcon(onPressed: onTap, icon: const Icon(Icons.arrow_upward), label: Text(label)),
      ),
    );
  }
}

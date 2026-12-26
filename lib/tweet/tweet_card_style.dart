import 'package:material_ui/material_ui.dart';

/// The line between two posts.
class TweetSeparator extends StatelessWidget {
  const TweetSeparator({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.09));
}

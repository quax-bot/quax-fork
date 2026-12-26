import 'package:material_ui/material_ui.dart';

/// Fades [child] in under a veil of the color of the background, which clears. Drawing a whole page through a
/// transparent layer instead is too slow.
class Unveiled extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const Unveiled({super.key, required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).colorScheme.surface;
    final color = ColorTween(begin: background, end: background.withValues(alpha: 0)).animate(animation);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: color,
              builder: (_, _) => ColoredBox(color: color.value!),
            ),
          ),
        ),
      ],
    );
  }
}

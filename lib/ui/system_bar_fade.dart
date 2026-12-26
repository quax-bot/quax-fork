import 'package:material_ui/material_ui.dart';

/// Hides, from top to bottom, what is behind it.
LinearGradient fadeInto(Color color, {List<double>? stops}) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [color.withValues(alpha: 0), color],
  stops: stops,
);

/// Fades what scrolls behind the navigation bar of Android into the color of the page, so that its buttons stay
/// readable.
class SystemBarFade extends StatelessWidget {
  final Widget child;

  const SystemBarFade({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).colorScheme.surface;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: MediaQuery.paddingOf(context).bottom,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: fadeInto(page, stops: const [0, 0.6])),
            ),
          ),
        ),
      ],
    );
  }
}

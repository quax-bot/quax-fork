import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/skeleton.dart' show animationsEnabled;

/// The play symbol, which turns into the pause one while the video plays.
class PlayPauseGlyph extends StatelessWidget {
  final bool playing;
  final double size;

  const PlayPauseGlyph({super.key, required this.playing, required this.size});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(end: playing ? 1 : 0),
    duration: animationsEnabled(context) ? const Duration(milliseconds: 250) : Duration.zero,
    curve: Curves.easeInOutCubic,
    builder: (_, progress, _) => CustomPaint(size: Size.square(size), painter: _PlayPausePainter(progress)),
  );
}

class _PlayPausePainter extends CustomPainter {
  /// 0 for play, 1 for pause.
  final double progress;

  const _PlayPausePainter(this.progress);

  /// The two halves of the triangle and the two bars, corner by corner, in a square of 64.
  static const _play = [
    [Offset(23, 19), Offset(35, 25.5), Offset(35, 38.5), Offset(23, 45)],
    [Offset(35, 25.5), Offset(47, 32), Offset(47, 32), Offset(35, 38.5)],
  ];
  static const _pause = [
    [Offset(21.5, 18), Offset(23.5, 18), Offset(23.5, 46), Offset(21.5, 46)],
    [Offset(40.5, 18), Offset(42.5, 18), Offset(42.5, 46), Offset(40.5, 46)],
  ];

  Path _half(int index) => Path()
    ..addPolygon([
      for (final (corner, from) in _play[index].indexed) Offset.lerp(from, _pause[index][corner], progress)!,
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    final symbol = _half(0)..addPath(_half(1), Offset.zero);
    final paint = Paint()..color = Colors.black;
    canvas.drawPath(symbol, paint);
    // Rounds the corners
    canvas.drawPath(
      symbol,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PlayPausePainter old) => old.progress != progress;
}

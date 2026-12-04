import 'dart:math';
import 'package:flutter/material.dart';

/// A few seconds of fireworks over whatever lies beneath, which stays usable.
/// Shows nothing when the device has animations switched off.
class Fireworks extends StatefulWidget {
  const Fireworks({super.key});

  @override
  State<Fireworks> createState() => _FireworksState();
}

class _FireworksState extends State<Fireworks> with SingleTickerProviderStateMixin {
  late final AnimationController _time;

  @override
  void initState() {
    super.initState();
    _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 4500))..forward();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _Bursts(_time))),
    );
  }
}

class _Bursts extends CustomPainter {
  final Animation<double> time;
  _Bursts(this.time) : super(repaint: time);

  static const _colors = [
    Color(0xFFE0A526), Color(0xFFE53935), Color(0xFF1E88E5), Color(0xFF43A047), Color(0xFF8E24AA),
  ];

  /// Where each burst opens, as fractions of the window, and when it starts,
  /// as a fraction of the whole show.
  static const _bursts = [
    (0.25, 0.22, 0.00), (0.75, 0.18, 0.10), (0.50, 0.35, 0.22), (0.18, 0.45, 0.34),
    (0.82, 0.40, 0.42), (0.40, 0.15, 0.52), (0.65, 0.30, 0.60),
  ];

  static const _life = 0.38;
  static const _sparks = 36;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeCap = StrokeCap.round;
    final radius = size.shortestSide * 0.28;
    for (final (b, (x, y, start)) in _bursts.indexed) {
      final age = (time.value - start) / _life;
      if (age <= 0 || age >= 1) continue;
      final rnd = Random(b);
      final centre = Offset(size.width * x, size.height * y);
      for (var k = 0; k < _sparks; k++) {
        final angle = 2 * pi * (k + rnd.nextDouble() * 0.6) / _sparks;
        final reach = radius * (0.45 + 0.55 * rnd.nextDouble());
        // A spark flies out fast, slows down and sags as it fades.
        Offset at(double a) =>
            centre + Offset.fromDirection(angle, reach * Curves.easeOutCubic.transform(a)) + Offset(0, radius * 0.45 * a * a);
        paint
          ..color = _colors[(b + (k.isEven ? 0 : 1)) % _colors.length].withValues(alpha: 1 - age * age)
          ..strokeWidth = 3.5 * (1 - age) + 1;
        canvas.drawLine(at(max(0, age - 0.08)), at(age), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Bursts old) => false;
}

import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Celestial Sun Orbit Arc widget (Variant A)
/// Visualizes the astronomical sun trajectory between prayer intervals with radial golden glow.
class CelestialSunOrbitArc extends StatelessWidget {
  const CelestialSunOrbitArc({
    super.key,
    required this.progress, // 0.0 to 1.0 between prayer intervals
    this.isNight = false,
    this.size = 84.0,
  });

  final double progress;
  final bool isNight;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.75,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size * 0.75),
            painter: _OrbitArcPainter(
              progress: progress.clamp(0.0, 1.0),
              isNight: isNight,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitArcPainter extends CustomPainter {
  final double progress;
  final bool isNight;

  _OrbitArcPainter({required this.progress, required this.isNight});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.95);
    final radius = size.width * 0.44;

    // Background dashed/faint arc (180 degrees from -160 to -20)
    final bgPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const startAngle = math.pi * 1.05;
    const sweepAngle = math.pi * 0.90;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      bgPaint,
    );

    // Active illuminated arc gradient
    final activePaint = Paint()
      ..shader = LinearGradient(
        colors: isNight
            ? [const Color(0xFF60A5FA), const Color(0xFFA78BFA)]
            : [const Color(0xFFFBBF24), const Color(0xFFF59E0B)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    final currentSweep = sweepAngle * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      currentSweep,
      false,
      activePaint,
    );

    // Sun/Moon Orb Position along Arc
    final currentAngle = startAngle + currentSweep;
    final orbX = center.dx + radius * math.cos(currentAngle);
    final orbY = center.dy + radius * math.sin(currentAngle);
    final orbCenter = Offset(orbX, orbY);

    // Outer Glow
    final glowColor = isNight
        ? const Color(0xFF93C5FD).withValues(alpha: 0.4)
        : const Color(0xFFF59E0B).withValues(alpha: 0.5);

    canvas.drawCircle(
      orbCenter,
      10.0,
      Paint()
        ..color = glowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8.0),
    );

    // Core Orb
    final orbColor = isNight ? const Color(0xFFE0E7FF) : const Color(0xFFFDE68A);
    canvas.drawCircle(orbCenter, 5.5, Paint()..color = orbColor);
    canvas.drawCircle(
      orbCenter,
      3.0,
      Paint()..color = isNight ? const Color(0xFF3B82F6) : const Color(0xFFD97706),
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitArcPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isNight != isNight;
}

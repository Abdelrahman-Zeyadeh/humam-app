import 'dart:math' as math;
import 'package:flutter/material.dart';

/// قوس المدار السماوي للشمس أو القمر بين الصلاتين — يوضّح بصرياً موقع الوقت
/// الحالي بين الصلاة السابقة والقادمة بأسلوب فلكي ناعم.
class CelestialSunOrbitArc extends StatelessWidget {
  const CelestialSunOrbitArc({
    super.key,
    required this.progress,
    this.isNight = false,
    this.size = 76.0,
    this.trackColor,
  });

  final double progress;
  final bool isNight;
  final double size;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.68,
      child: CustomPaint(
        size: Size(size, size * 0.68),
        painter: _OrbitArcPainter(
          progress: progress.clamp(0.0, 1.0),
          isNight: isNight,
          trackColor: trackColor,
        ),
      ),
    );
  }
}

class _OrbitArcPainter extends CustomPainter {
  _OrbitArcPainter({
    required this.progress,
    required this.isNight,
    this.trackColor,
  });

  final double progress;
  final bool isNight;
  final Color? trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.94);
    final radius = size.width * 0.42;

    // خط الأفق الرقيق
    final horizonColor =
        (trackColor ?? Colors.white.withValues(alpha: 0.20)).withValues(alpha: 0.28);
    canvas.drawLine(
      Offset(center.dx - radius - 4, center.dy),
      Offset(center.dx + radius + 4, center.dy),
      Paint()
        ..color = horizonColor
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round,
    );

    // القوس الخلفي
    final bgPaint = Paint()
      ..color = trackColor ?? Colors.white.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const startAngle = math.pi * 1.04;
    const sweepAngle = math.pi * 0.92;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      bgPaint,
    );

    // القوس المضيء حسب التقدّم
    final activePaint = Paint()
      ..shader = LinearGradient(
        colors: isNight
            ? const [Color(0xFF7DD3FC), Color(0xFFD8B96A)]
            : const [Color(0xFFF59E0B), Color(0xFFD8B96A)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    final currentSweep = sweepAngle * progress;
    if (currentSweep > 0.01) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        currentSweep,
        false,
        activePaint,
      );
    }

    // موضع الجرم السماوي (شمس أو هلال) على المدار
    final currentAngle = startAngle + currentSweep;
    final orbX = center.dx + radius * math.cos(currentAngle);
    final orbY = center.dy + radius * math.sin(currentAngle);
    final orbCenter = Offset(orbX, orbY);

    final glowColor = isNight
        ? const Color(0xFF93C5FD).withValues(alpha: 0.48)
        : const Color(0xFFF59E0B).withValues(alpha: 0.52);

    canvas.drawCircle(
      orbCenter,
      9.0,
      Paint()
        ..color = glowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.0),
    );

    if (isNight) {
      final moonOuter = Path()
        ..addOval(Rect.fromCircle(center: orbCenter, radius: 5.5));
      final moonCut = Path()
        ..addOval(
          Rect.fromCircle(
            center: Offset(orbCenter.dx - 2.4, orbCenter.dy - 1.2),
            radius: 4.5,
          ),
        );
      final crescent = Path.combine(PathOperation.difference, moonOuter, moonCut);
      canvas.drawPath(
        crescent,
        Paint()..color = const Color(0xFFFEF3C7),
      );
    } else {
      canvas.drawCircle(
        orbCenter,
        5.0,
        Paint()..color = const Color(0xFFFDE68A),
      );
      canvas.drawCircle(
        orbCenter,
        2.9,
        Paint()..color = const Color(0xFFD97706),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.isNight != isNight ||
      oldDelegate.trackColor != trackColor;
}

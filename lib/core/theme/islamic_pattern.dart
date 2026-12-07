import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// خلفية معمارية أندلسية أصيلة — شبيكة هندسية دقيقة هادئة، مع قوس محرابي
/// متقن وسماء نجوم طبيعية واقعية (نقاط ضوئية متفاوتة اللمعان وهلال رقيق)
/// بعيداً عن الأشكال الهندسية الحادة المتناثرة.
class IslamicPatternBackground extends StatelessWidget {
  const IslamicPatternBackground({
    super.key,
    required this.child,
    this.opacity,
    this.tileSize = 104,
    this.color,
    this.showTopArchGlow = true,
  });

  final Widget child;
  final double? opacity;
  final double tileSize;
  final Color? color;
  final bool showTopArchGlow;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryAccent = Theme.of(context).colorScheme.primary;
    final patternColor =
        color ?? (isDark ? AppColors.greenOnDark : primaryAccent);
    final archAccent =
        color ?? (isDark ? AppColors.greenOnDark : AppColors.green);
    final tileOpacity = opacity ?? (isDark ? 0.065 : 0.06);
    final archOpacity = isDark ? 0.26 : 0.22;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        // 1. نسيج الفسيفساء الأندلسية المتشابكة بخطوط رفيعة زمردية هادئة
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: AndalusiPatternPainter(
                  color: patternColor.withValues(alpha: tileOpacity),
                  tileSize: tileSize,
                  strokeWidth: 0.7,
                ),
              ),
            ),
          ),
        ),
        // 2. توهّج محرابي زمردي هادئ في أعلى الشاشة
        if (showTopArchGlow)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 270,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -1.05),
                    radius: 1.4,
                    colors: [
                      archAccent.withValues(alpha: isDark ? 0.16 : 0.10),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        // 3. قوس محرابي أندلسي رشيق مع نجوم سماوية طبيعية وهلال دقيق
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 230,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SereneMihrabArchPainter(
                  color: archAccent.withValues(alpha: archOpacity),
                  isDark: isDark,
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _SereneMihrabArchPainter extends CustomPainter {
  const _SereneMihrabArchPainter({
    required this.color,
    required this.isDark,
  });

  final Color color;
  final bool isDark;

  // نقاط نجوم طبيعية موزّعة بشكل فلكي غير متماثل (xFraction, yFraction, radius, brightness)
  static const List<(double, double, double, double)> _skyStars = [
    (0.08, 0.14, 1.15, 0.85),
    (0.13, 0.08, 0.70, 0.55),
    (0.17, 0.21, 0.90, 0.65),
    (0.23, 0.11, 1.35, 0.95),
    (0.28, 0.05, 0.65, 0.50),
    (0.32, 0.17, 0.80, 0.60),
    (0.38, 0.07, 1.05, 0.78),
    (0.43, 0.13, 0.60, 0.45),
    (0.58, 0.06, 0.95, 0.70),
    (0.63, 0.14, 1.25, 0.88),
    (0.69, 0.09, 0.65, 0.48),
    (0.74, 0.19, 0.85, 0.62),
    (0.80, 0.11, 1.40, 0.92),
    (0.87, 0.16, 0.75, 0.55),
    (0.92, 0.07, 1.00, 0.72),
    (0.11, 0.34, 0.75, 0.45),
    (0.89, 0.32, 0.80, 0.48),
    (0.20, 0.29, 0.60, 0.38),
    (0.77, 0.28, 0.65, 0.40),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final archShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        color,
        color.withValues(alpha: color.a * 0.45),
        color.withValues(alpha: 0.0),
      ],
      stops: const [0.0, 0.65, 1.0],
    ).createShader(Rect.fromLTWH(0, 0, w, h));

    final primaryStroke = Paint()
      ..shader = archShader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round;

    final secondaryStroke = Paint()
      ..shader = archShader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..strokeCap = StrokeCap.round;

    // 1. القوس الأندلسي الخارجي المتصل بتلاشي ناعم للأسفل
    final outerArch = Path()
      ..moveTo(0, h * 0.74)
      ..cubicTo(w * 0.12, h * 0.28, w * 0.34, h * 0.14, w * 0.5, h * 0.09)
      ..cubicTo(w * 0.66, h * 0.14, w * 0.88, h * 0.28, w, h * 0.74);
    canvas.drawPath(outerArch, primaryStroke);

    // 2. القوس الداخلي المفصّص (Alhambra Scalloped Arch)
    final lobedArch = Path();
    const lobes = 9;
    for (var i = 0; i < lobes; i++) {
      final t0 = i / lobes;
      final t1 = (i + 1) / lobes;
      final tm = (t0 + t1) * 0.5;
      Offset archPt(double t) {
        final x = w * (0.06 + 0.88 * t);
        final norm = (t - 0.5) * 2;
        final y = h * (0.17 + 0.58 * norm * norm);
        return Offset(x, y);
      }

      final p0 = archPt(t0);
      final p1 = archPt(t1);
      final pm = archPt(tm);
      final dx = pm.dx - w * 0.5;
      final dip = Offset(
        pm.dx - dx * 0.055,
        pm.dy + (i == lobes ~/ 2 ? 8.5 : 7.0),
      );
      if (i == 0) lobedArch.moveTo(p0.dx, p0.dy);
      lobedArch.quadraticBezierTo(dip.dx, dip.dy, p1.dx, p1.dy);
    }
    canvas.drawPath(lobedArch, secondaryStroke);

    // 3. قنديل أندلسي رقيق متدلٍ عند ذروة المحراب (بدون نجوم مربّعة مصطنعة)
    final apexX = w * 0.5;
    final apexY = h * 0.09;
    final finialPaint = Paint()
      ..color = color.withValues(alpha: (color.a * 1.15).clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..strokeCap = StrokeCap.round;

    // سلسلة تعليق رقيقة من القمة
    canvas.drawLine(
      Offset(apexX, apexY),
      Offset(apexX, apexY + 13),
      finialPaint,
    );
    // حلقة زخرفية وهلال دقيق
    canvas.drawCircle(Offset(apexX, apexY + 15.5), 2.5, finialPaint);
    final lanternBody = Path()
      ..moveTo(apexX, apexY + 18)
      ..quadraticBezierTo(apexX + 5.5, apexY + 23, apexX, apexY + 30)
      ..quadraticBezierTo(apexX - 5.5, apexY + 23, apexX, apexY + 18);
    canvas.drawPath(
      lanternBody,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.25)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(lanternBody, finialPaint);
    // نقطة ضوء ناعمة داخل القنديل
    canvas.drawCircle(
      Offset(apexX, apexY + 23.5),
      4.5,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
    );

    // 4. نجوم سماوية طبيعية واقعية (نقاط ضوئية متدرّجة اللمعان + هلال نحيل هادئ)
    final starBaseColor = isDark ? const Color(0xFFFFF4D6) : color;
    for (final (xf, yf, r, alphaMul) in _skyStars) {
      final pos = Offset(w * xf, h * yf);
      final baseAlpha = (isDark ? 0.55 : 0.36) * alphaMul;

      // هالة ضوئية طبيعية ناعمة حول النجم
      canvas.drawCircle(
        pos,
        r * 2.6,
        Paint()
          ..color = starBaseColor.withValues(alpha: baseAlpha * 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      );

      // نواة النجم الدقيقة
      canvas.drawCircle(
        pos,
        r,
        Paint()..color = starBaseColor.withValues(alpha: baseAlpha),
      );

      // بريق بصري دقيق جداً لألمع 3 نجوم فقط (تأثير عدسة طبيعي غير حاد)
      if (r >= 1.25) {
        final glintPaint = Paint()
          ..color = starBaseColor.withValues(alpha: baseAlpha * 0.42)
          ..strokeWidth = 0.65
          ..strokeCap = StrokeCap.round;
        final arm = r * 3.4;
        canvas.drawLine(
          Offset(pos.dx - arm, pos.dy),
          Offset(pos.dx + arm, pos.dy),
          glintPaint,
        );
        canvas.drawLine(
          Offset(pos.dx, pos.dy - arm),
          Offset(pos.dx, pos.dy + arm),
          glintPaint,
        );
      }
    }

    // هلال سماوي دقيق وواقعي في الزاوية العليا اليمنى
    final moonCenter = Offset(w * 0.84, h * 0.11);
    const moonR = 8.5;
    final outerCircle = Path()
      ..addOval(Rect.fromCircle(center: moonCenter, radius: moonR));
    final innerCut = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(moonCenter.dx - 3.6, moonCenter.dy - 1.8),
          radius: moonR * 0.86,
        ),
      );
    final crescent = Path.combine(PathOperation.difference, outerCircle, innerCut);
    canvas.drawPath(
      crescent,
      Paint()
        ..color = starBaseColor.withValues(alpha: isDark ? 0.40 : 0.28)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _SereneMihrabArchPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isDark != isDark;
}

/// رسّام النمط الهندسي الإسلامي الأندلسي — شبيكة نجوم ثمانية متشابكة دقيقة
/// مستوحاة من الزليج الأندلسي الأصيل بخطوط رفيعة لا تزاحم المحتوى.
class AndalusiPatternPainter extends CustomPainter {
  const AndalusiPatternPainter({
    required this.color,
    this.tileSize = 104,
    this.strokeWidth = 0.8,
  });

  final Color color;
  final double tileSize;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final innerPaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.78;

    final cols = (size.width / tileSize).ceil() + 2;
    final rows = (size.height / tileSize).ceil() + 2;
    final half = tileSize * 0.5;
    final starR = tileSize * 0.21;
    final innerDotPaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.5)
      ..style = PaintingStyle.fill;

    for (var row = -1; row < rows; row++) {
      for (var col = -1; col < cols; col++) {
        final cx = col * tileSize + (row.isOdd ? half : 0.0);
        final cy = row * tileSize * 0.5;

        // 1. المعيّن الهندسي الشبكي المتصل
        final outer = Path()
          ..moveTo(cx, cy - half)
          ..lineTo(cx + half, cy)
          ..lineTo(cx, cy + half)
          ..lineTo(cx - half, cy)
          ..close();
        canvas.drawPath(outer, paint);

        // 2. وريدة ثمانية أندلسية (8-pointed girih rosette) متناسقة بلا مربعات حادة
        final rosette = Path();
        const points = 16;
        for (var i = 0; i < points; i++) {
          final angle = (i * math.pi) / 8;
          final r = i.isEven ? starR : starR * 0.58;
          final px = cx + r * math.cos(angle);
          final py = cy + r * math.sin(angle);
          if (i == 0) {
            rosette.moveTo(px, py);
          } else {
            rosette.lineTo(px, py);
          }
        }
        rosette.close();
        canvas.drawPath(rosette, innerPaint);
        canvas.drawCircle(Offset(cx, cy), 1.3, innerDotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant AndalusiPatternPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.tileSize != tileSize ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// فاصل أندلسي زخرفي رشيق بنجمة مركزية للفصل بين الأقسام والنتائج.
class AndalusiDivider extends StatelessWidget {
  const AndalusiDivider({
    super.key,
    this.label,
    this.margin = const EdgeInsets.symmetric(vertical: 12),
  });

  final String? label;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = (isDark ? AppColors.goldOnDark : AppColors.goldDeep)
        .withValues(alpha: 0.34);
    final starColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Padding(
      padding: margin,
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.transparent, lineColor],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: label != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _StarGem(color: starColor, size: 7),
                      const SizedBox(width: 6),
                      Text(
                        label!,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: starColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _StarGem(color: starColor, size: 7),
                    ],
                  )
                : _StarGem(color: starColor, size: 9),
          ),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [lineColor, Colors.transparent],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StarGem extends StatelessWidget {
  const _StarGem({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.22),
          border: Border.all(color: color.withValues(alpha: 0.75), width: 1),
          borderRadius: BorderRadius.circular(1.5),
        ),
      ),
    );
  }
}

/// حركة دخول لطيفة متدرجة لعناصر الشاشة لتخفيف جمود الواجهة.
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.duration = const Duration(milliseconds: 340),
  });

  final Widget child;
  final int index;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final delayMs = (index.clamp(0, 8) * 35);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: duration.inMilliseconds + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 10),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

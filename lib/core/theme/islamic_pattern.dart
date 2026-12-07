import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// خلفية معمارية أندلسية أصيلة — شبيكة نجوم ثمانية متصلة على كامل الشاشة،
/// مع قوس محرابي مفصّص وتاج هندسي أندلسي واضح في أعلى الواجهة يتدرّج برقي.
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
    final patternColor =
        color ?? (isDark ? AppColors.goldOnDark : AppColors.gold);
    final tileOpacity = opacity ?? (isDark ? 0.085 : 0.095);
    final archOpacity = isDark ? 0.30 : 0.32;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        // 1. نسيج النجمة الثمانية الأندلسية على كامل الخلفية
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: AndalusiPatternPainter(
                  color: patternColor.withValues(alpha: tileOpacity),
                  tileSize: tileSize,
                  strokeWidth: 0.85,
                ),
              ),
            ),
          ),
        ),
        // 2. توهّج محرابي ذهبي هادئ في أعلى الشاشة
        if (showTopArchGlow)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 260,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -1.05),
                    radius: 1.35,
                    colors: [
                      patternColor.withValues(alpha: isDark ? 0.16 : 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        // 3. قوس محرابي أندلسي مفصّص مع نجمة ثمانية أندلسية بارزة في الصدارة
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 225,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SereneMihrabArchPainter(
                  color: patternColor.withValues(alpha: archOpacity),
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
  const _SereneMihrabArchPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final primaryStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final secondaryStroke = Paint()
      ..color = color.withValues(alpha: color.a * 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final softFill = Paint()
      ..color = color.withValues(alpha: color.a * 0.18)
      ..style = PaintingStyle.fill;

    // 1. القوس الأندلسي الخارجي الكبير (Pointed Andalusi Mihrab Arch)
    final outerArch = Path()
      ..moveTo(0, h * 0.72)
      ..cubicTo(w * 0.12, h * 0.28, w * 0.34, h * 0.14, w * 0.5, h * 0.09)
      ..cubicTo(w * 0.66, h * 0.14, w * 0.88, h * 0.28, w, h * 0.72);
    canvas.drawPath(outerArch, primaryStroke);

    // 2. القوس الداخلي المفصّص (Scalloped / Lobulated Alhambra-style Arch)
    final lobedArch = Path();
    const lobes = 9;
    for (var i = 0; i < lobes; i++) {
      final t0 = i / lobes;
      final t1 = (i + 1) / lobes;
      final tm = (t0 + t1) * 0.5;
      Offset archPt(double t) {
        final x = w * (0.06 + 0.88 * t);
        final norm = (t - 0.5) * 2; // -1..1
        final y = h * (0.17 + 0.58 * norm * norm);
        return Offset(x, y);
      }

      final p0 = archPt(t0);
      final p1 = archPt(t1);
      final pm = archPt(tm);
      // نتوء داخلي لطيف لكل فصّ معماري
      final dx = pm.dx - w * 0.5;
      final dip = Offset(
        pm.dx - dx * 0.06,
        pm.dy + (i == lobes ~/ 2 ? 9.0 : 7.5),
      );
      if (i == 0) lobedArch.moveTo(p0.dx, p0.dy);
      lobedArch.quadraticBezierTo(dip.dx, dip.dy, p1.dx, p1.dy);
    }
    canvas.drawPath(lobedArch, secondaryStroke);

    // 3. النجمة الثمانية الأندلسية المزدوجة في ذروة المحراب (خاتم سليمان)
    final cx = w * 0.5;
    final cy = h * 0.09;
    const outerR = 16.0;
    const innerR = 11.5;

    final starPaint = Paint()
      ..color = color.withValues(alpha: (color.a * 1.15).clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;

    void drawEightStar(Offset center, double r) {
      canvas.drawRect(
        Rect.fromCenter(center: center, width: r * 1.42, height: r * 1.42),
        starPaint,
      );
      final diamond = Path()
        ..moveTo(center.dx, center.dy - r)
        ..lineTo(center.dx + r, center.dy)
        ..lineTo(center.dx, center.dy + r)
        ..lineTo(center.dx - r, center.dy)
        ..close();
      canvas.drawPath(diamond, softFill);
      canvas.drawPath(diamond, starPaint);
    }

    drawEightStar(Offset(cx, cy), outerR);
    canvas.drawCircle(Offset(cx, cy), innerR * 0.35, starPaint);

    // 4. نجمتان جانبيتان لتوازن الواجهة المعمارية
    drawEightStar(Offset(w * 0.14, h * 0.23), 9.5);
    drawEightStar(Offset(w * 0.86, h * 0.23), 9.5);
  }

  @override
  bool shouldRepaint(covariant _SereneMihrabArchPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// رسّام النمط الهندسي الإسلامي الأندلسي — شبيكة نجوم ثمانية متقاطعة ومعينات
/// متصلة تعكس روح الفسيفساء الأندلسية دون تشويش القراءة.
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
      ..color = color.withValues(alpha: color.a * 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.85;

    final cols = (size.width / tileSize).ceil() + 2;
    final rows = (size.height / tileSize).ceil() + 2;
    final half = tileSize * 0.5;
    final starR = tileSize * 0.23;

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

        // 2. نجمة ثمانية أندلسية متمركزة داخل كل وحدة
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(cx, cy),
            width: starR * 1.42,
            height: starR * 1.42,
          ),
          innerPaint,
        );
        final diamond = Path()
          ..moveTo(cx, cy - starR)
          ..lineTo(cx + starR, cy)
          ..lineTo(cx, cy + starR)
          ..lineTo(cx - starR, cy)
          ..close();
        canvas.drawPath(diamond, innerPaint);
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

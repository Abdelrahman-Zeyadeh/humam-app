import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// خلفية زخرفية هندسية مستلهمة من العمارة الإسلامية والأندلسية (نجمة ثمانية
/// وعقود متشابكة دقيقة) تضفي طابعاً متكاملاً دون تشويش القراءة.
class IslamicPatternBackground extends StatelessWidget {
  const IslamicPatternBackground({
    super.key,
    required this.child,
    this.opacity,
    this.tileSize = 96,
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
    final accent = themeAccent(context);
    final patternColor =
        color ?? (isDark ? AppColors.goldOnDark : AppColors.goldDeep);
    final effectiveOpacity = opacity ?? (isDark ? 0.030 : 0.038);

    return Stack(
      fit: StackFit.passthrough,
      children: [
        if (showTopArchGlow)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 220,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -1.1),
                    radius: 1.35,
                    colors: [
                      accent.withValues(alpha: isDark ? 0.10 : 0.07),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: AndalusiPatternPainter(
                  color: patternColor.withValues(alpha: effectiveOpacity),
                  tileSize: tileSize,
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

/// رسّام النمط الهندسي الإسلامي الهادئ (شبيكة معينات متداخلة وخطوط أندلسية رفيعة
/// خالية من التكدّس البصري).
class AndalusiPatternPainter extends CustomPainter {
  const AndalusiPatternPainter({
    required this.color,
    this.tileSize = 96,
    this.strokeWidth = 0.75,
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

    final cols = (size.width / tileSize).ceil() + 2;
    final rows = (size.height / tileSize).ceil() + 2;
    final half = tileSize * 0.5;
    final inner = tileSize * 0.24;

    for (var row = -1; row < rows; row++) {
      for (var col = -1; col < cols; col++) {
        final cx = col * tileSize + (row.isOdd ? half : 0.0);
        final cy = row * tileSize * 0.5;
        // معيّن خارجي رشيق يشكّل شبيكة أندلسية متصلة
        final outer = Path()
          ..moveTo(cx, cy - half)
          ..lineTo(cx + half, cy)
          ..lineTo(cx, cy + half)
          ..lineTo(cx - half, cy)
          ..close();
        canvas.drawPath(outer, paint);

        // معيّن داخلي مائل بـ 45 درجة (مربّع صغير متقاطع)
        final mid = Path()
          ..addRect(
            Rect.fromCenter(
              center: Offset(cx, cy),
              width: inner * 1.4,
              height: inner * 1.4,
            ),
          );
        canvas.drawPath(mid, paint);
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
        .withValues(alpha: 0.28);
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

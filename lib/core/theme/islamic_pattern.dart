import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'app_colors.dart';

/// خلفية معمارية أندلسية أصيلة — شبيكة خاتم أندلسي متصلة ثنائية اللون
/// (زمردي + ذهبي)، تتصدّرها طاقة محرابية مقنطرة وشَمْسَتَان متوازنتان
/// بوضوح بصري غني لا يطغى على قراءة المحتوى.
class IslamicPatternBackground extends StatelessWidget {
  const IslamicPatternBackground({
    super.key,
    required this.child,
    this.opacity,
    this.tileSize = 116,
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
    final primaryAccent =
        color ?? (isDark ? AppColors.goldOnDark : AppColors.green);
    final secondaryAccent =
        isDark ? AppColors.greenOnDark : AppColors.goldDeep;
    final effectiveOpacity = opacity ?? (isDark ? 0.048 : 0.040);

    return Stack(
      fit: StackFit.passthrough,
      children: [
        // عزل الطبقة الزخرفية الثابتة في RepaintBoundary لمنع إعادة رسمها
        // مع كل تمرير أو حركة داخل الشاشة.
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // ١. شبكة خاتم أندلسي رقيقة وهادئة لا تزاحم المحتوى ولا تجهد العين
                  CustomPaint(
                    isComplex: true,
                    willChange: false,
                    painter: AndalusiPatternPainter(
                      color: primaryAccent.withValues(alpha: effectiveOpacity),
                      accentColor: secondaryAccent.withValues(
                        alpha: effectiveOpacity * 0.72,
                      ),
                      tileSize: tileSize,
                      strokeWidth: isDark ? 0.7 : 0.75,
                    ),
                  ),
                  // ٢. إضاءة علوية دافئة شديدة اللطف دون خطوط أو أقواس مزعجة
                  if (showTopArchGlow)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 220,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0, -1.1),
                            radius: 1.25,
                            colors: [
                              (isDark ? AppColors.goldOnDark : AppColors.gold)
                                  .withValues(alpha: isDark ? 0.055 : 0.06),
                              (isDark ? AppColors.greenOnDark : AppColors.green)
                                  .withValues(alpha: isDark ? 0.025 : 0.02),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  // ٣. شمسة واحدة خفيفة جداً بالزاوية العلوية تمنح الهوية دون تكرار مبالغ
                  PositionedDirectional(
                    top: -54,
                    start: -52,
                    child: IslamicRosetteWatermark(
                      size: 168,
                      color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                      opacity: isDark ? 0.045 : 0.04,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// رسّام النمط الهندسي الإسلامي الأندلسي — شبيكة خاتم ثماني مترابطة مع
/// نجوم بينية ووصلات لوزية مستوحاة من الزليج والجبص الأندلسي.
class AndalusiPatternPainter extends CustomPainter {
  const AndalusiPatternPainter({
    required this.color,
    this.accentColor,
    this.tileSize = 86,
    this.strokeWidth = 0.95,
  });

  final Color color;
  final Color? accentColor;
  final double tileSize;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final mainPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeJoin = StrokeJoin.round;

    final finePaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.68)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.72
      ..strokeJoin = StrokeJoin.round;

    final secondary = accentColor ?? color;
    final accentStroke = Paint()
      ..color = secondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.85
      ..strokeJoin = StrokeJoin.round;

    final accentDot = Paint()
      ..color = secondary.withValues(alpha: (secondary.a * 1.15).clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;

    final cols = (size.width / tileSize).ceil() + 2;
    final rows = (size.height / (tileSize * 0.5)).ceil() + 2;
    final half = tileSize * 0.5;
    final khatamR = tileSize * 0.25;
    final crossR = tileSize * 0.125;

    final mainPath = Path();
    final finePath = Path();
    final accentPath = Path();
    final dotPath = Path();

    void addSquare(Path target, Offset c, double r, double angle) {
      for (var i = 0; i < 4; i++) {
        final a = angle + i * math.pi / 2;
        final x = c.dx + r * math.cos(a);
        final y = c.dy + r * math.sin(a);
        if (i == 0) {
          target.moveTo(x, y);
        } else {
          target.lineTo(x, y);
        }
      }
      target.close();
    }

    for (var row = -1; row < rows; row++) {
      for (var col = -1; col < cols; col++) {
        final cx = col * tileSize + (row.isOdd ? half : 0.0);
        final cy = row * tileSize * 0.5;
        final center = Offset(cx, cy);

        // ١. المعيّن الشبكي المتصل الرشيق
        mainPath
          ..moveTo(cx, cy - half)
          ..lineTo(cx + half, cy)
          ..lineTo(cx, cy + half)
          ..lineTo(cx - half, cy)
          ..close();

        // ٢. نجمة خاتم ثمانية نقية بدون ازدحام خطوط داخلية
        addSquare(mainPath, center, khatamR, 0);
        addSquare(accentPath, center, khatamR, math.pi / 4);

        // ٣. معين بيني صغير عند الوصلات فقط
        addSquare(finePath, Offset(cx + half, cy), crossR * 0.58, math.pi / 4);
        dotPath.addOval(Rect.fromCircle(center: center, radius: 1.25));
      }
    }

    canvas.drawPath(mainPath, mainPaint);
    canvas.drawPath(finePath, finePaint);
    canvas.drawPath(accentPath, accentStroke);
    canvas.drawPath(dotPath, accentDot);
  }

  @override
  bool shouldRepaint(covariant AndalusiPatternPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.accentColor != accentColor ||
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

/// نجمة ثمانية هندسية إسلامية رقيقة توضَع في زاوية البطاقة بهدوء
/// لإضفاء روح «هُمَام» دون ازدحام بصري.
class IslamicRosetteWatermark extends StatelessWidget {
  const IslamicRosetteWatermark({
    super.key,
    this.size = 112,
    this.color,
    this.opacity,
  });

  final double size;
  final Color? color;
  final double? opacity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final strokeColor =
        color ?? (isDark ? AppColors.goldOnDark : AppColors.green);
    final effectiveOpacity = opacity ?? (isDark ? 0.042 : 0.035);
    return IgnorePointer(
      child: RepaintBoundary(
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            isComplex: true,
            willChange: false,
            painter: _EightPointRosettePainter(
              color: strokeColor.withValues(alpha: effectiveOpacity),
            ),
          ),
        ),
      ),
    );
  }
}

class _EightPointRosettePainter extends CustomPainter {
  const _EightPointRosettePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = math.min(cx, cy) * 0.94;
    final mainPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeJoin = StrokeJoin.round;
    final finePaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    final dotPaint = Paint()
      ..color = color.withValues(alpha: (color.a * 1.15).clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;

    // دوائر متحدة المركز
    canvas.drawCircle(Offset(cx, cy), r, mainPaint);
    canvas.drawCircle(Offset(cx, cy), r * 0.90, finePaint);
    canvas.drawCircle(Offset(cx, cy), r * 0.64, mainPaint);
    canvas.drawCircle(Offset(cx, cy), r * 0.36, finePaint);
    canvas.drawCircle(Offset(cx, cy), r * 0.14, mainPaint);

    // شمسة نجمية ذات ١٢ شعبة + بتلات داخلية
    final star = Path();
    const rays = 24;
    for (var i = 0; i < rays; i++) {
      final a = i * (2 * math.pi / rays);
      final rad = i.isEven ? r * 0.88 : r * 0.62;
      final px = cx + rad * math.cos(a);
      final py = cy + rad * math.sin(a);
      if (i == 0) {
        star.moveTo(px, py);
      } else {
        star.lineTo(px, py);
      }
    }
    star.close();
    canvas.drawPath(star, mainPaint);

    // مربّعان متداخلان (خاتم ثماني أندلسي) وسط الشمسة
    void drawSquare(double radius, double angle, Paint p) {
      final path = Path();
      for (var i = 0; i < 4; i++) {
        final a = angle + i * math.pi / 2;
        final x = cx + radius * math.cos(a);
        final y = cy + radius * math.sin(a);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      canvas.drawPath(path, p);
    }

    drawSquare(r * 0.56, 0, finePaint);
    drawSquare(r * 0.56, math.pi / 4, finePaint);

    // أشعة شعاعية ونقاط لؤلؤية على المحيط الخارجي
    for (var i = 0; i < 12; i++) {
      final a = i * (2 * math.pi / 12);
      canvas.drawLine(
        Offset(cx + r * 0.14 * math.cos(a), cy + r * 0.14 * math.sin(a)),
        Offset(cx + r * 0.88 * math.cos(a), cy + r * 0.88 * math.sin(a)),
        finePaint,
      );
      canvas.drawCircle(
        Offset(cx + r * 0.95 * math.cos(a), cy + r * 0.95 * math.sin(a)),
        1.6,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EightPointRosettePainter old) =>
      old.color != color;
}

/// فاصل أفقي ذهبي شعري يتوسطه معين هندسي صغير.
class GoldHairlineDivider extends StatelessWidget {
  const GoldHairlineDivider({
    super.key,
    this.horizontalPadding = 0,
    this.opacity,
  });

  final double horizontalPadding;
  final double? opacity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final lineAlpha = opacity ?? (isDark ? 0.28 : 0.34);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 0.7,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    gold.withValues(alpha: lineAlpha),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Transform.rotate(
              angle: math.pi / 4,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: lineAlpha * 0.55),
                  border: Border.all(
                    color: gold.withValues(alpha: (lineAlpha + 0.18).clamp(0, 1)),
                    width: 0.85,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 0.7,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    gold.withValues(alpha: lineAlpha),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة هُمَام المزخرفة بهدوء: سطح عاجي/فحمي دافئ + إطار ذهبي شعري رفيع
/// + نجمة ثمانية خفيفة بالزاوية العلوية.
class HumamOrnamentCard extends StatelessWidget {
  const HumamOrnamentCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.showRosette = false,
    this.rosetteSize = 96,
    this.borderColor,
    this.backgroundColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool showRosette;
  final double rosetteSize;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = backgroundColor ??
        (isDark ? AppColors.surfaceDark : const Color(0xFFFDFBF6));
    final border = borderColor ??
        (isDark
            ? AppColors.goldOnDark.withValues(alpha: 0.24)
            : AppColors.gold.withValues(alpha: 0.40));

    final content = Stack(
      children: [
        if (showRosette)
          PositionedDirectional(
            top: -rosetteSize * 0.28,
            end: -rosetteSize * 0.26,
            child: IslamicRosetteWatermark(size: rosetteSize),
          ),
        Padding(padding: padding, child: child),
      ],
    );

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: border, width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: content,
            ),
    );
  }
}

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// منطقة اللمس والعداد الرئيسي التفاعلي الفاخر بملء الشاشة:
/// - قرص تفاعلي إسلامي فاخر بحواف ذهبية مزدوجة وظلال ناعمة تنبض مع اللمس.
/// - رسم خرزات المسبحة المضيئة (Islamic Beads Ring) حول المحيط مع شريط تقدم سلس.
/// - تفاعل لمسي ناعم وتأثير نبض بصري (Breathing Scale & Glow).
/// - أرقام عريضة واضحة للقراءة السريعة ونص الذكر المختار بخط إسلامي أنيق.
class TasbihCounterDial extends StatelessWidget {
  const TasbihCounterDial({
    super.key,
    required this.scaleAnimation,
    required this.onTap,
    required this.isDark,
    required this.accent,
    required this.surface,
    required this.fg,
    required this.targetGoal,
    required this.progress,
    required this.selectedPhrase,
    required this.count,
  });

  final Animation<double> scaleAnimation;
  final VoidCallback onTap;
  final bool isDark;
  final Color accent;
  final Color surface;
  final Color fg;
  final int targetGoal;
  final double progress;
  final String selectedPhrase;
  final int count;

  @override
  Widget build(BuildContext context) {
    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;
    final primaryAccent = accent == Colors.teal ? AppColors.emeraldPrimary : accent;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: ScaleTransition(
          scale: scaleAnimation,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? primaryAccent.withValues(alpha: 0.22)
                      : goldColor.withValues(alpha: 0.16),
                  blurRadius: 46,
                  spreadRadius: 4,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // الحلقة الخارجية المزخرفة بنقاط الخرز والتقدم الدائري
                CustomPaint(
                  size: const Size(280, 280),
                  painter: _TasbihBeadsPainter(
                    progress: progress,
                    targetGoal: targetGoal,
                    accentColor: goldColor,
                    trackColor: isDark
                        ? Colors.white.withValues(alpha: 0.07)
                        : goldColor.withValues(alpha: 0.14),
                  ),
                ),

                // القرص الداخلي الملموس (Inner Luminous Dial)
                Container(
                  width: 236,
                  height: 236,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.2),
                      radius: 0.85,
                      colors: isDark
                          ? [
                              AppColors.surfaceDark,
                              AppColors.bgDark,
                            ]
                          : [
                              Colors.white,
                              const Color(0xFFF9F6ED),
                            ],
                    ),
                    border: Border.all(
                      color: goldColor.withValues(alpha: isDark ? 0.35 : 0.4),
                      width: 1.6,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // حلقة زخرفية داخلية خافتة (Arabesque Inner Ring)
                      Container(
                        width: 216,
                        height: 216,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : goldColor.withValues(alpha: 0.12),
                            width: 1,
                          ),
                        ),
                      ),

                      // المحتوى الداخلي للعداد
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // نص الذكر المختار
                            Container(
                              constraints: const BoxConstraints(maxWidth: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (isDark
                                        ? primaryAccent
                                        : goldColor)
                                    .withValues(alpha: 0.09),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                selectedPhrase,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : primaryAccent,
                                  height: 1.25,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),

                            // رقم العداد الكبير
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 140),
                              transitionBuilder: (child, animation) =>
                                  ScaleTransition(scale: animation, child: child),
                              child: Text(
                                '$count',
                                key: ValueKey<int>(count),
                                style: TextStyle(
                                  fontSize: 68,
                                  fontWeight: FontWeight.w900,
                                  fontFamily: 'IBMPlexSansArabic',
                                  color: isDark ? Colors.white : primaryAccent,
                                  height: 1.05,
                                  letterSpacing: -1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),

                            // شارة الهدف أو العد المفتوح
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.black.withValues(alpha: 0.25)
                                    : const Color(0xFFEBE4D3),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: goldColor.withValues(alpha: 0.2),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    targetGoal > 0
                                        ? Icons.track_changes_rounded
                                        : Icons.all_inclusive_rounded,
                                    size: 13,
                                    color: goldColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    targetGoal > 0
                                        ? 'الهدف: $targetGoal'
                                        : 'عدّ مفتوح',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.75)
                                          : const Color(0xFF4A5568),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// راسم خرزات المسبحة المضيئة ومؤشر التقدم المنحني
class _TasbihBeadsPainter extends CustomPainter {
  _TasbihBeadsPainter({
    required this.progress,
    required this.targetGoal,
    required this.accentColor,
    required this.trackColor,
  });

  final double progress;
  final int targetGoal;
  final Color accentColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 8;

    // 1. رسم مسار الحلقة الخلفية
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0;

    canvas.drawCircle(center, radius, trackPaint);

    // 2. إذا كان هناك هدف، رسم قوس التقدم المضيء
    if (targetGoal > 0 && progress > 0) {
      final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);
      final progressPaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 7.0;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2, // البدء من أعلى القرص
        sweepAngle,
        false,
        progressPaint,
      );
    }

    // 3. رسم خرزات صغيرة إسلامية (Bead Dots) على المحيط
    const totalBeads = 33;
    final beadRadius = targetGoal == 33 ? 2.5 : 2.0;

    for (int i = 0; i < totalBeads; i++) {
      final angle = (-math.pi / 2) + (2 * math.pi * (i / totalBeads));
      final beadX = center.dx + (radius * math.cos(angle));
      final beadY = center.dy + (radius * math.sin(angle));

      final isCompleted = targetGoal > 0 && (i / totalBeads) <= progress;

      final beadPaint = Paint()
        ..color = isCompleted
            ? accentColor
            : accentColor.withValues(alpha: 0.25)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(Offset(beadX, beadY), beadRadius, beadPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _TasbihBeadsPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.targetGoal != targetGoal ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.trackColor != trackColor;
  }
}

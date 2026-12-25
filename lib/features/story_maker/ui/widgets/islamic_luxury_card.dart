import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// قوالب تصميم بطاقات وخلفيات هُمَام الأربعة المتميزة.
enum HumamCardTemplate {
  mihrab('المحراب'),
  editorial('تحريري'),
  rosette('شمسة'),
  minimal('صفاء');

  const HumamCardTemplate(this.label);
  final String label;
}

/// لوحة ألوان هادئة ومتناسقة لخلفيات وبطاقات هُمَام.
class HumamWallpaperPalette {
  const HumamWallpaperPalette({
    required this.id,
    required this.name,
    required this.colors,
    required this.textColor,
    required this.accentColor,
    this.isLight = false,
  });

  final String id;
  final String name;
  final List<Color> colors;
  final Color textColor;
  final Color accentColor;
  final bool isLight;
}

/// مجموعة الألوان الهادئة والمختارة بعناية (معمارية إسلامية وأندلسية).
const List<HumamWallpaperPalette> kHumamWallpaperPalettes = [
  HumamWallpaperPalette(
    id: 'emerald',
    name: 'زمرد السكينة',
    colors: [Color(0xFF17453A), Color(0xFF0C2B23), Color(0xFF061712)],
    textColor: Color(0xFFFBF6EA),
    accentColor: Color(0xFFDFC487),
  ),
  HumamWallpaperPalette(
    id: 'parchment',
    name: 'رقّ دمشقي',
    colors: [Color(0xFFF7F0E2), Color(0xFFEBDDC0), Color(0xFFDCC69D)],
    textColor: Color(0xFF2B2114),
    accentColor: Color(0xFF8C6B28),
    isLight: true,
  ),
  HumamWallpaperPalette(
    id: 'olive',
    name: 'فجر زيتوني',
    colors: [Color(0xFF56665A), Color(0xFF39453D), Color(0xFF222A24)],
    textColor: Color(0xFFF7F4EC),
    accentColor: Color(0xFFE0CFA5),
  ),
  HumamWallpaperPalette(
    id: 'midnight',
    name: 'ليل المدينة',
    colors: [Color(0xFF243447), Color(0xFF15212E), Color(0xFF0B121A)],
    textColor: Color(0xFFF3EFE6),
    accentColor: Color(0xFFE0C892),
  ),
  HumamWallpaperPalette(
    id: 'clay',
    name: 'أقواس طينية',
    colors: [Color(0xFF6B4C3F), Color(0xFF473027), Color(0xFF291B16)],
    textColor: Color(0xFFFAF2E8),
    accentColor: Color(0xFFEBC89E),
  ),
  HumamWallpaperPalette(
    id: 'amber',
    name: 'عنبر هُمَام',
    colors: [Color(0xFF3A2111), Color(0xFF241309), Color(0xFF130904)],
    textColor: Color(0xFFFBF3E4),
    accentColor: Color(0xFFDAB764),
  ),
  HumamWallpaperPalette(
    id: 'burgundy',
    name: 'عنابي وقار',
    colors: [Color(0xFF47202D), Color(0xFF2D121B), Color(0xFF17080D)],
    textColor: Color(0xFFF9EFF1),
    accentColor: Color(0xFFE0B8A4),
  ),
  HumamWallpaperPalette(
    id: 'obsidian',
    name: 'فحمي مذهّب',
    colors: [Color(0xFF222523), Color(0xFF161817), Color(0xFF0C0D0D)],
    textColor: Color(0xFFF6F2E9),
    accentColor: Color(0xFFD8B665),
  ),
  HumamWallpaperPalette(
    id: 'sage_mist',
    name: 'ندى الفجر',
    colors: [Color(0xFFE8EFEC), Color(0xFFD2DDD8), Color(0xFFB9C9C2)],
    textColor: Color(0xFF182C26),
    accentColor: Color(0xFF7D6326),
    isLight: true,
  ),
];

/// بطاقة وخلفية هُمَام المعمارية بنسبة 9:16 (مع دعم المربع) —
/// تحمل خلفية محراب إسلامي هادئ في العمق، وتيبوغرافيا عربية متوازنة
/// تضمن وضوح التشكيل والرسم العثماني وعدم اقتصاص أي نص،
/// مع دعم طبقتَي التعتيم (Scrim) والضبابية (Blur) للصور المخصصة.
class IslamicLuxuryCard extends StatelessWidget {
  const IslamicLuxuryCard({
    super.key,
    required this.mainText,
    this.badgeText = 'كرر تؤجر',
    this.topTitle = 'هُمَام',
    this.footerText = 'ذكّر غيرك',
    this.footerIcon = Icons.auto_awesome_outlined,
    this.gradientColors = const [
      Color(0xFF17453A),
      Color(0xFF0C2B23),
      Color(0xFF061712),
    ],
    this.textColor = const Color(0xFFFBF6EA),
    this.accentGold = const Color(0xFFDFC487),
    this.fontSize = 24.0,
    this.width = 270,
    this.height = 480,
    this.fontFamily = 'AmiriQuran',
    this.subText,
    this.customImagePath,
    this.overlayDarkness = 0.45,
    this.backgroundBlur = 0.0,
    this.showDecorativeFrame = true,
    this.showMihrabArch = true,
    this.template,
    this.isLightPalette = false,
    this.showTopBrand = true,
    this.showFooter = true,
  });

  final String mainText;
  final String badgeText;
  final String topTitle;
  final String footerText;
  final IconData footerIcon;
  final List<Color> gradientColors;
  final Color textColor;
  final Color accentGold;
  final double fontSize;
  final double width;
  final double height;
  final String fontFamily;
  final String? subText;
  final String? customImagePath;
  final double overlayDarkness;
  final double backgroundBlur;
  final bool showDecorativeFrame;
  final bool showMihrabArch;
  final HumamCardTemplate? template;
  final bool isLightPalette;
  final bool showTopBrand;
  final bool showFooter;

  /// حساب الحجم الأمثل للنص تلقائياً بناءً على طوله لتفادي أي قطع أو فيضان.
  double _calculateDynamicFontSize(String text, double baseSize) {
    final clean = text.trim();
    final len = clean.length;
    final hasSub = subText != null && subText!.trim().isNotEmpty;
    final subPenalty = hasSub ? 0.88 : 1.0;
    final scale = (baseSize / 24.0) * subPenalty;

    if (len < 32) {
      return (25.5 * scale).clamp(18.0, 32.0);
    } else if (len < 72) {
      return (21.5 * scale).clamp(15.5, 26.0);
    } else if (len < 140) {
      return (17.5 * scale).clamp(13.0, 21.0);
    } else if (len < 240) {
      return (14.5 * scale).clamp(11.0, 17.5);
    } else {
      return (12.2 * scale).clamp(9.8, 14.5);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasCustomBg =
        customImagePath != null && File(customImagePath!).existsSync();
    final isAmiri = fontFamily == 'AmiriQuran';
    final computedFontSize = _calculateDynamicFontSize(mainText, fontSize);
    final effectiveLight = !hasCustomBg && isLightPalette;
    final effectiveText = hasCustomBg ? const Color(0xFFFBF6EA) : textColor;
    final effectiveAccent = hasCustomBg ? const Color(0xFFE5C989) : accentGold;
    final isCompactCard = height <= width * 1.15;

    return ClipRRect(
      borderRadius: BorderRadius.circular(isCompactCard ? 24 : 26),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(isCompactCard ? 24 : 26),
          gradient: hasCustomBg
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: gradientColors,
                ),
          border: Border.all(
            color: effectiveAccent.withValues(alpha: effectiveLight ? 0.34 : 0.32),
            width: 1.2,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // صورة الخلفية المخصصة مع الضبابية والتعتيم القابلين للضبط
            if (hasCustomBg) ...[
              Positioned.fill(
                child: backgroundBlur > 0.1
                    ? ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: backgroundBlur,
                          sigmaY: backgroundBlur,
                        ),
                        child: Image.file(
                          File(customImagePath!),
                          fit: BoxFit.cover,
                        ),
                      )
                    : Image.file(
                        File(customImagePath!),
                        fit: BoxFit.cover,
                      ),
              ),
              Positioned.fill(
                child: ColoredBox(
                  color: const Color(0xFF0A1411).withValues(
                    alpha: overlayDarkness.clamp(0.0, 0.88),
                  ),
                ),
              ),
            ],

            // الخلفية المعمارية بحسب القالب المختار (المحراب واحد من ٤ قوالب متميزة)
            Builder(
              builder: (_) {
                final activeTemplate = template ??
                    (showMihrabArch
                        ? HumamCardTemplate.mihrab
                        : HumamCardTemplate.editorial);
                return switch (activeTemplate) {
                  HumamCardTemplate.mihrab => Positioned.fill(
                      child: CustomPaint(
                        isComplex: true,
                        willChange: false,
                        painter: _MihrabBackgroundPainter(
                          accentColor: effectiveAccent,
                          isLight: effectiveLight,
                          showOutline: showDecorativeFrame,
                          isCompact: isCompactCard,
                          hasCustomBg: hasCustomBg,
                        ),
                      ),
                    ),
                  HumamCardTemplate.editorial => Positioned.fill(
                      child: CustomPaint(
                        painter: _EditorialFramePainter(
                          accentColor: effectiveAccent,
                          isLight: effectiveLight,
                          showOutline: showDecorativeFrame,
                        ),
                      ),
                    ),
                  HumamCardTemplate.rosette => Positioned.fill(
                      child: CustomPaint(
                        isComplex: true,
                        painter: _RosetteMedallionPainter(
                          accentColor: effectiveAccent,
                          isLight: effectiveLight,
                          showOutline: showDecorativeFrame,
                        ),
                      ),
                    ),
                  HumamCardTemplate.minimal => Positioned.fill(
                      child: CustomPaint(
                        painter: _MinimalAccentPainter(
                          accentColor: effectiveAccent,
                          showOutline: showDecorativeFrame,
                        ),
                      ),
                    ),
                };
              },
            ),

            // المحتوى الداخلي المتنفس داخل جوف المحراب
            Padding(
              padding: EdgeInsets.fromLTRB(
                isCompactCard ? 26 : 24,
                isCompactCard ? 28 : height * 0.115,
                isCompactCard ? 26 : 24,
                isCompactCard ? 20 : height * 0.065,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // ١. الترويسة العلوية الهادئة داخل قوس المحراب
                  if (showTopBrand && topTitle.isNotEmpty) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 14,
                          height: 0.8,
                          color: effectiveAccent.withValues(alpha: 0.45),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          topTitle,
                          style: TextStyle(
                            fontFamily: 'AmiriQuran',
                            fontSize: isCompactCard ? 16 : 19,
                            fontWeight: FontWeight.w700,
                            color: effectiveAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 14,
                          height: 0.8,
                          color: effectiveAccent.withValues(alpha: 0.45),
                        ),
                      ],
                    ),
                    SizedBox(height: isCompactCard ? 6 : 10),
                  ],

                  // ٢. شارة المرجع / السورة (أدب التوثيق القرآني)
                  if (badgeText.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: effectiveAccent.withValues(
                            alpha: effectiveLight ? 0.36 : 0.38,
                          ),
                          width: 0.9,
                        ),
                        color: effectiveLight
                            ? effectiveAccent.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.22),
                      ),
                      child: Text(
                        badgeText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'IBMPlexSansArabic',
                          fontSize: isCompactCard ? 10 : 11,
                          fontWeight: FontWeight.w700,
                          color: effectiveLight
                              ? effectiveAccent
                              : effectiveText.withValues(alpha: 0.92),
                        ),
                      ),
                    ),
                  ],

                  // ٣. النص الرئيسي والتفسير المختصر (اختياري) وسط جوف المحراب
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.center,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: width - (isCompactCard ? 54 : 52),
                            maxHeight: height * (isCompactCard ? 0.62 : 0.56),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                mainText,
                                textAlign: TextAlign.center,
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  fontFamily: fontFamily,
                                  fontSize: computedFontSize,
                                  fontWeight: isAmiri
                                      ? FontWeight.w600
                                      : FontWeight.w700,
                                  height: isAmiri ? 1.9 : 1.62,
                                  color: effectiveText,
                                  shadows: effectiveLight
                                      ? null
                                      : [
                                          Shadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.42),
                                            blurRadius: 10,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                ),
                              ),
                              if (subText != null &&
                                  subText!.trim().isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Container(
                                  width: 44,
                                  height: 0.8,
                                  color: effectiveAccent.withValues(alpha: 0.38),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  subText!.trim(),
                                  textAlign: TextAlign.center,
                                  textDirection: TextDirection.rtl,
                                  maxLines: 5,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'IBMPlexSansArabic',
                                    fontSize: (computedFontSize * 0.52)
                                        .clamp(9.8, 12.2),
                                    color: effectiveText.withValues(alpha: 0.8),
                                    height: 1.55,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // ٤. خط القاعدة الهندسي والتذييل الرقيق
                  if (showFooter && footerText.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 28,
                          height: 0.8,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                effectiveAccent.withValues(alpha: 0.45),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Transform.rotate(
                            angle: 0.785398,
                            child: Container(
                              width: 4,
                              height: 4,
                              color: effectiveAccent.withValues(alpha: 0.58),
                            ),
                          ),
                        ),
                        Container(
                          width: 28,
                          height: 0.8,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                effectiveAccent.withValues(alpha: 0.45),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          footerIcon,
                          size: 12,
                          color: effectiveAccent.withValues(alpha: 0.82),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          footerText,
                          style: TextStyle(
                            fontFamily: 'IBMPlexSansArabic',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: effectiveAccent.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// رسّام المحراب المعماري الإسلامي — قوس مدبب أندلسي رشيق ومتوازن،
/// مع إضاءة علوية خفيفة تمنح الخلفية عمقاً هادئاً دون إزعاج النص القرآني.
class _MihrabBackgroundPainter extends CustomPainter {
  const _MihrabBackgroundPainter({
    required this.accentColor,
    required this.isLight,
    required this.showOutline,
    required this.isCompact,
    required this.hasCustomBg,
  });

  final Color accentColor;
  final bool isLight;
  final bool showOutline;
  final bool isCompact;
  final bool hasCustomBg;

  Path _buildMihrabPath({
    required double left,
    required double right,
    required double bottom,
    required double shoulderY,
    required double apexY,
  }) {
    final w = right - left;
    final cx = (left + right) / 2;
    return Path()
      ..moveTo(left, bottom)
      ..lineTo(left, shoulderY)
      // كتف أيسر + تقوّس أندلسي مدبب هادئ نحو القمة
      ..cubicTo(
        left,
        shoulderY - (shoulderY - apexY) * 0.56,
        cx - w * 0.28,
        apexY + (shoulderY - apexY) * 0.14,
        cx,
        apexY,
      )
      // تقوّس أيمن متماثل
      ..cubicTo(
        cx + w * 0.28,
        apexY + (shoulderY - apexY) * 0.14,
        right,
        shoulderY - (shoulderY - apexY) * 0.56,
        right,
        shoulderY,
      )
      ..lineTo(right, bottom)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final padX = w * (isCompact ? 0.08 : 0.09);
    final topApex = h * (isCompact ? 0.055 : 0.058);
    final shoulderY = h * (isCompact ? 0.29 : 0.245);
    final bottomY = h * (isCompact ? 0.945 : 0.948);

    final outerArch = _buildMihrabPath(
      left: padX,
      right: w - padX,
      bottom: bottomY,
      shoulderY: shoulderY,
      apexY: topApex,
    );

    final innerPad = padX + w * 0.035;
    final innerArch = _buildMihrabPath(
      left: innerPad,
      right: w - innerPad,
      bottom: bottomY - h * 0.012,
      shoulderY: shoulderY + h * 0.014,
      apexY: topApex + h * 0.026,
    );

    // ١. تجويف المحراب الداخلي بدرجة إضاءة ناعمة توحي بعمق معماري
    final fillShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: isLight
          ? [
              Colors.white.withValues(alpha: hasCustomBg ? 0.05 : 0.42),
              accentColor.withValues(alpha: 0.04),
              accentColor.withValues(alpha: 0.08),
            ]
          : [
              accentColor.withValues(alpha: hasCustomBg ? 0.10 : 0.14),
              Colors.white.withValues(alpha: hasCustomBg ? 0.02 : 0.035),
              Colors.black.withValues(alpha: hasCustomBg ? 0.14 : 0.18),
            ],
    ).createShader(Rect.fromLTWH(0, topApex, w, bottomY - topApex));

    canvas.drawPath(outerArch, Paint()..shader = fillShader);

    // ٢. هالة نور هادئة أعلى قلب المحراب
    final glowRect = Rect.fromCenter(
      center: Offset(cx, h * (isCompact ? 0.25 : 0.23)),
      width: w * 0.85,
      height: h * 0.42,
    );
    canvas.drawOval(
      glowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accentColor.withValues(alpha: isLight ? 0.12 : 0.15),
            Colors.transparent,
          ],
        ).createShader(glowRect),
    );

    // ٣. أشعة قبّة داخلية رقيقة جداً خلف تاج المحراب (تأثير الكُوّة/الصدفة)
    final rayPaint = Paint()
      ..color = accentColor.withValues(alpha: isLight ? 0.065 : 0.06)
      ..strokeWidth = 0.8;
    final rayOrigin = Offset(cx, topApex + h * 0.115);
    canvas.save();
    canvas.clipPath(innerArch);
    for (var i = -4; i <= 4; i++) {
      final targetX = cx + i * (w * 0.115);
      canvas.drawLine(
        rayOrigin,
        Offset(targetX, topApex - 12),
        rayPaint,
      );
    }
    canvas.restore();

    if (!showOutline) return;

    // ٤. خطوط القوس المزدوجة الدقيقة
    final outerStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..color = accentColor.withValues(alpha: isLight ? 0.36 : 0.42);
    canvas.drawPath(outerArch, outerStroke);

    final innerStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65
      ..color = accentColor.withValues(alpha: isLight ? 0.22 : 0.24);
    canvas.drawPath(innerArch, innerStroke);

    // ٥. مَعِين صغير (تاج) أعلى قمة القوس
    final finialCenter = Offset(cx, topApex - 3.5);
    final finial = Path()
      ..moveTo(finialCenter.dx, finialCenter.dy - 4.5)
      ..lineTo(finialCenter.dx + 3.2, finialCenter.dy)
      ..lineTo(finialCenter.dx, finialCenter.dy + 4.5)
      ..lineTo(finialCenter.dx - 3.2, finialCenter.dy)
      ..close();
    canvas.drawPath(
      finial,
      Paint()..color = accentColor.withValues(alpha: isLight ? 0.48 : 0.62),
    );

    // ٦. ركيزة ناعمة عند كتفي القوس (إيحاء بالعمودين الجانبيين)
    final capPaint = Paint()
      ..color = accentColor.withValues(alpha: isLight ? 0.34 : 0.36)
      ..strokeWidth = 1.1;
    canvas.drawLine(
      Offset(padX - 4, shoulderY),
      Offset(innerPad + 3, shoulderY),
      capPaint,
    );
    canvas.drawLine(
      Offset(w - innerPad - 3, shoulderY),
      Offset(w - padX + 4, shoulderY),
      capPaint,
    );

    // ٧. قوس نجمي خفيف على الزاويتين العلويتين (توازن أندلسي)
    final spandrelPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65
      ..color = accentColor.withValues(alpha: isLight ? 0.16 : 0.16);
    canvas.drawCircle(
      Offset(padX + w * 0.04, topApex + h * 0.025),
      w * 0.022,
      spandrelPaint,
    );
    canvas.drawCircle(
      Offset(w - padX - w * 0.04, topApex + h * 0.025),
      w * 0.022,
      spandrelPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _MihrabBackgroundPainter oldDelegate) {
    return oldDelegate.accentColor != accentColor ||
        oldDelegate.isLight != isLight ||
        oldDelegate.showOutline != showOutline ||
        oldDelegate.isCompact != isCompact ||
        oldDelegate.hasCustomBg != hasCustomBg;
  }
}

class _EditorialFramePainter extends CustomPainter {
  const _EditorialFramePainter({
    required this.accentColor,
    required this.isLight,
    required this.showOutline,
  });

  final Color accentColor;
  final bool isLight;
  final bool showOutline;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    if (showOutline) {
      final outer = RRect.fromRectAndRadius(
        Rect.fromLTWH(12, 12, w - 24, h - 24),
        const Radius.circular(16),
      );
      final inner = RRect.fromRectAndRadius(
        Rect.fromLTWH(17, 17, w - 34, h - 34),
        const Radius.circular(12),
      );
      canvas.drawRRect(
        outer,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = accentColor.withValues(alpha: isLight ? 0.42 : 0.46),
      );
      canvas.drawRRect(
        inner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.55
          ..color = accentColor.withValues(alpha: 0.24),
      );
    }
    // خطان أفقيان فاخران أعلى وأسفل البطاقة
    final rule = Paint()
      ..color = accentColor.withValues(alpha: 0.48)
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(cx - 32, 34), Offset(cx + 32, 34), rule);
    canvas.drawLine(Offset(cx - 32, h - 34), Offset(cx + 32, h - 34), rule);
    final d = Path()
      ..moveTo(cx, 30.5)
      ..lineTo(cx + 3.5, 34)
      ..lineTo(cx, 37.5)
      ..lineTo(cx - 3.5, 34)
      ..close();
    canvas.drawPath(d, Paint()..color = accentColor.withValues(alpha: 0.8));
  }

  @override
  bool shouldRepaint(covariant _EditorialFramePainter oldDelegate) =>
      oldDelegate.accentColor != accentColor ||
      oldDelegate.isLight != isLight ||
      oldDelegate.showOutline != showOutline;
}

class _RosetteMedallionPainter extends CustomPainter {
  const _RosetteMedallionPainter({
    required this.accentColor,
    required this.isLight,
    required this.showOutline,
  });

  final Color accentColor;
  final bool isLight;
  final bool showOutline;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.34;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = accentColor.withValues(alpha: isLight ? 0.16 : 0.18);
    // شمسة ثمانية أندلسية خلف النص
    for (var k = 0; k < 2; k++) {
      final path = Path();
      final offset = k * (math.pi / 4);
      for (var i = 0; i < 4; i++) {
        final a = offset + i * (math.pi / 2);
        final pt = Offset(
          center.dx + math.cos(a) * radius,
          center.dy + math.sin(a) * radius,
        );
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, stroke);
    }
    canvas.drawCircle(center, radius * 0.62, stroke);
    if (showOutline) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(10, 10, size.width - 20, size.height - 20),
          const Radius.circular(18),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = accentColor.withValues(alpha: 0.28),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RosetteMedallionPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor ||
      oldDelegate.isLight != isLight ||
      oldDelegate.showOutline != showOutline;
}

class _MinimalAccentPainter extends CustomPainter {
  const _MinimalAccentPainter({
    required this.accentColor,
    required this.showOutline,
  });

  final Color accentColor;
  final bool showOutline;

  @override
  void paint(Canvas canvas, Size size) {
    // شريط عمودي رفيع على الجانب الأيمن فقط مع مساحة فارغة واسعة
    canvas.drawRect(
      Rect.fromLTWH(size.width - 18, size.height * 0.16, 2.2, size.height * 0.68),
      Paint()..color = accentColor.withValues(alpha: 0.55),
    );
    if (showOutline) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(8, 8, size.width - 16, size.height - 16),
          const Radius.circular(18),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = accentColor.withValues(alpha: 0.18),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MinimalAccentPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor ||
      oldDelegate.showOutline != showOutline;
}

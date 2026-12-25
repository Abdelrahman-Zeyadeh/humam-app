import 'dart:async';
import 'dart:math' as math;

import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'manual_city_picker.dart';
import 'prayer_location_controller.dart';

/// شاشة القبلة الشريفة — الطراز الأندلسي المذهب (Variant A: 3D Astrolabe Compass)
class QiblaScreen extends ConsumerWidget {
  const QiblaScreen({super.key});

  // إحداثيات الكعبة المشرفة في مكة المكرمة
  static const double _makkahLat = 21.422487;
  static const double _makkahLon = 39.826206;

  /// حساب المسافة الكروية بالكيلومتر عبر صيغة Haversine
  static double _distanceToMakkah(double lat, double lon) {
    const double earthRadiusKm = 6371.0;
    final dLat = (lat - _makkahLat) * math.pi / 180.0;
    final dLon = (lon - _makkahLon) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_makkahLat * math.pi / 180.0) *
            math.cos(lat * math.pi / 180.0) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(locationPrefsProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!prefs.hasLocation) {
      final locationState = ref.watch(locationControllerProvider);
      return Scaffold(
        appBar: const GradientAppBar(
          title: 'اتجاه القبلة الشريفة',
          colors: [Color(0xFF0F3B32), Color(0xFF0A221C)],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4AF37).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.explore_rounded,
                    size: 44,
                    color: Color(0xFFD4AF37),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'حدّد موقعك لتوجيه بوصلة القبلة',
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'تحتاج البوصلة لمعرفة مدينتك لحساب زاوية الكعبة المشرفة والمسافة بدقة فلكية.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: onSurface.withValues(alpha: 0.7),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 24),
                AppPrimaryButton(
                  icon: Icons.my_location,
                  label: 'استخدام موقعي الحالي (GPS)',
                  onPressed: locationState.isLoading
                      ? null
                      : () => ref.read(locationControllerProvider.notifier).useGps(),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.location_city_rounded),
                  label: const Text('اختيار مدينتي يدوياً'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => showManualCityPicker(context, ref),
                ),
                if (locationState.isLoading) ...[
                  const SizedBox(height: 16),
                  const CircularProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final lat = prefs.lat!;
    final lon = prefs.lon!;
    final qiblaBearing = Qibla.qibla(Coordinates(lat, lon));
    final distanceKm = _distanceToMakkah(lat, lon);

    return Scaffold(
      backgroundColor: isDark ? AppColors.bgDark : AppColors.paper,
      appBar: const GradientAppBar(
        title: 'القبلة الشريفة',
        centerTitle: true,
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          children: [
            // بطاقة المعلومات الفلكية العلوية المذهبة
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: isDark
                      ? [
                          AppColors.surfaceDark,
                          AppColors.bgDark,
                        ]
                      : [
                          Colors.white,
                          const Color(0xFFFDFBF7),
                        ],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: const Color(0xFFD4AF37).withValues(alpha: isDark ? 0.35 : 0.25),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFD4AF37).withValues(alpha: isDark ? 0.12 : 0.06),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _AstrolabeInfoItem(
                      icon: Icons.explore_rounded,
                      title: 'زاوية الانحراف',
                      value: '${qiblaBearing.toStringAsFixed(1)}°',
                      color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                    ),
                  ),
                  Container(
                    height: 36,
                    width: 1,
                    color: const Color(0xFFD4AF37).withValues(alpha: 0.25),
                  ),
                  Expanded(
                    child: _AstrolabeInfoItem(
                      icon: Icons.mosque_rounded,
                      title: 'المسافة إلى مكة',
                      value: '${distanceKm.round()} كم',
                      color: isDark ? AppColors.greenOnDark : AppColors.green,
                    ),
                  ),
                  Container(
                    height: 36,
                    width: 1,
                    color: const Color(0xFFD4AF37).withValues(alpha: 0.25),
                  ),
                  Expanded(
                    child: _AstrolabeInfoItem(
                      icon: Icons.gps_fixed_rounded,
                      title: 'دقة الاتجاه',
                      value: 'فلكية',
                      color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // قرص الأسطرلاب الأندلسي المذهب
            _EnhancedCompassDial(qiblaBearing: qiblaBearing),
          ],
        ),
      ),
      ),
    );
  }
}

class _AstrolabeInfoItem extends StatelessWidget {
  const _AstrolabeInfoItem({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
  });
  final IconData icon;
  final String title;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: onSurface.withValues(alpha: 0.6)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: onSurface,
          ),
        ),
      ],
    );
  }
}

class _EnhancedCompassDial extends StatefulWidget {
  const _EnhancedCompassDial({required this.qiblaBearing});
  final double qiblaBearing;

  @override
  State<_EnhancedCompassDial> createState() => _EnhancedCompassDialState();
}

const double _kQiblaAlignmentThresholdDeg = 3.0;

class _EnhancedCompassDialState extends State<_EnhancedCompassDial> {
  StreamSubscription<CompassEvent>? _sub;
  double? _heading;
  bool _compassUnavailable = false;
  Timer? _hapticTimer;
  Timer? _initTimeoutTimer;

  @override
  void initState() {
    super.initState();
    try {
      final events = FlutterCompass.events;
      if (events == null) {
        _compassUnavailable = true;
        return;
      }
      _initTimeoutTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && _heading == null) {
          setState(() => _compassUnavailable = true);
        }
      });
      _sub = events.listen(
        (event) {
          if (!mounted) return;
          final h = event.heading;
          if (h != null) {
            setState(() {
              _heading = h;
              _compassUnavailable = false;
            });
            _checkAlignment(h);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _compassUnavailable = true);
        },
      );
    } catch (_) {
      _compassUnavailable = true;
    }
  }

  bool _wasAligned = false;

  void _checkAlignment(double heading) {
    double diff = (heading - widget.qiblaBearing).abs();
    if (diff > 180) diff = 360 - diff;

    final isAligned = diff <= _kQiblaAlignmentThresholdDeg;
    if (isAligned && !_wasAligned) {
      HapticFeedback.mediumImpact();
    }
    _wasAligned = isAligned;
    _hapticTimer?.cancel();
    _hapticTimer = null;
  }

  @override
  void dispose() {
    _initTimeoutTimer?.cancel();
    _hapticTimer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final heading = _heading ?? 0.0;
    final compassRotation = -heading * (math.pi / 180.0);
    final qiblaAngle = (widget.qiblaBearing - heading) * (math.pi / 180.0);

    double diff = (_heading != null ? (_heading! - widget.qiblaBearing).abs() : 100);
    if (diff > 180) diff = 360 - diff;
    final isAligned = _heading != null && diff <= _kQiblaAlignmentThresholdDeg;

    return Column(
      children: [
        if (_compassUnavailable)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: isDark ? 0.15 : 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.amber.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Colors.amber, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'حساس البوصلة غير مدعوم على هذا الجهاز — استخدم الزاوية الرقمية للاستدلال (${widget.qiblaBearing.toStringAsFixed(1)}° بالنسبة للشمال).',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // شارة التطابق النورانية
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          decoration: BoxDecoration(
            gradient: isAligned
                ? const LinearGradient(
                    colors: [Color(0xFF10B981), Color(0xFF059669)],
                  )
                : null,
            color: isAligned ? null : (isDark ? const Color(0xFF141923) : const Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isAligned ? const Color(0xFF34D399) : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: isAligned
                ? [
                    BoxShadow(
                      color: const Color(0xFF10B981).withValues(alpha: 0.45),
                      blurRadius: 18,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isAligned
                    ? Icons.check_circle_rounded
                    : (_compassUnavailable
                        ? Icons.explore_off_rounded
                        : Icons.navigation_rounded),
                size: 18,
                color: isAligned ? Colors.white : onSurface.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  isAligned
                      ? 'أنت باتجاه القبلة المشرفة تماماً'
                      : (_compassUnavailable
                          ? 'الزاوية الرقمية: ${widget.qiblaBearing.toStringAsFixed(1)}°'
                          : 'وجّه إبرة الكعبة الذهبية للأعلى'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: isAligned ? Colors.white : onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // قرص الأسطرلاب الأندلسي المذهب
        SizedBox(
          width: 290,
          height: 290,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // قرص الدرجات والجهات الأندلسي الدوار
              Transform.rotate(
                angle: compassRotation,
                child: CustomPaint(
                  size: const Size(290, 290),
                  painter: _AstrolabeDialPainter(
                    isDark: isDark,
                    onSurface: onSurface,
                    qiblaBearing: widget.qiblaBearing,
                  ),
                ),
              ),

              // شعاع القبلة الكوني المنبثق نحو الكعبة
              Transform.rotate(
                angle: qiblaAngle,
                child: Container(
                  width: 6,
                  height: 120,
                  margin: const EdgeInsets.only(bottom: 120),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.transparent,
                        const Color(0xFF10B981).withValues(alpha: 0.4),
                        const Color(0xFF10B981),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withValues(alpha: 0.6),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                ),
              ),

              // مؤشر الكعبة الشريفة المذهب الفاخر
              Transform.rotate(
                angle: qiblaAngle,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF10B981), Color(0xFF064E3B)],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF34D399), width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF10B981).withValues(alpha: 0.6),
                            blurRadius: 14,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.mosque_rounded, size: 17, color: AppColors.goldSoft),
                    ),
                  ),
                ),
              ),

              // جوهرة المركز النحاسية الفخمة
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [const Color(0xFF12251F), const Color(0xFF0F141C)]
                        : [Colors.white, const Color(0xFFF6F0E4)],
                  ),
                  border: Border.all(
                    color: isAligned ? const Color(0xFF10B981) : const Color(0xFFD4AF37),
                    width: 2.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isAligned ? const Color(0xFF10B981) : const Color(0xFFD4AF37))
                          .withValues(alpha: 0.4),
                      blurRadius: 16,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${heading.round()}°',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: isAligned ? const Color(0xFF10B981) : onSurface,
                        ),
                      ),
                      Text(
                        _headingName(heading),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (_compassUnavailable)
                Positioned(
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'حساس البوصلة غير متوفر — الاتجاه ثابت',
                      style: TextStyle(fontSize: 10.5, color: Colors.white70),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
            ),
          ),
          child: Row(
            children: [
              Icon(
                _compassUnavailable
                    ? Icons.explore_off_rounded
                    : Icons.screen_rotation_rounded,
                size: 20,
                color: onSurface.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _compassUnavailable
                      ? 'في حال عدم توفر البوصلة الرقمية، يمكنك توجيه أعلى الهاتف نحو الشمال الجغرافي بالاستعانة بموقع الشمس نهاراً، ثم الاعتماد على الزاوية الرقمية (${widget.qiblaBearing.toStringAsFixed(1)}°).'
                      : 'ضع الهاتف بشكل أفقي مستوٍ وقم بتحريكه برسم رقم 8 لمعايرة الحساس المغناطيسي للحصول على أعلى دقة.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: onSurface.withValues(alpha: 0.7),
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _headingName(double deg) {
    if (deg >= 337.5 || deg < 22.5) return 'شمال';
    if (deg >= 22.5 && deg < 67.5) return 'شمال شرق';
    if (deg >= 67.5 && deg < 112.5) return 'شرق';
    if (deg >= 112.5 && deg < 157.5) return 'جنوب شرق';
    if (deg >= 157.5 && deg < 202.5) return 'جنوب';
    if (deg >= 202.5 && deg < 247.5) return 'جنوب غرب';
    if (deg >= 247.5 && deg < 292.5) return 'غرب';
    return 'شمال غرب';
  }
}

/// رسم قرص الأسطرلاب الأندلسي المذهب
class _AstrolabeDialPainter extends CustomPainter {
  _AstrolabeDialPainter({
    required this.isDark,
    required this.onSurface,
    required this.qiblaBearing,
  });

  final bool isDark;
  final Color onSurface;
  final double qiblaBearing;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // خلفية القرص الملكية الداكنة
    final bgPaint = Paint()
      ..color = isDark ? const Color(0xFF0F141B) : const Color(0xFFF9F6EE)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    // إطار الأسطرلاب النحاسي المذهب الخارجي
    final brassRing = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFD4AF37), Color(0xFF8C6D1F), Color(0xFFF5D78E)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    canvas.drawCircle(center, radius - 2, brassRing);

    // حلقة وسيطة فلكية منقوطة
    final dashedRing = Paint()
      ..color = const Color(0xFFD4AF37).withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius - 14, dashedRing);

    // حلقة داخلية
    final innerRing = Paint()
      ..color = const Color(0xFFD4AF37).withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radius - 36, innerRing);

    // علامات الدرجات والجهات
    final tickPaint = Paint()..strokeCap = StrokeCap.round;
    final textPainter = TextPainter(textDirection: TextDirection.rtl);

    for (int i = 0; i < 360; i += 5) {
      final angle = (i - 90) * math.pi / 180;
      final isMajor = i % 30 == 0;
      final isCardinal = i % 90 == 0;

      final tickLength = isCardinal ? 16.0 : (isMajor ? 10.0 : 6.0);
      tickPaint.strokeWidth = isCardinal ? 2.5 : (isMajor ? 1.8 : 1.0);
      tickPaint.color = isCardinal
          ? (i == 0 ? const Color(0xFFEF4444) : const Color(0xFFD4AF37))
          : const Color(0xFFD4AF37).withValues(alpha: isMajor ? 0.6 : 0.25);

      final p1 = Offset(
        center.dx + (radius - 5) * math.cos(angle),
        center.dy + (radius - 5) * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + (radius - 5 - tickLength) * math.cos(angle),
        center.dy + (radius - 5 - tickLength) * math.sin(angle),
      );
      canvas.drawLine(p1, p2, tickPaint);

      // رسم الحروف الكاردينالية العربية الأصيلة (شمال، شرق، جنوب، غرب)
      if (isCardinal) {
        String label = switch (i) {
          0 => 'ش',
          90 => 'ق',
          180 => 'ج',
          270 => 'غ',
          _ => '',
        };
        textPainter.text = TextSpan(
          text: label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: i == 0 ? const Color(0xFFEF4444) : const Color(0xFFD4AF37),
          ),
        );
        textPainter.layout();
        final textOffset = Offset(
          center.dx + (radius - 26) * math.cos(angle) - (textPainter.width / 2),
          center.dy + (radius - 26) * math.sin(angle) - (textPainter.height / 2),
        );
        textPainter.paint(canvas, textOffset);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AstrolabeDialPainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.qiblaBearing != qiblaBearing;
}

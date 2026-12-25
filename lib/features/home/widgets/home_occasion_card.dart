import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/hijri/hijri_occasions.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../fasting/ui/fasting_assistant_screen.dart';
import '../../mushaf/mushaf_screen.dart';
import '../../prayer/prayer_times_service.dart';
import '../../prayer/widgets/prayer_display_helpers.dart' show formatPrayerTime12h;

/// نوع نافذة «أيام البركة الذكي» التلقائية.
enum BlessedWindowType { fridayNightAndDay, monThuFasting }

/// بيانات النافذة الزمنية النشطة حالياً في بطاقة «أيام البركة الذكي».
class BlessedDayWindow {
  const BlessedDayWindow({
    required this.type,
    required this.cycleKey,
    required this.title,
    required this.subtitle,
    this.isInLastHourBeforeMaghrib = false,
    this.fastingDayLabel,
    this.fajrTime,
  });

  final BlessedWindowType type;
  final String cycleKey;
  final String title;
  final String subtitle;
  final bool isInLastHourBeforeMaghrib;
  final String? fastingDayLabel;
  final DateTime? fajrTime;
}

/// يكشف تلقائياً إن كان الوقت الحالي يقع ضمن نافذة «ليلة ويوم الجمعة»
/// (مغرب الخميس حتى مغرب الجمعة) أو «صيام الإثنين والخميس» (عصر الأحد حتى
/// فجر الإثنين، أو عصر الأربعاء حتى فجر الخميس). يرجع `null` خارج هذه الأوقات.
BlessedDayWindow? detectSmartBlessedDayWindow({
  required DateTime now,
  List<PrayerMomentTime>? dayTimes,
  bool excusedModeEnabled = false,
}) {
  DateTime timeFor(PrayerMoment moment, int defaultHour, int defaultMin) {
    final match = dayTimes?.where((t) => t.moment == moment).firstOrNull;
    if (match != null) return match.time;
    return DateTime(now.year, now.month, now.day, defaultHour, defaultMin);
  }

  final fajr = timeFor(PrayerMoment.fajr, 5, 0);
  final asr = timeFor(PrayerMoment.asr, 15, 30);
  final maghrib = timeFor(PrayerMoment.maghrib, 18, 0);

  // ١. نافذة ليلة ويوم الجمعة: من مغرب الخميس حتى مغرب الجمعة
  final isThursdayEve =
      now.weekday == DateTime.thursday && !now.isBefore(maghrib);
  final isFridayDay =
      now.weekday == DateTime.friday && now.isBefore(maghrib);

  if (isThursdayEve || isFridayDay) {
    final fridayDate = isThursdayEve
        ? DateTime(now.year, now.month, now.day + 1)
        : DateTime(now.year, now.month, now.day);
    final cycleKey =
        'fri_${fridayDate.year}_${fridayDate.month}_${fridayDate.day}';
    final lastHour = isFridayDay && !now.isBefore(asr);
    return BlessedDayWindow(
      type: BlessedWindowType.fridayNightAndDay,
      cycleKey: cycleKey,
      title: isThursdayEve ? 'ليلة الجمعة المباركة' : 'يوم الجمعة المبارك',
      subtitle: lastHour
          ? 'تذكير بساعة الإجابة الآن: تحرَّ الدعاء قبل غروب الشمس'
          : 'اغتنم قراءة سورة الكهف والإكثار من الصلاة على النبي ﷺ وساعة الإجابة',
      isInLastHourBeforeMaghrib: lastHour,
    );
  }

  // ٢. نافذة صيام الإثنين والخميس (تُوقَف تلقائياً أثناء العذر الشرعي)
  if (excusedModeEnabled) return null;

  final isSundayEve = now.weekday == DateTime.sunday && !now.isBefore(asr);
  final isMondayPreFajr =
      now.weekday == DateTime.monday && now.isBefore(fajr);
  final isWednesdayEve =
      now.weekday == DateTime.wednesday && !now.isBefore(asr);
  final isThursdayPreFajr =
      now.weekday == DateTime.thursday && now.isBefore(fajr);

  if (isSundayEve || isMondayPreFajr) {
    final fastingDay = isSundayEve
        ? DateTime(now.year, now.month, now.day + 1)
        : DateTime(now.year, now.month, now.day);
    final targetFajr = isSundayEve
        ? DateTime(
            fastingDay.year,
            fastingDay.month,
            fastingDay.day,
            fajr.hour,
            fajr.minute,
          )
        : fajr;
    return BlessedDayWindow(
      type: BlessedWindowType.monThuFasting,
      cycleKey: 'fast_${fastingDay.year}_${fastingDay.month}_${fastingDay.day}',
      title: 'تذكير صيام يوم الإثنين',
      subtitle: isSundayEve
          ? 'استحضر نية الصيام الليلة ورتّب للسحور قبل أذان الفجر (${formatPrayerTime12h(targetFajr)})'
          : 'وقت السحور والنية — يُمسَك عن المفطرات عند أذان الفجر (${formatPrayerTime12h(targetFajr)})',
      fastingDayLabel: 'الإثنين',
      fajrTime: targetFajr,
    );
  }

  if (isWednesdayEve || isThursdayPreFajr) {
    final fastingDay = isWednesdayEve
        ? DateTime(now.year, now.month, now.day + 1)
        : DateTime(now.year, now.month, now.day);
    final targetFajr = isWednesdayEve
        ? DateTime(
            fastingDay.year,
            fastingDay.month,
            fastingDay.day,
            fajr.hour,
            fajr.minute,
          )
        : fajr;
    return BlessedDayWindow(
      type: BlessedWindowType.monThuFasting,
      cycleKey: 'fast_${fastingDay.year}_${fastingDay.month}_${fastingDay.day}',
      title: 'تذكير صيام يوم الخميس',
      subtitle: isWednesdayEve
          ? 'استحضر نية الصيام الليلة ورتّب للسحور قبل أذان الفجر (${formatPrayerTime12h(targetFajr)})'
          : 'وقت السحور والنية — يُمسَك عن المفطرات عند أذان الفجر (${formatPrayerTime12h(targetFajr)})',
      fastingDayLabel: 'الخميس',
      fajrTime: targetFajr,
    );
  }

  return null;
}

/// بطاقة «أيام البركة الذكي» بالرئيسية — تظهر تلقائياً فقط في نافذتَي
/// (ليلة ويوم الجمعة) و(صيام الإثنين والخميس)، وتختفي تلقائياً خارج أوقاتها.
class SmartBlessedDaysCard extends ConsumerStatefulWidget {
  const SmartBlessedDaysCard({
    super.key,
    required this.window,
  });

  final BlessedDayWindow window;

  @override
  ConsumerState<SmartBlessedDaysCard> createState() =>
      _SmartBlessedDaysCardState();
}

class _SmartBlessedDaysCardState extends ConsumerState<SmartBlessedDaysCard> {
  String get _salawatPrefKey =>
      'smart_blessed_salawat_${widget.window.cycleKey}';

  void _incrementSalawat() {
    HapticFeedback.selectionClick();
    final sp = ref.read(sharedPreferencesProvider);
    final next = (sp.getInt(_salawatPrefKey) ?? 0) + 1;
    sp.setInt(_salawatPrefKey, next);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final w = widget.window;

    if (w.type == BlessedWindowType.fridayNightAndDay) {
      final sp = ref.watch(sharedPreferencesProvider);
      final salawatCount = sp.getInt(_salawatPrefKey) ?? 0;

      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: isDark
                ? const [Color(0xFF153B32), Color(0xFF0E2620)]
                : const [Color(0xFFF3FAF6), Color(0xFFE7F4ED)],
          ),
          border: Border.all(
            color: isDark
                ? AppColors.goldOnDark.withValues(alpha: 0.35)
                : AppColors.green.withValues(alpha: 0.28),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: (isDark ? AppColors.goldOnDark : AppColors.green)
                        .withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.brightness_high_rounded,
                    size: 18,
                    color: isDark ? AppColors.goldOnDark : AppColors.green,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        w.title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: onSurface,
                        ),
                      ),
                      Text(
                        w.subtitle,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.35,
                          fontWeight: w.isInLastHourBeforeMaghrib
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: w.isInLastHourBeforeMaghrib
                              ? (isDark
                                    ? AppColors.goldOnDark
                                    : AppColors.goldDeep)
                              : onSurface.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor:
                          isDark ? AppColors.greenOnDark : AppColors.green,
                      side: BorderSide(
                        color: (isDark ? AppColors.greenOnDark : AppColors.green)
                            .withValues(alpha: 0.4),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.menu_book_rounded, size: 16),
                    label: const Text(
                      'سورة الكهف',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const MushafScreen(initialPage: 293),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isDark ? AppColors.greenOnDark : AppColors.green,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.touch_app_rounded, size: 16),
                    label: Text(
                      salawatCount > 0
                          ? 'صلِّ على النبي ﷺ (${toArabicDigits(salawatCount)})'
                          : 'صلِّ على النبي ﷺ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: _incrementSalawat,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // صيام الإثنين والخميس
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: gold.withValues(alpha: 0.42),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: gold.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(Icons.nights_stay_outlined, size: 20, color: gold),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  w.title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  w.subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: gold,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const FastingAssistantScreen(),
              ),
            ),
            child: const Text(
              'الصيام',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة مناسبة هجرية (زي "ترقّب ليلة القدر") — بمعالجة ذهبية مميّزة
/// (تدرّج + نقشة نجوم صغيرة) بدل بطاقة بيضاء إضافية، مطابقة لأسلوب لوحة
/// التصميم المعتمدة (راجع الكانفاس، بطاقة "Occasion banner"). استُخرجت
/// من `home_screen.dart` أثناء تفكيك الملف بلا أي تغيير سلوكي.
class HomeOccasionCard extends StatelessWidget {
  const HomeOccasionCard({super.key, required this.occasion});
  final HijriOccasion occasion;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.gold, AppColors.goldSoft],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.gold.withValues(alpha: 0.35),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _OccasionPatternPainter()),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.auto_awesome,
                    size: 18,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        occasion.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        occasion.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// نقشة نجوم صغيرة على بطاقة المناسبة الذهبية — راجع [HomeOccasionCard].
class _OccasionPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    const spacing = 30.0;
    const angle = 20 * math.pi / 180;
    for (double y = -spacing; y < size.height + spacing; y += spacing) {
      for (double x = -spacing; x < size.width + spacing; x += spacing) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.drawPath(_smallStar(9), paint);
        canvas.restore();
      }
    }
  }

  Path _smallStar(double outerR) {
    final innerR = outerR * 0.42;
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = (math.pi / 4) * i;
      final r = i.isEven ? outerR : innerR;
      final point = Offset(r * math.cos(a), r * math.sin(a));
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _OccasionPatternPainter oldDelegate) => false;
}

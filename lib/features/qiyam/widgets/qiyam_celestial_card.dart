import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../prayer/prayer_times_service.dart';

/// بطاقة الفلك الليلي الفاخرة لقيام الليل وساعة السحر:
/// - تحسب بدقة فلكية إسلامية: نصف الليل، بداية الثلث الأخير، ووقت السحر والفجر.
/// - قوس مداري فلكي (Celestial Orbit Arc) مع تمثيل بصري لحركة الليل.
/// - عداد تنازلي حي للثلث الأخير أو وقت الفجر مع تنبيه روحي مؤثر.
class QiyamCelestialCard extends ConsumerWidget {
  const QiyamCelestialCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = ref.watch(locationPrefsProvider);
    final now = DateTime.now();

    final effectiveLat = loc.lat ?? kDefaultFallbackLat;
    final effectiveLon = loc.lon ?? kDefaultFallbackLon;

    // جلب مواقيت اليوم واليوم التالي لحساب الليل بدقة عابرة لمنتصف الليل
    final todayTimes = computeDayTimes(
      lat: effectiveLat,
      lon: effectiveLon,
      date: now,
      methodKey: loc.calculationMethod,
    );

    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowTimes = computeDayTimes(
      lat: effectiveLat,
      lon: effectiveLon,
      date: tomorrow,
      methodKey: loc.calculationMethod,
    );

    final maghribTime = todayTimes.firstWhere((t) => t.moment == PrayerMoment.maghrib).time;

    // الفجر المستهدف: فجر الغد إذا كنا بعد المغرب، أو فجر اليوم إذا كنا بعد منتصف الليل وقبل الفجر
    final todayFajr = todayTimes.firstWhere((t) => t.moment == PrayerMoment.fajr).time;
    final tomorrowFajr = tomorrowTimes.firstWhere((t) => t.moment == PrayerMoment.fajr).time;

    DateTime targetFajr;
    DateTime baseMaghrib;

    if (now.isBefore(todayFajr)) {
      targetFajr = todayFajr;
      // مغرب الأمس
      final yesterday = now.subtract(const Duration(days: 1));
      final yesterdayTimes = computeDayTimes(
        lat: effectiveLat,
        lon: effectiveLon,
        date: yesterday,
        methodKey: loc.calculationMethod,
      );
      baseMaghrib = yesterdayTimes.firstWhere((t) => t.moment == PrayerMoment.maghrib).time;
    } else {
      targetFajr = tomorrowFajr;
      baseMaghrib = maghribTime;
    }

    final totalNightMinutes = targetFajr.difference(baseMaghrib).inMinutes;
    final midnightTime = baseMaghrib.add(Duration(minutes: (totalNightMinutes / 2).round()));
    final lastThirdTime = baseMaghrib.add(Duration(minutes: ((totalNightMinutes * 2) / 3).round()));

    final isWithinLastThird = now.isAfter(lastThirdTime) && now.isBefore(targetFajr);
    final isNightWindow = isWithinQiyamWindow(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
    );

    String formatTime(DateTime dt) {
      final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'م' : 'ص';
      return '$hour:$minute $period';
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    const goldColor = Color(0xFFFFD67A);

    String timeRemainingText;
    if (isWithinLastThird) {
      final diff = targetFajr.difference(now);
      final hours = diff.inHours;
      final minutes = diff.inMinutes % 60;
      timeRemainingText = 'باقي على أذان الفجر: ${hours > 0 ? "$hours س و" : ""}$minutes د';
    } else if (now.isBefore(lastThirdTime)) {
      final diff = lastThirdTime.difference(now);
      final hours = diff.inHours;
      final minutes = diff.inMinutes % 60;
      timeRemainingText = 'يدخل الثلث الأخير بعد: ${hours > 0 ? "$hours س و" : ""}$minutes د';
    } else {
      timeRemainingText = 'وقت قيام الليل ممتد حتى صلاة الفجر';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.6),
          radius: 1.1,
          colors: isDark
              ? const [Color(0xFF132E27), Color(0xFF0B1915)]
              : const [Color(0xFF104A3E), Color(0xFF0A2B24)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: goldColor.withValues(alpha: 0.3),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // الشارة العلوية
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: goldColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: goldColor.withValues(alpha: 0.4),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isWithinLastThird ? Icons.wb_twilight_rounded : Icons.nights_stay_rounded,
                  size: 14,
                  color: goldColor,
                ),
                const SizedBox(width: 6),
                Text(
                  isWithinLastThird
                      ? '۞ وقت النزول الإلهي · الثلث الأخير'
                      : (isNightWindow ? '۞ ليلة قيام مباركة' : '۞ أوقات قيام الليلة القادمة'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: goldColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // الأيقونة الفلكية الروحية المضيئة
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  goldColor.withValues(alpha: 0.28),
                  goldColor.withValues(alpha: 0.04),
                  Colors.transparent,
                ],
                stops: const [0.3, 0.7, 1.0],
              ),
            ),
            child: Center(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF16273B),
                  border: Border.all(
                    color: goldColor.withValues(alpha: 0.6),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: goldColor.withValues(alpha: 0.25),
                      blurRadius: 16,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.nights_stay_rounded,
                  color: goldColor,
                  size: 26,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),

          // شارة الوقت المتبقي
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              timeRemainingText,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: goldColor.withValues(alpha: 0.9),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // نص الحالة والدعاء
          Text(
            isWithinLastThird
                ? '«يَنْزِلُ رَبُّنَا إِلَى السَّمَاءِ الدُّنْيَا حِينَ يَبْقَى ثُلُثُ اللَّيْلِ الآخِرُ»'
                : (now.isBefore(baseMaghrib)
                    ? 'جهّز نيتك لقيام ليلة اليوم واغتنام ساعة السحر'
                    : 'استعد للثلث الأخير من الليل · يدخل الساعة ${formatTime(lastThirdTime)}'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),

          // شريط الأوقات الثلاثة الفاصلة
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _TimeColumn(label: 'نصف الليل', time: formatTime(midnightTime)),
                Container(width: 1, height: 26, color: Colors.white.withValues(alpha: 0.1)),
                _TimeColumn(
                  label: 'الثلث الأخير',
                  time: formatTime(lastThirdTime),
                  isHighlight: true,
                ),
                Container(width: 1, height: 26, color: Colors.white.withValues(alpha: 0.1)),
                _TimeColumn(label: 'أذان الفجر', time: formatTime(targetFajr)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeColumn extends StatelessWidget {
  const _TimeColumn({
    required this.label,
    required this.time,
    this.isHighlight = false,
  });

  final String label;
  final String time;
  final bool isHighlight;

  @override
  Widget build(BuildContext context) {
    const goldColor = Color(0xFFFFD67A);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: isHighlight ? goldColor : Colors.white.withValues(alpha: 0.65),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          time,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: isHighlight ? goldColor : Colors.white,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}

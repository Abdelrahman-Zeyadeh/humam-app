import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../prayer/prayer_times_service.dart';

/// بطاقة مواقيت الليل والثلث الأخير لقيام الليل بتصميم أندلسي هادئ وبأرقام عربية.
class QiyamCelestialCard extends ConsumerWidget {
  const QiyamCelestialCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = ref.watch(locationPrefsProvider);
    final now = DateTime.now();

    final effectiveLat = loc.lat ?? kDefaultFallbackLat;
    final effectiveLon = loc.lon ?? kDefaultFallbackLon;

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

    final maghribTime = todayTimes
        .firstWhere((t) => t.moment == PrayerMoment.maghrib)
        .time;
    final todayFajr = todayTimes
        .firstWhere((t) => t.moment == PrayerMoment.fajr)
        .time;
    final tomorrowFajr = tomorrowTimes
        .firstWhere((t) => t.moment == PrayerMoment.fajr)
        .time;

    final DateTime targetFajr;
    final DateTime baseMaghrib;
    if (now.isBefore(todayFajr)) {
      targetFajr = todayFajr;
      final yesterdayTimes = computeDayTimes(
        lat: effectiveLat,
        lon: effectiveLon,
        date: now.subtract(const Duration(days: 1)),
        methodKey: loc.calculationMethod,
      );
      baseMaghrib = yesterdayTimes
          .firstWhere((t) => t.moment == PrayerMoment.maghrib)
          .time;
    } else {
      targetFajr = tomorrowFajr;
      baseMaghrib = maghribTime;
    }

    final totalNightMinutes = targetFajr.difference(baseMaghrib).inMinutes;
    final midnightTime = baseMaghrib.add(
      Duration(minutes: (totalNightMinutes / 2).round()),
    );
    final lastThirdTime = baseMaghrib.add(
      Duration(minutes: ((totalNightMinutes * 2) / 3).round()),
    );

    final isWithinLastThird =
        now.isAfter(lastThirdTime) && now.isBefore(targetFajr);
    final isNightWindow = isWithinQiyamWindow(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
    );

    String formatTime(DateTime dt) =>
        formatTimeOfDayArabic(dt.hour, dt.minute);

    String remainingLabel() {
      if (isWithinLastThird) {
        final diff = targetFajr.difference(now);
        final h = diff.inHours;
        final m = diff.inMinutes % 60;
        return 'متبقٍ على أذان الفجر: ${h > 0 ? "${toArabicDigits(h)} س و" : ""}${toArabicDigits(m)} د';
      }
      if (now.isBefore(lastThirdTime)) {
        final diff = lastThirdTime.difference(now);
        final h = diff.inHours;
        final m = diff.inMinutes % 60;
        return 'يدخل الثلث الأخير بعد: ${h > 0 ? "${toArabicDigits(h)} س و" : ""}${toArabicDigits(m)} د';
      }
      return 'وقت قيام الليل ممتد حتى أذان الفجر';
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    const goldColor = AppColors.goldOnDark;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? const [Color(0xFF132E27), AppColors.bgDark]
              : const [AppColors.green, AppColors.greenDeep],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: goldColor.withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: goldColor.withValues(alpha: 0.14),
                  border: Border.all(
                    color: goldColor.withValues(alpha: 0.45),
                  ),
                ),
                child: Icon(
                  isWithinLastThird
                      ? Icons.wb_twilight_rounded
                      : Icons.nights_stay_rounded,
                  color: goldColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isWithinLastThird
                          ? 'الثلث الأخير من الليل الآن'
                          : (isNightWindow
                              ? 'ليلة قيام مباركة'
                              : 'مواقيت قيام الليلة'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      remainingLabel(),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: goldColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _TimeColumn(label: 'نصف الليل', time: formatTime(midnightTime)),
                Container(
                  width: 1,
                  height: 24,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
                _TimeColumn(
                  label: 'الثلث الأخير',
                  time: formatTime(lastThirdTime),
                  isHighlight: true,
                ),
                Container(
                  width: 1,
                  height: 24,
                  color: Colors.white.withValues(alpha: 0.14),
                ),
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
    const goldColor = AppColors.goldOnDark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: isHighlight
                ? goldColor
                : Colors.white.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          time,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: isHighlight ? goldColor : Colors.white,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../prayer/prayer_countdown_card.dart' show prayerTickProvider;
import '../../prayer/prayer_location_controller.dart';
import '../../prayer/prayer_times_service.dart';
import '../../shell/root_shell.dart';
import 'home_prayer_leading_cards.dart';

/// بطاقة «مِحراب اليوم» (Prayer Rail Card) — تصميم v2 المطور
/// مع الشروق وصلاة الضحى والعد التنازلي البارز بدقة
class PrayerRailCard extends ConsumerWidget {
  const PrayerRailCard({super.key});

  String _formatRemaining(Duration diff) {
    if (diff.isNegative) return 'حان وقت الصلاة الآن 🕌';
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    if (hours > 0 && minutes > 0) {
      return 'باقي ${toArabicDigits(hours)} س و ${toArabicDigits(minutes)} د';
    } else if (hours > 0) {
      return 'باقي ${toArabicDigits(hours)} ساعة';
    } else if (minutes > 0) {
      return 'باقي ${toArabicDigits(minutes)} دقيقة';
    } else {
      return 'أقل من دقيقة';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(locationVersionProvider);
    final locationPrefs = ref.watch(locationPrefsProvider);

    if (!locationPrefs.hasLocation) {
      return const NoLocationPrayerCard();
    }

    final tick = ref.watch(prayerTickProvider);
    final now = tick.value ?? DateTime.now();

    final dayTimes = computeDayTimes(
      lat: locationPrefs.lat!,
      lon: locationPrefs.lon!,
      date: now,
      methodKey: locationPrefs.calculationMethod,
    );

    // الصلوات الخمس المفروضة
    const moments = [
      PrayerMoment.fajr,
      PrayerMoment.dhuhr,
      PrayerMoment.asr,
      PrayerMoment.maghrib,
      PrayerMoment.isha,
    ];

    final prayerTimes = moments.map((m) {
      return dayTimes.firstWhere((t) => t.moment == m);
    }).toList();

    // أوقات الشروق والضحى
    final sunriseItem = dayTimes.firstWhere((t) => t.moment == PrayerMoment.sunrise);
    final duhaItem = dayTimes.firstWhere((t) => t.moment == PrayerMoment.duha);

    // البحث عن الصلاة القادمة
    PrayerMomentTime? next = nextPrayer(dayTimes, now);
    // لو كل صلوات اليوم فاتت، الصلاة القادمة فجر الغد
    final bool isTomorrowFajr = next == null;
    final nextMoment = next?.moment ?? PrayerMoment.fajr;
    final nextTime = next?.time ?? prayerTimes.first.time.add(const Duration(days: 1));
    final remainingDiff = nextTime.difference(now);

    final cityName = locationPrefs.cityName ?? 'موقعي الحالي';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFF16614F),
            Color(0xFF0D4A3D),
            Color(0xFF08352C),
          ],
        ),
        border: Border.all(
          color: const Color(0xFFF0D28C).withValues(alpha: 0.32),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF08352C).withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => ref.read(rootTabIndexProvider.notifier).select(2),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ١. الترويسة العلوية للمحراب: الموقع وشارة الصلاة القادمة
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    InkWell(
                      onTap: () => ref.read(locationControllerProvider.notifier).useGps(),
                      borderRadius: BorderRadius.circular(8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            size: 14,
                            color: Color(0xFFE8C77E),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            cityName,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0D28C).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFFF0D28C).withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 12,
                            color: Color(0xFFF0D28C),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isTomorrowFajr ? 'صلاة فجر الغد' : 'الصلاة القادمة',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFF0D28C),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ٢. اسم الصلاة الكبيرة مع وقت الأذان والعد التنازلي المنفصلين
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nextMoment.nameAr,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.volume_up_outlined,
                              size: 13,
                              color: Color(0xFFF0D28C),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'الأذان: ${formatTimeOfDayArabic(nextTime.hour, nextTime.minute)}',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFF0D28C),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    // بطاقة العد التنازلي البارزة والمحكمة
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF06221B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFF0D28C).withValues(alpha: 0.7),
                          width: 1.3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.timer_outlined,
                            size: 15,
                            color: Color(0xFFF0D28C),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            _formatRemaining(remainingDiff),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFF2D4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ٣. شريط أوقات الشروق والضحى
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wb_twilight_rounded,
                            size: 15,
                            color: Color(0xFFF0D28C),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'الشروق: ',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                          Text(
                            formatTimeOfDayArabic(sunriseItem.time.hour, sunriseItem.time.minute),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF0D28C),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        width: 1,
                        height: 14,
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wb_sunny_rounded,
                            size: 15,
                            color: Color(0xFFF0D28C),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'صلاة الضحى: ',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                          Text(
                            formatTimeOfDayArabic(duhaItem.time.hour, duhaItem.time.minute),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF0D28C),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // ٤. خط المحطات الخمس (The 5 Stations Rail)
                _PrayerStationsRail(
                  prayerTimes: prayerTimes,
                  now: now,
                  nextMoment: nextMoment,
                ),
                const SizedBox(height: 10),

                // ٥. ذيل المحراب وزر المواقيت
                Container(
                  padding: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 14,
                            color: Color(0xFFE8C77E),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'المواقيت مضبوطة بدقة الحساب الفلكي',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'مواقيت اليوم',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFFF0D28C).withValues(alpha: 0.9),
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.chevron_left_rounded,
                            size: 15,
                            color: Color(0xFFF0D28C),
                          ),
                        ],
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

/// شريط المحطات الخمس المتصل بخط واحد
class _PrayerStationsRail extends StatelessWidget {
  const _PrayerStationsRail({
    required this.prayerTimes,
    required this.now,
    required this.nextMoment,
  });

  final List<PrayerMomentTime> prayerTimes;
  final DateTime now;
  final PrayerMoment nextMoment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            // الخط الواصل بين المحطات
            Positioned(
              top: 6,
              left: 20,
              right: 20,
              child: Container(
                height: 2,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFFF0D28C).withValues(alpha: 0.7),
                      Colors.white.withValues(alpha: 0.18),
                    ],
                  ),
                ),
              ),
            ),
            // محطات الصلوات الخمس
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: prayerTimes.map((item) {
                final isPast = now.isAfter(item.time);
                final isNext = item.moment == nextMoment;

                return SizedBox(
                  width: 58,
                  child: Column(
                    children: [
                      // النقطة
                      if (isNext)
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFF0D28C),
                              width: 3.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFF0D28C).withValues(alpha: 0.75),
                                blurRadius: 10,
                                spreadRadius: 1.5,
                              ),
                            ],
                          ),
                        )
                      else if (isPast)
                        Container(
                          width: 13,
                          height: 13,
                          decoration: const BoxDecoration(
                            color: Color(0xFFE8C77E),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check,
                            size: 9,
                            color: Color(0xFF08352C),
                          ),
                        )
                      else
                        Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0D4A3D),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFF0D28C).withValues(alpha: 0.55),
                              width: 1.5,
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      // اسم الصلاة
                      Text(
                        item.moment.nameAr,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: isNext ? 12.0 : 11.0,
                          fontWeight: isNext ? FontWeight.w900 : FontWeight.w700,
                          color: isNext
                              ? const Color(0xFFF0D28C)
                              : Colors.white.withValues(alpha: isPast ? 0.75 : 0.9),
                        ),
                      ),
                      const SizedBox(height: 1.5),
                      // وقت الصلاة بالأرقام العربية
                      Text(
                        formatTimeOfDayArabic(item.time.hour, item.time.minute, showPeriod: false),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: isNext ? 11.0 : 10.0,
                          fontWeight: isNext ? FontWeight.w800 : FontWeight.w700,
                          color: isNext
                              ? Colors.white
                              : Colors.white.withValues(alpha: isPast ? 0.6 : 0.8),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        );
      },
    );
  }
}

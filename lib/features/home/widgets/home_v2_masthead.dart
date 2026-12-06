import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hijri/hijri_calendar.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../hijri/hijri_calendar_screen.dart';
import '../../notifications/notification_history_service.dart';
import '../../notifications/notifications_screen.dart';
import '../../prayer/prayer_times_service.dart';
import '../../search/unified_search_screen.dart';
import '../../settings/settings_screen.dart';
import 'home_contextual_dhikr.dart';

/// ترويسة «صحيفة اليوم» — تصميم v2
class HomeV2Masthead extends ConsumerWidget {
  const HomeV2Masthead({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();

    final cal = HijriCalendar.fromDate(now);
    HijriCalendar.language = 'ar';
    const weekdays = [
      'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'
    ];
    final weekdayName = weekdays[now.weekday - 1];
    final hijriStr = '$weekdayName ${toArabicDigits(cal.hDay)} ${cal.getLongMonthName()} ${toArabicDigits(cal.hYear)} هـ';

    final locationPrefs = ref.watch(locationPrefsProvider);
    List<PrayerMomentTime>? dayTimes;
    if (locationPrefs.hasLocation) {
      dayTimes = computeDayTimes(
        lat: locationPrefs.lat!,
        lon: locationPrefs.lon!,
        date: now,
        methodKey: locationPrefs.calculationMethod,
      );
    }

    final slot = slotForDayTimes(dayTimes, now);

    final String atharGreeting;
    switch (slot) {
      case DaySlot.beforeFajr:
        atharGreeting = '«وَبِالْأَسْحَارِ هُمْ يَسْتَغْفِرُونَ»';
        break;
      case DaySlot.morning:
      case DaySlot.duha:
      case DaySlot.midday:
        atharGreeting = '«أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ رَبِّ الْعَالَمِينَ»';
        break;
      case DaySlot.evening:
      case DaySlot.night:
      case DaySlot.unknown:
        atharGreeting = '«أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ رَبِّ الْعَالَمِينَ»';
        break;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 6, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ١. الصف العلوي: كلمة همام وشعار صحيفة اليوم + الأزرار
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.35),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      'assets/icon/icon.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    'همام',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: isDark ? AppColors.greenOnDark : AppColors.green,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF282418)
                          : AppColors.goldPale,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'صحيفة اليوم',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.goldDeep,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // زر البحث
                  _HeaderCircleButton(
                    icon: Icons.search_rounded,
                    tooltip: 'البحث الشامل',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const UnifiedSearchScreen()),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // زر الإشعارات
                  Consumer(
                    builder: (context, ref, _) {
                      final unreadCount = ref.watch(unreadNotificationsCountProvider);
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          _HeaderCircleButton(
                            icon: Icons.notifications_none_rounded,
                            tooltip: 'التنبيهات',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                            ),
                          ),
                          if (unreadCount > 0)
                            Positioned(
                              top: 2,
                              right: 2,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFE55353),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(width: 6),
                  // زر الإعدادات
                  _HeaderCircleButton(
                    icon: Icons.settings_outlined,
                    tooltip: 'الإعدادات',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),

          // ٢. سطر التاريخ الهجري
          InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HijriCalendarScreen()),
            ),
            borderRadius: BorderRadius.circular(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 13,
                  color: AppColors.goldDeep,
                ),
                const SizedBox(width: 6),
                Text(
                  hijriStr,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // ٣. الأثر المأثور بوقت اليوم بهدوء ووقار
          Text(
            atharGreeting,
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: isDark ? AppColors.greenOnDark : AppColors.green,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderCircleButton extends StatelessWidget {
  const _HeaderCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.paper,
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark ? AppColors.lineDark : AppColors.line,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0B2545).withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: 17,
          color: isDark ? AppColors.inkOnDark : AppColors.inkSoft,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/data/user/user_repository.dart' show UserCategories;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../prayer/prayer_times_service.dart';
import 'home_contextual_dhikr.dart';

/// شريط الأذكار السياقي اللحظي — تصميم صحيفة اليوم v2
class HomeAzkarStrip extends ConsumerWidget {
  const HomeAzkarStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final loc = ref.watch(locationPrefsProvider);
    List<PrayerMomentTime>? dayTimes;
    if (loc.hasLocation) {
      dayTimes = computeDayTimes(
        lat: loc.lat!,
        lon: loc.lon!,
        date: now,
        methodKey: loc.calculationMethod,
      );
    }

    // تحديد الفترة الزمنية الحالية بدقة فلكية
    final slot = slotForDayTimes(dayTimes, now);
    ref.watch(categoryStreakVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final isDone = switch (slot) {
      DaySlot.morning =>
        userPrefs.daysSinceLastCompletionFor(UserCategories.morningAzkar) == 0,
      DaySlot.evening =>
        userPrefs.daysSinceLastCompletionFor(UserCategories.eveningAzkar) == 0,
      DaySlot.night || DaySlot.unknown =>
        userPrefs.daysSinceLastCompletionFor(UserCategories.nightAzkar) == 0,
      _ => false,
    };

    final String title;
    final String subtitle;
    final IconData icon;

    switch (slot) {
      case DaySlot.beforeFajr:
        title = 'حان وقت قيام الليل والاستغفار';
        subtitle = 'سحر مبارك · أفضل الصلاة بعد الفريضة صلاة الليل';
        icon = Icons.nightlight_round;
        break;
      case DaySlot.morning:
        title = isDone ? 'تمت أذكار الصباح بحمد الله' : 'حان وقت أذكار الصباح';
        subtitle = isDone
            ? 'أصبحنا وأصبح الملك لله · تقبّل الله طاعتك'
            : 'أصبحنا وأصبح الملك لله · ابدأ يومك بالحصن';
        icon = isDone ? Icons.check_circle_rounded : Icons.wb_sunny_rounded;
        break;
      case DaySlot.duha:
        title = 'صلاة الضحى والاستغفار';
        subtitle = 'صلاة الأوابين · ركعتان تجزئ عن صدقة مفاصلك';
        icon = Icons.light_mode_rounded;
        break;
      case DaySlot.midday:
        title = 'أذكار الصلوات والتسبيح';
        subtitle = 'عَمِّر ظهيرتك بالاستغفار والتسبيح دبر كل صلاة مكتوبة';
        icon = Icons.access_time_rounded;
        break;
      case DaySlot.evening:
        title = isDone ? 'تمت أذكار المساء بحمد الله' : 'حان وقت أذكار المساء';
        subtitle = isDone
            ? 'أمسينا وأمسى الملك لله · حصنك الله بحفظه'
            : 'أمسينا وأمسى الملك لله · حصّن نفسك وأهلك';
        icon = isDone ? Icons.check_circle_rounded : Icons.wb_twilight_rounded;
        break;
      case DaySlot.night:
      case DaySlot.unknown:
        title = isDone ? 'تمت أذكار النوم بحمد الله' : 'أذكار النوم وسورة الملك';
        subtitle = isDone
            ? 'نوم هانئ وحفظ ورعاية من الرحمن'
            : 'باسمك ربي وضعت جنبي وبك أرفعه';
        icon = isDone ? Icons.check_circle_rounded : Icons.bedtime_rounded;
        break;
    }

    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => navigateToDhikrDirectly(context, ref, slot),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF28251C) : AppColors.goldPale,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: AppColors.goldDeep,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (isDone)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.teal.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: AppColors.teal,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'تم',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.teal,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : AppColors.cream,
              ),
              child: const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.green,
              ),
            ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/data/user/user_repository.dart' show UserCategories;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import 'widgets/activity_reminder_row.dart';
import 'widgets/daily_hadith_reminder_row.dart';
import 'widgets/daily_name_of_allah_reminder_row.dart';
import 'widgets/evening_summary_reminder_row.dart';
import 'widgets/hifz_reminder_row.dart';
import 'widgets/hourly_dhikr_section.dart';
import 'widgets/prayer_reminders_overview.dart';
import 'widgets/qiyam_reminder_row.dart';
import 'widgets/reminder_section_title.dart';
import 'widgets/sunnah_reminders_section.dart';
import 'widgets/weekly_summary_reminder_row.dart';

import '../notifications/notifications_screen.dart';

/// شاشة "التذكيرات" — كل ما يخصّ تذكيرات التطبيق مجمَّعاً بمكان واحد
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F1722) : AppColors.cream,
      appBar: GradientAppBar(
        title: 'التذكيرات والإشعارات',
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), Color(0xFF0B1915)]
            : const [Color(0xFF135B4C), Color(0xFF0A3A2F)],
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded),
            tooltip: 'سجل الرسائل والإشعارات',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const ReminderSectionTitle('تنبيهات الصلاة والأذان والإقامة 🕌'),
          const PrayerRemindersOverview(),
          const SizedBox(height: 24),
          const ReminderSectionTitle('تذكيرات يومية'),
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141D28) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.7),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Column(
                children: [
                  const ActivityReminderRow(
                    category: UserCategories.morningAzkar,
                    label: 'أذكار الصباح',
                    icon: Icons.wb_sunny_outlined,
                  ),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const ActivityReminderRow(
                    category: UserCategories.eveningAzkar,
                    label: 'أذكار المساء',
                    icon: Icons.nights_stay_outlined,
                  ),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const ActivityReminderRow(
                    category: UserCategories.dailyWird,
                    label: 'الورد اليومي',
                    icon: Icons.menu_book_outlined,
                  ),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const EveningSummaryReminderRow(),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const WeeklySummaryReminderRow(),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const QiyamReminderRow(),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const HifzReminderRow(),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const DailyHadithReminderRow(),
                  Divider(
                    height: 1,
                    color: (isDark ? AppColors.lineDark : AppColors.line).withValues(alpha: 0.5),
                  ),
                  const DailyNameOfAllahReminderRow(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const ReminderSectionTitle('أذكار وأدعية دورية 📿'),
          const HourlyDhikrSection(),
          const SizedBox(height: 24),
          const ReminderSectionTitle('تنبيهات السنن والأيام الفاضلة'),
          const SunnahRemindersSection(),
        ],
      ),
    );
  }
}


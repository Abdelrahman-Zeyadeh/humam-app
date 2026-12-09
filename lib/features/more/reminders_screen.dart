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

/// فلاتر أقسام التذكيرات لعدم ازدحام الشاشة وعرض القسم المطلوب بوضوح.
enum _ReminderSectionFilter { all, prayer, daily, sunnah }

/// شاشة "التذكيرات والإشعارات" — منظمة ضمن مجموعات واضحة قابلة للتصفية.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  _ReminderSectionFilter _filter = _ReminderSectionFilter.all;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);

    final showPrayer =
        _filter == _ReminderSectionFilter.all ||
        _filter == _ReminderSectionFilter.prayer;
    final showDaily =
        _filter == _ReminderSectionFilter.all ||
        _filter == _ReminderSectionFilter.daily;
    final showSunnah =
        _filter == _ReminderSectionFilter.all ||
        _filter == _ReminderSectionFilter.sunnah;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: GradientAppBar(
        title: 'التذكيرات والإشعارات',
        centerTitle: true,
        colors: isDark
            ? const [AppColors.surfaceDark, AppColors.bgDark]
            : const [AppColors.green, AppColors.greenDeep],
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
        children: [
          // بطاقة تمهيدية هادئة مع الوصول لسجل الإشعارات
          AppCard(
            padding: const EdgeInsets.all(14),
            borderColor: accent.withValues(alpha: 0.22),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    color: accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'إدارة تنبيهاتك بهدوء',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'تحكم في مواعيد الأذان والأوراد اليومية والسنن دون إزعاج.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: onSurface.withValues(alpha: 0.62),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const NotificationsScreen(),
                    ),
                  ),
                  child: const Text('السجل', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // شريط تصفية الأقسام
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const [
                  (_ReminderSectionFilter.all, 'الكل'),
                  (_ReminderSectionFilter.prayer, 'الصلاة والأذان'),
                  (_ReminderSectionFilter.daily, 'الأوراد اليومية'),
                  (_ReminderSectionFilter.sunnah, 'الذكر والسنن'),
                ]) ...[
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(
                        item.$2,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: _filter == item.$1,
                      onSelected: (_) => setState(() => _filter = item.$1),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          if (showPrayer) ...[
            const ReminderSectionTitle(
              'تنبيهات الصلاة والأذان',
              icon: Icons.mosque_outlined,
              subtitle: 'تخصيص صوت الأذان والتنبيه المسبق والإقامة',
            ),
            const PrayerRemindersOverview(),
            const SizedBox(height: 22),
          ],

          if (showDaily) ...[
            const ReminderSectionTitle(
              'أوراد اليوم والليلة',
              icon: Icons.today_outlined,
              subtitle: 'الأذكار، الورد القرآني، الحفظ، وملخص الإنجاز',
            ),
            AppCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Column(
                  children: [
                    const ActivityReminderRow(
                      category: UserCategories.morningAzkar,
                      label: 'أذكار الصباح',
                      icon: Icons.wb_sunny_outlined,
                    ),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const ActivityReminderRow(
                      category: UserCategories.eveningAzkar,
                      label: 'أذكار المساء',
                      icon: Icons.nights_stay_outlined,
                    ),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const ActivityReminderRow(
                      category: UserCategories.dailyWird,
                      label: 'الورد اليومي',
                      icon: Icons.menu_book_outlined,
                    ),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const QiyamReminderRow(),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const HifzReminderRow(),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const DailyHadithReminderRow(),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const DailyNameOfAllahReminderRow(),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const EveningSummaryReminderRow(),
                    Divider(height: 1, color: AppCard.border(context).withValues(alpha: 0.6)),
                    const WeeklySummaryReminderRow(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
          ],

          if (showSunnah) ...[
            const ReminderSectionTitle(
              'التسبيح والأذكار الدورية',
              icon: Icons.repeat_rounded,
              subtitle: 'رسائل ذكر متكررة خلال ساعات النهار',
            ),
            const HourlyDhikrSection(),
            const SizedBox(height: 22),
            const ReminderSectionTitle(
              'السنن والأيام الفاضلة',
              icon: Icons.calendar_today_outlined,
              subtitle: 'سورة الكهف، الصلاة على النبي، وصيام الإثنين والخميس',
            ),
            const SunnahRemindersSection(),
          ],
        ],
      ),
    );
  }
}


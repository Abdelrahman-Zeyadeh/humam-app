import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/dashboard_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/data/user/user_repository.dart' show UserCategories;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../habits/custom_habits_screen.dart';
import '../../hifz/hifz_screen.dart';
import '../../qiyam/qiyam_screen.dart';
import '../../shell/root_shell.dart';
import '../home_style_helpers.dart';

/// شبكة "سلاسل الاستمرار" (عدد الأيام المتتالية لكل عادة مفعَّلة بتخصيص الداشبورد)
class StreaksRow extends ConsumerWidget {
  const StreaksRow({super.key, this.trailing});

  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryStreakVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final activeKeys = ref.watch(dashboardCustomPrefsProvider);

    final allItems = [
      (
        key: 'prayers_fard',
        icon: Icons.mosque_outlined,
        label: 'الصلوات\nالخمس',
        days: userPrefs.fardPrayersStreakDays(),
        color: AppColors.navy,
        action: () => ref.read(rootTabIndexProvider.notifier).select(2),
      ),
      (
        key: UserCategories.morningAzkar,
        icon: Icons.wb_sunny_outlined,
        label: 'أذكار\nالصباح',
        days: userPrefs.activeStreakDaysFor(UserCategories.morningAzkar),
        color: AppColors.gold,
        action: () => ref.read(rootTabIndexProvider.notifier).select(3),
      ),
      (
        key: UserCategories.eveningAzkar,
        icon: Icons.wb_twilight,
        label: 'أذكار\nالمساء',
        days: userPrefs.activeStreakDaysFor(UserCategories.eveningAzkar),
        color: AppColors.teal,
        action: () => ref.read(rootTabIndexProvider.notifier).select(3),
      ),
      (
        key: 'daily_quran',
        icon: Icons.menu_book_outlined,
        label: 'الورد\nاليومي',
        days: userPrefs.activeStreakDays,
        color: AppColors.blue,
        action: () => ref.read(rootTabIndexProvider.notifier).select(1),
      ),
      (
        key: UserCategories.hifz,
        icon: Icons.school_outlined,
        label: 'الحفظ',
        days: userPrefs.activeStreakDaysFor(UserCategories.hifz),
        color: AppColors.purple,
        action: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const HifzScreen())),
      ),
      (
        key: UserCategories.nightAzkar,
        icon: Icons.bedtime_outlined,
        label: 'أذكار\nالنوم',
        days: userPrefs.activeStreakDaysFor(UserCategories.nightAzkar),
        color: AppColors.navyDeep,
        action: () => ref.read(rootTabIndexProvider.notifier).select(3),
      ),
      (
        key: UserCategories.qiyam,
        icon: Icons.dark_mode_outlined,
        label: 'قيام\nالليل',
        days: userPrefs.activeStreakDaysFor(UserCategories.qiyam),
        color: AppColors.navy,
        action: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const QiyamScreen())),
      ),
      (
        key: 'prayers_rawatib',
        icon: Icons.auto_awesome_outlined,
        label: 'السنن\nالرواتب',
        days: userPrefs.activeStreakDaysFor(UserCategories.rawatib),
        color: AppColors.blue,
        action: () => ref.read(rootTabIndexProvider.notifier).select(2),
      ),
      (
        key: 'tasbih',
        icon: Icons.fingerprint,
        label: 'التسبيح\nوالذكر',
        days: userPrefs.activeStreakDaysFor('tasbih'),
        color: AppColors.gold,
        action: () => ref.read(rootTabIndexProvider.notifier).select(3),
      ),
      (
        key: UserCategories.customHabitsAny,
        icon: Icons.checklist_rtl_outlined,
        label: 'عاداتي',
        days: userPrefs.activeStreakDaysFor(UserCategories.customHabitsAny),
        color: AppColors.purple,
        action: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const CustomHabitsScreen())),
      ),
    ];

    final filtered = allItems
        .where((it) => activeKeys.contains(it.key))
        .toList();
    if (filtered.isEmpty) return const SizedBox.shrink();

    final hasAnyProgress = filtered.any((it) => it.days > 0);
    if (!hasAnyProgress) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(
            icon: Icons.local_fire_department_outlined,
            label: 'سلاسل الاستمرار',
            trailing: trailing,
          ),
          AppCard(
            child: Row(
              children: [
                const Icon(Icons.emoji_events_outlined, color: AppColors.goldDeep, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ابدأ أول نشاط اليوم عشان تبلش سلاسل استمرارك تظهر هون',
                    style: TextStyle(fontSize: 12.5, color: homeTextSoft(context), height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final withProgress = filtered.where((it) => it.days > 0).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          icon: Icons.local_fire_department_outlined,
          label: 'سلاسل الاستمرار',
          trailing: trailing,
        ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.15,
          children: [
            for (final item in withProgress)
              _StreakChip(
                icon: item.icon,
                label: item.label,
                days: item.days,
                color: item.color,
                iconColor: switch (item.color) {
                  AppColors.gold => AppColors.goldDeep,
                  AppColors.teal => AppColors.tealDeep,
                  final c => c,
                },
                onTap: item.action,
              ),
          ],
        ),
      ],
    );
  }
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({
    required this.icon,
    required this.label,
    required this.days,
    required this.color,
    required this.onTap,
    Color? iconColor,
  }) : iconColor = iconColor ?? color;

  final IconData icon;
  final String label;
  final int days;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      onTap: onTap,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: iconColor, size: 14),
            ),
            const SizedBox(height: 5),
            Text(
              '$days',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: homeTextStrong(context),
              ),
            ),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9.5,
                color: homeTextSoft(context),
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

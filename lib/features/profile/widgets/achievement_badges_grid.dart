import 'package:flutter/material.dart';

import '../../../core/text/time_format.dart';
import 'profile_shared_widgets.dart';

class AchievementBadgesGrid extends StatelessWidget {
  const AchievementBadgesGrid({
    super.key,
    required this.streakDays,
    required this.fajrStreak,
    required this.totalTasbih,
    required this.pages30Days,
    required this.audioMinutes30Days,
  });

  final int streakDays;
  final int fajrStreak;
  final int totalTasbih;
  final int pages30Days;
  final int audioMinutes30Days;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final ratio = (0.95 / textScale.clamp(1.0, 1.4)).clamp(0.68, 0.95);

    return Column(
      children: [
        const SectionHeader(title: 'شارات الإنجاز'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 8,
          childAspectRatio: ratio,
          children: [
            BadgeItem(
              icon: Icons.local_fire_department,
              label: '${toArabicDigits(3)} أيام',
              isUnlocked: streakDays >= 3,
            ),
            BadgeItem(
              icon: Icons.local_fire_department,
              label: 'أسبوع',
              isUnlocked: streakDays >= 7,
            ),
            BadgeItem(
              icon: Icons.star_rounded,
              label: 'شهر',
              isUnlocked: streakDays >= 30,
            ),
            BadgeItem(
              icon: Icons.workspace_premium_rounded,
              label: '${toArabicDigits(100)} يوم',
              isUnlocked: streakDays >= 100,
            ),
            BadgeItem(
              icon: Icons.fingerprint,
              label: '${toArabicDigits(1000)} تسبيح',
              isUnlocked: totalTasbih >= 1000,
            ),
            BadgeItem(
              icon: Icons.auto_awesome,
              label: '١٠ آلاف تسبيح',
              isUnlocked: totalTasbih >= 10000,
            ),
            BadgeItem(
              icon: Icons.menu_book_rounded,
              label: '${toArabicDigits(100)} صفحة',
              isUnlocked: pages30Days >= 100,
            ),
            BadgeItem(
              icon: Icons.headphones,
              label: '${toArabicDigits(600)} دقيقة',
              isUnlocked: audioMinutes30Days >= 600,
            ),
            BadgeItem(
              icon: Icons.mosque,
              label: '${toArabicDigits(30)} فجراً',
              isUnlocked: fajrStreak >= 30,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'تُفتح الشارات تلقائياً عند وصول نشاطك للهدف المذكور.',
          style: TextStyle(
            fontSize: 10.5,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.48),
          ),
        ),
      ],
    );
  }
}

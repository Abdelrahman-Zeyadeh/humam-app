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
    return Column(
      children: [
        const SectionHeader(title: 'شارات الإنجاز'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 8,
          childAspectRatio: 0.82,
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
              label: '${toArabicDigits(10)}K تسبيح',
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
            fontSize: 10,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.42),
          ),
        ),
      ],
    );
  }
}

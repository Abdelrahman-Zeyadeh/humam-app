import 'package:flutter/material.dart';

import '../../../core/text/time_format.dart';
import '../../../core/theme/app_colors.dart';
import 'profile_shared_widgets.dart';

class TodayStatsSection extends StatelessWidget {
  const TodayStatsSection({
    super.key,
    required this.azkarToday,
    required this.pagesToday,
    required this.audioMinutesToday,
    required this.prayersToday,
  });

  final int azkarToday;
  final int pagesToday;
  final int audioMinutesToday;
  final int prayersToday;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SectionHeader(title: 'إحصائيات اليوم'),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.teal.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'مباشرة من نشاطك',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.teal,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatCard(
                title: 'أذكار وتسبيحات',
                value: toArabicDigits(azkarToday),
                icon: Icons.auto_awesome,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatCard(
                title: 'صفحات القرآن',
                value: toArabicDigits(pagesToday),
                icon: Icons.menu_book_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StatCard(
                title: 'دقائق الاستماع',
                value: toArabicDigits(audioMinutesToday),
                icon: Icons.headphones_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatCard(
                title: 'الصلوات المسجلة',
                value: toArabicDigits('$prayersToday/5'),
                icon: Icons.mosque_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'تُحدَّث هذه الأرقام من سجل قراءتك واستماعك وأذكارك.',
          style: TextStyle(
            fontSize: 10,
            height: 1.4,
            color: onSurface.withValues(alpha: 0.42),
          ),
        ),
      ],
    );
  }
}

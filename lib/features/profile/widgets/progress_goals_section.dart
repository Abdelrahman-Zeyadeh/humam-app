import 'package:flutter/material.dart';

import 'profile_shared_widgets.dart';

class ProgressGoalsSection extends StatelessWidget {
  const ProgressGoalsSection({
    super.key,
    required this.morningDone,
    required this.eveningDone,
    required this.pagesToday,
    required this.prayersToday,
    required this.audioMinutesToday,
    required this.hifzStreak,
  });

  final bool morningDone;
  final bool eveningDone;
  final int pagesToday;
  final int prayersToday;
  final int audioMinutesToday;
  final int hifzStreak;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'تحليل التقدم'),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                ProgressGoalRow(
                  label: 'أذكار الصباح والمساء',
                  current: (morningDone ? 1 : 0) + (eveningDone ? 1 : 0),
                  total: 2,
                  icon: Icons.auto_awesome,
                ),
                const SizedBox(height: 12),
                ProgressGoalRow(
                  label: 'ورد القرآن اليوم (4 صفحات)',
                  current: pagesToday,
                  total: 4,
                  icon: Icons.menu_book_outlined,
                ),
                const SizedBox(height: 12),
                ProgressGoalRow(
                  label: 'الصلوات المسجلة',
                  current: prayersToday,
                  total: 5,
                  icon: Icons.mosque_outlined,
                ),
                const SizedBox(height: 12),
                ProgressGoalRow(
                  label: 'استماع القرآن (30 دقيقة)',
                  current: audioMinutesToday,
                  total: 30,
                  icon: Icons.headphones_outlined,
                ),
                const SizedBox(height: 12),
                ProgressGoalRow(
                  label: 'الحفظ والمراجعة (7 أيام)',
                  current: hifzStreak.clamp(0, 7),
                  total: 7,
                  icon: Icons.school_outlined,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

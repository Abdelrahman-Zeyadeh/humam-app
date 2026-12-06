import 'package:flutter/material.dart';

import '../../../core/text/time_format.dart';
import '../../../core/theme/app_colors.dart';
import 'profile_shared_widgets.dart';

class DailyStreakSection extends StatelessWidget {
  const DailyStreakSection({
    super.key,
    required this.streakDays,
    required this.bestStreak,
    required this.weekDays,
  });

  final int streakDays;
  final int bestStreak;
  final List<bool> weekDays;

  static const _labels = ['سب', 'أح', 'إث', 'ثل', 'أر', 'خم', 'جم'];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final todayIndex = (DateTime.now().weekday % 7 + 1) % 7;
    final doneCount = weekDays.where((done) => done).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'الانتظام اليومي'),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E2836) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? AppColors.lineDark : AppColors.line,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (var i = 0; i < _labels.length; i++)
                    _DayDot(
                      label: _labels[i],
                      done: i < weekDays.length && weekDays[i],
                      isToday: i == todayIndex,
                      isDark: isDark,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(
                height: 1,
                color: (isDark ? Colors.white : Colors.black).withValues(
                  alpha: 0.06,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  StreakMetric(
                    label: 'الحالي',
                    value: toArabicDigits(streakDays),
                  ),
                  StreakMetric(
                    label: 'أقوى سلسلة',
                    value: toArabicDigits(bestStreak),
                  ),
                  StreakMetric(
                    label: 'هذا الأسبوع',
                    value: toArabicDigits('$doneCount/${_labels.length}'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'يُضاء اليوم عند أي نشاط: قرآن، أذكار، استماع، أو تسبيح.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9.5,
                  height: 1.4,
                  color: onSurface.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({
    required this.label,
    required this.done,
    required this.isToday,
    required this.isDark,
  });

  final String label;
  final bool done;
  final bool isToday;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final inactive = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.045,
    );

    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: done
                ? const LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [Color(0xFFF0A24A), Color(0xFFE67E22)],
                  )
                : null,
            color: done ? null : inactive,
            border: isToday
                ? Border.all(
                    color: done
                        ? AppColors.goldSoft
                        : AppColors.goldDeep.withValues(alpha: 0.65),
                    width: 1.6,
                  )
                : null,
          ),
          alignment: Alignment.center,
          child: Icon(
            done ? Icons.local_fire_department : Icons.circle_outlined,
            size: done ? 18 : 13,
            color: done
                ? Colors.white
                : onSurface.withValues(alpha: isToday ? 0.35 : 0.18),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
            color: isToday
                ? AppColors.goldDeep
                : onSurface.withValues(alpha: 0.55),
          ),
        ),
      ],
    );
  }
}

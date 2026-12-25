import 'package:flutter/material.dart';

import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'azkar_repository.dart' show AzkarPeriod;
import 'tasbih_screen.dart';

/// شاشة تهنئة وإحصاء تحفيزية تظهر بعد إتمام أذكار الصباح أو المساء:
/// - عدد الأذكار التي قرأتها اليوم.
/// - عدد التسبيحات اليوم.
/// - إجمالي القراءات في التطبيق (الأذكار التراكمية + التسبيح التراكمي).
/// - سلسلة الاستمرار الحالية (أيام متتالية).
class AzkarCompletionScreen extends StatelessWidget {
  const AzkarCompletionScreen({
    super.key,
    required this.period,
    required this.azkarReadToday,
    required this.periodTotal,
    required this.tasbihToday,
    required this.lifetimeTotalReads,
    required this.streakDays,
  });

  final AzkarPeriod period;
  final int azkarReadToday;
  final int periodTotal;
  final int tasbihToday;
  final int lifetimeTotalReads;
  final int streakDays;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final green = isDark ? AppColors.greenOnDark : AppColors.green;
    final title = period == AzkarPeriod.morning
        ? 'أتممت أذكار الصباح'
        : 'أتممت أذكار المساء';

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'حصاد اليوم الإيماني',
        centerTitle: true,
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              children: [
                const Spacer(flex: 1),
                // ميدالية الإنجاز الهادئة (دون أي إيموجي)
                Container(
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        AppColors.green.withValues(alpha: isDark ? 0.35 : 0.16),
                        AppColors.gold.withValues(alpha: isDark ? 0.24 : 0.14),
                      ],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.55),
                      width: 1.8,
                    ),
                  ),
                  child: Icon(
                    Icons.verified_rounded,
                    size: 40,
                    color: green,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'تقبّل الله طاعتك وجعلها لك حرزاً وبركةً في يومك',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: onSurface.withValues(alpha: 0.68),
                  ),
                ),
                const SizedBox(height: 22),

                // شبكة الإحصاءات الأربع التحفيزية
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        icon: Icons.menu_book_outlined,
                        label: 'أذكار اليوم',
                        value: toArabicDigits(azkarReadToday),
                        hint: 'من ${toArabicDigits(periodTotal)} بهذه الفترة',
                        color: green,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        icon: Icons.fingerprint_rounded,
                        label: 'تسبيحات اليوم',
                        value: toArabicDigits(tasbihToday),
                        hint: 'مسبحة اليوم',
                        color: gold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        icon: Icons.local_fire_department_rounded,
                        label: 'سلسلة الاستمرار',
                        value: '${toArabicDigits(streakDays)} يوم',
                        hint: 'مواظبة متتالية',
                        color: const Color(0xFFB5622A),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatTile(
                        icon: Icons.auto_awesome_rounded,
                        label: 'إجمالي القراءة',
                        value: toArabicDigits(lifetimeTotalReads),
                        hint: 'الأذكار والتسبيح معاً',
                        color: AppColors.teal,
                      ),
                    ),
                  ],
                ),

                const Spacer(flex: 2),

                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.fingerprint_rounded, size: 20),
                  label: const Text(
                    'الانتقال إلى المسبحة',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  onPressed: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const TasbihScreen()),
                    );
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text(
                    'العودة',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.hint,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String hint;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      borderColor: color.withValues(alpha: 0.28),
      child: Column(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: onSurface.withValues(alpha: 0.54),
            ),
          ),
        ],
      ),
    );
  }
}

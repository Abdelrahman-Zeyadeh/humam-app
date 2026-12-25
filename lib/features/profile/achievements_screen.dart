import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/dashboard_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_providers.dart';
import '../../core/data/user/user_repository.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../home/weekly_report_screen.dart';

/// درجة إنجاز واحدة — من الأدنى للأعلى
class _Tier {
  const _Tier(this.minDays, this.label, this.badgeIcon, this.badgeColor);
  final int minDays;
  final String label;
  final IconData badgeIcon;
  final Color badgeColor;
}

const List<_Tier> _kTiers = [
  _Tier(3, 'بداية قوية', Icons.eco_rounded, AppColors.teal),
  _Tier(7, 'أسبوع كامل', Icons.military_tech_rounded, Color(0xFFCD7F32)),
  _Tier(30, 'شهر كامل', Icons.military_tech_rounded, Color(0xFF94A3B8)),
  _Tier(100, 'مئة يوم', Icons.workspace_premium_rounded, AppColors.goldDeep),
  _Tier(365, 'سنة كاملة', Icons.auto_awesome_rounded, AppColors.gold),
];

class _TierInfo {
  const _TierInfo({
    required this.currentLabel,
    required this.currentIndex,
    required this.nextThreshold,
    required this.badgeIcon,
    required this.badgeColor,
  });

  final String? currentLabel;
  final int currentIndex;
  final int? nextThreshold;
  final IconData badgeIcon;
  final Color badgeColor;

  static _TierInfo forDays(int days) {
    var idx = -1;
    for (var i = 0; i < _kTiers.length; i++) {
      if (days >= _kTiers[i].minDays) idx = i;
    }
    final next = idx + 1 < _kTiers.length ? _kTiers[idx + 1].minDays : null;
    return _TierInfo(
      currentLabel: idx == -1 ? null : _kTiers[idx].label,
      currentIndex: idx,
      nextThreshold: next,
      badgeIcon: idx == -1 ? Icons.lock_outline_rounded : _kTiers[idx].badgeIcon,
      badgeColor: idx == -1 ? AppColors.inkFaint : _kTiers[idx].badgeColor,
    );
  }
}

int _streakDaysForKey(UserPrefs prefs, String key) {
  switch (key) {
    case 'prayers_fard':
      return prefs.fardPrayersStreakDays();
    case 'daily_quran':
      return prefs.activeStreakDays;
    case 'prayers_rawatib':
      return prefs.activeStreakDaysFor(UserCategories.rawatib);
    default:
      return prefs.activeStreakDaysFor(key);
  }
}

/// شاشة الإنجازات والأوسمة الروحية — إعادة تصميم حيوية وفاخرة:
/// - أوسمة إسلامية ثلاثية الأبعاد ودرجات ترقية تصاعدية.
/// - إحصائيات معالم عامة مذهبة وتقرير أسبوعي متكامل.
/// - تتبع استمرارية الطاعات بروح تحفيزية راقية.
class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(categoryStreakVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final repo = ref.watch(userRepositoryProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final completedKhatmas = repo.totalCompletedKhatmasCount;
    final completedHifzPlans = repo.totalCompletedHifzPlansCount;
    final bestStreak = repo.bestCurrentStreakDays();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: GradientAppBar(
          title: 'الأوسمة والإنجازات',
          centerTitle: true,
          colors: isDark
              ? const [AppColors.surfaceDark, AppColors.bgDark]
              : const [AppColors.green, AppColors.greenDeep],
        ),
        body: IslamicPatternBackground(
          child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
          children: [
            // 1. شريط المعالم العامة الثلاثة الفاخر
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    icon: Icons.local_fire_department_rounded,
                    color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                    value: toArabicDigits(bestStreak),
                    label: 'أقوى سلسلة',
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    icon: Icons.bookmark_rounded,
                    color: isDark ? AppColors.greenOnDark : AppColors.green,
                    value: toArabicDigits(completedKhatmas),
                    label: 'ختمات مكتملة',
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    icon: Icons.menu_book_rounded,
                    color: isDark ? AppColors.greenOnDark : AppColors.tealDeep,
                    value: toArabicDigits(completedHifzPlans),
                    label: 'خطط الحفظ',
                    isDark: isDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 2. بطاقة التقرير الأسبوعي المدمجة
            AppCard(
              padding: EdgeInsets.zero,
              borderColor: goldColor.withValues(alpha: isDark ? 0.25 : 0.28),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const WeeklyReportScreen(),
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (isDark ? goldColor : AppColors.green)
                        .withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.insights_rounded,
                    color: isDark ? goldColor : AppColors.green,
                    size: 20,
                  ),
                ),
                title: Text(
                  'التقرير الأسبوعي للأداء والعبادات',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                subtitle: Text(
                  'ملخص قراءتك وحفظك وأذكارك وصلواتك خلال الأسبوع',
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.58),
                  ),
                ),
                trailing: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 14,
                  color: goldColor,
                ),
              ),
            ),
            const SizedBox(height: 22),

            // 3. قسم أوسمة الاستمرارية
            Row(
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  size: 20,
                  color: goldColor,
                ),
                const SizedBox(width: 8),
                Text(
                  'أوسمة المداومة والارتقاء',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                '«أَحَبُّ الْأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ» — داوم على طاعتك لترتقي بالوسام',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 4. شبكة الأوسمة الإسلامية المنقوشة
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: kAvailableDashboardStreaks.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.05,
              ),
              itemBuilder: (context, i) {
                final item = kAvailableDashboardStreaks[i];
                final days = _streakDaysForKey(userPrefs, item.key);
                return _CrestCard(
                  item: item,
                  days: days,
                  isDark: isDark,
                  goldColor: goldColor,
                );
              },
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    required this.isDark,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      borderColor: color.withValues(alpha: 0.25),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: onSurface,
              fontFamily: 'IBMPlexSansArabic',
              height: 1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: onSurface.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة الوسام الإسلامي المنقوش (3D Embossed Crest)
class _CrestCard extends StatelessWidget {
  const _CrestCard({
    required this.item,
    required this.days,
    required this.isDark,
    required this.goldColor,
  });

  final DashboardStreakItem item;
  final int days;
  final bool isDark;
  final Color goldColor;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final tier = _TierInfo.forDays(days);
    final achieved = tier.currentIndex >= 0;
    final primaryColor = achieved
        ? item.defaultColor
        : onSurface.withValues(alpha: 0.35);
    final progress = tier.nextThreshold == null
        ? 1.0
        : (days / tier.nextThreshold!).clamp(0.0, 1.0);

    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: achieved
          ? primaryColor.withValues(alpha: 0.45)
          : AppCard.border(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: achieved ? 0.15 : 0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(item.icon, size: 16, color: primaryColor),
              ),
              Icon(tier.badgeIcon, size: 20, color: tier.badgeColor),
            ],
          ),
          const Spacer(),

          // اسم الطاعة
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 2),

          // اسم الدرجة
          Text(
            achieved ? tier.currentLabel! : 'لم تبدأ بعد',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: primaryColor,
            ),
          ),
          const SizedBox(height: 2),

          // عدد الأيام
          Text(
            tier.nextThreshold == null
                ? '${toArabicDigits(days)} يوماً — أعلى وسام'
                : '${toArabicDigits(days)} من ${toArabicDigits(tier.nextThreshold)} يوماً',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: onSurface.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 8),

          // شريط التقدم الناعم
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: (isDark ? Colors.white : Colors.black)
                  .withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation(primaryColor),
            ),
          ),
        ],
      ),
    );
  }
}

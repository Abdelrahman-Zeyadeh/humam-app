import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/dashboard_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_providers.dart';
import '../../core/data/user/user_repository.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../home/weekly_report_screen.dart';

/// درجة إنجاز واحدة — من الأدنى للأعلى
class _Tier {
  const _Tier(this.minDays, this.label, this.medalIcon);
  final int minDays;
  final String label;
  final String medalIcon;
}

const List<_Tier> _kTiers = [
  _Tier(3, 'بداية قوية', '🌱'),
  _Tier(7, 'أسبوع كامل', '🥉'),
  _Tier(30, 'شهر كامل', '🥈'),
  _Tier(100, 'مئة يوم', '🥇'),
  _Tier(365, 'سنة كاملة', '👑'),
];

class _TierInfo {
  const _TierInfo({
    required this.currentLabel,
    required this.currentIndex,
    required this.nextThreshold,
    required this.medalIcon,
  });

  final String? currentLabel;
  final int currentIndex;
  final int? nextThreshold;
  final String medalIcon;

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
      medalIcon: idx == -1 ? '🔒' : _kTiers[idx].medalIcon,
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
    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;

    final completedKhatmas = repo.totalCompletedKhatmasCount;
    final completedHifzPlans = repo.totalCompletedHifzPlansCount;
    final bestStreak = repo.bestCurrentStreakDays();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0B141E) : AppColors.cream,
        appBar: GradientAppBar(
          title: 'الأوسمة والإنجازات الروحية',
          centerTitle: true,
          colors: isDark
              ? const [Color(0xFF0F2236), Color(0xFF0A1624)]
              : const [Color(0xFF135B4C), Color(0xFF0A3A2F)],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
          children: [
            // 1. شريط المعالم العامة الثلاثة الفاخر
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    icon: Icons.local_fire_department_rounded,
                    color: const Color(0xFFE65100),
                    value: toArabicDigits(bestStreak),
                    label: 'أقوى سلسلة',
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    icon: Icons.bookmark_rounded,
                    color: const Color(0xFF0288D1),
                    value: toArabicDigits(completedKhatmas),
                    label: 'ختمات مكتملة',
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    icon: Icons.menu_book_rounded,
                    color: const Color(0xFF7B1FA2),
                    value: toArabicDigits(completedHifzPlans),
                    label: 'خطط الحفظ',
                    isDark: isDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 2. بطاقة التقرير الأسبوعي المدمجة
            Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF131D2A) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: goldColor.withValues(alpha: isDark ? 0.22 : 0.25),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: (isDark ? goldColor : const Color(0xFF135B4C))
                          .withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.insights_rounded,
                      color: isDark ? goldColor : const Color(0xFF135B4C),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'التقرير الأسبوعي للأداء والعبادات',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF1C2B3A),
                    ),
                  ),
                  subtitle: Text(
                    'ملخص قراءتك وحفظك وأذكارك وصلواتك خلال الأسبوع',
                    style: TextStyle(
                      fontSize: 11,
                      color: onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                  trailing: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 14,
                    color: goldColor,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const WeeklyReportScreen(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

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
                    color: isDark ? Colors.white : const Color(0xFF1C2B3A),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '«أَحَبُّ الْأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ» — داوم على طاعتك لترتقي بالوسام',
              style: TextStyle(
                fontSize: 11.5,
                color: onSurface.withValues(alpha: 0.6),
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
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2A) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.25 : 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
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
              color: isDark ? Colors.white : const Color(0xFF1C2B3A),
              fontFamily: 'Cairo',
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
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.65),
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

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2A) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: achieved
              ? primaryColor.withValues(alpha: isDark ? 0.4 : 0.45)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : AppColors.line),
          width: achieved ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (achieved ? primaryColor : Colors.black).withValues(
              alpha: isDark ? 0.22 : 0.04,
            ),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // شارة الوسام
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
              Text(tier.medalIcon, style: const TextStyle(fontSize: 18)),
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
              color: isDark ? Colors.white : const Color(0xFF1C2B3A),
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
                ? '${toArabicDigits(days)} يوماً — أعلى وسام! 🏆'
                : '${toArabicDigits(days)} / ${toArabicDigits(tier.nextThreshold)} يوماً',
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

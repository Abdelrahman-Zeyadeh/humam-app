import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/tasbih_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show UserCategories;
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import '../prayer/prayer_times_service.dart'
    show PrayerMoment, hasMomentArrivedToday;
import 'azkar_completion_screen.dart';
import 'azkar_dhikr_frame.dart';
import 'azkar_focus_mode_screen.dart';
import 'azkar_progress.dart';
import 'azkar_repository.dart';
import 'azkar_style_prefs.dart';

const _kLifetimeAzkarReadsKey = 'azkar_lifetime_reads_total';

Future<void> _openCompletionSummary(
  BuildContext context,
  WidgetRef ref, {
  required AzkarPeriod period,
  required List<Dhikr> allAzkar,
  required List<Dhikr> periodList,
}) async {
  final sp = ref.read(sharedPreferencesProvider);
  final userPrefs = ref.read(userPrefsProvider);
  final tasbih = ref.read(tasbihPrefsProvider);
  final progress = ref.read(azkarProgressProvider);
  final category = period == AzkarPeriod.morning
      ? UserCategories.morningAzkar
      : UserCategories.eveningAzkar;

  final morningDone = allAzkar
      .where((d) =>
          d.appliesTo(AzkarPeriod.morning) &&
          (progress[(AzkarPeriod.morning, d.order)] ?? d.count) <= 0)
      .length;
  final eveningDone = allAzkar
      .where((d) =>
          d.appliesTo(AzkarPeriod.evening) &&
          (progress[(AzkarPeriod.evening, d.order)] ?? d.count) <= 0)
      .length;
  final lifetimeAzkar = sp.getInt(_kLifetimeAzkarReadsKey) ?? 0;
  final streak = userPrefs.activeStreakDaysFor(category);

  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AzkarCompletionScreen(
        period: period,
        azkarReadToday: morningDone + eveningDone,
        periodTotal: periodList.length,
        tasbihToday: tasbih.todayCount,
        lifetimeTotalReads: lifetimeAzkar + tasbih.totalCount,
        streakDays: streak > 0 ? streak : 1,
      ),
    ),
  );
}

/// تصنيف درجة صحة الحديث لكل ذكر صباح/مساء وفق المصدر العلمي الموثَّق داخل `assets/azkar/azkar.json`.
enum DhikrHadithGrade {
  all('الكل', Color(0xFF0E5244)),
  sahih('صحيح', Color(0xFF15803D)),
  hasan('حسن', Color(0xFFB47812)),
  weak('ضعيف الإسناد', Color(0xFFB91C1C));

  const DhikrHadithGrade(this.label, this.color);
  final String label;
  final Color color;
}

/// تصنيف موثّق مبني حرفياً على نصوص `source` الموجودة في `assets/azkar/azkar.json`.
DhikrHadithGrade gradeForMorningEveningDhikr(Dhikr d) {
  final s = d.source ?? '';
  if (d.order == 30) return DhikrHadithGrade.weak;
  if (d.order == 45) return DhikrHadithGrade.hasan; // ضعّف الألباني إسناده وحسّنه الأرناؤوط وصححه بشواهده
  if (d.order == 19) return DhikrHadithGrade.sahih; // صححه الألباني في صحيح ابن ماجه
  if (d.order == 28) return DhikrHadithGrade.sahih; // صحيح الترمذي وصحيح ابن ماجه
  if (d.order == 35) return DhikrHadithGrade.hasan; // إسنادين أحدهما جيد / صحيح الترغيب
  if (d.order == 38) return DhikrHadithGrade.hasan; // حسنه ابن حجر والألباني
  if (const {1, 11, 12, 13, 14, 15, 20, 22, 23, 27, 29}.contains(d.order)) {
    return DhikrHadithGrade.hasan;
  }
  if (s.contains('البخاري') && !s.contains('الأدب المفرد') ||
      s.contains('مسلم') ||
      s.contains('صحيح الترمذي') ||
      s.contains('صحيح ابن ماجه') ||
      s.contains('صحيح الترغيب') ||
      s.contains('صحيح الجامع') ||
      s.contains('السلسلة الصحيحة') ||
      s.contains('صحح') ||
      s.contains('صحّح')) {
    return DhikrHadithGrade.sahih;
  }
  if (s.contains('ضعفه') || s.contains('ضعّف')) return DhikrHadithGrade.weak;
  if (s.contains('حسنه') || s.contains('حسّن')) return DhikrHadithGrade.hasan;
  return DhikrHadithGrade.sahih;
}

class AzkarGradeFilterNotifier extends Notifier<DhikrHadithGrade> {
  @override
  DhikrHadithGrade build() => DhikrHadithGrade.all;
  void select(DhikrHadithGrade g) => state = g;
}

final azkarGradeFilterProvider =
    NotifierProvider<AzkarGradeFilterNotifier, DhikrHadithGrade>(
      AzkarGradeFilterNotifier.new,
    );

Color _cardBorder(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? AppColors.lineDark
    : AppColors.line;

/// شاشة أذكار الصباح والمساء بتصميم هادئ ومريح مع دعم وضع التركيز وزر "تمّ" السريع.
class AzkarScreen extends ConsumerWidget {
  const AzkarScreen({super.key, required this.period});
  final AzkarPeriod period;

  String get _title =>
      period == AzkarPeriod.morning ? 'أذكار الصباح' : 'أذكار المساء';
  String get _category => period == AzkarPeriod.morning
      ? UserCategories.morningAzkar
      : UserCategories.eveningAzkar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userPrefs = ref.watch(userPrefsProvider);
    final category = _category;

    // متابعة إتمام أذكار الفترة لتسجيل السلسلة اليومية + الإحصاء التراكمي + شاشة التهنئة
    ref.listen(azkarProgressProvider, (prev, next) {
      final list = ref.read(azkarListProvider).value;
      if (list == null) return;
      final relevant = list.where((d) => d.appliesTo(period)).toList();
      if (relevant.isEmpty) return;

      // احتساب كل ذكر يكتمل حديثاً ضمن إجمالي القراءة التراكمي في التطبيق
      if (prev != null) {
        var newlyDone = 0;
        for (final d in relevant) {
          final key = (period, d.order);
          final before = prev[key] ?? d.count;
          final after = next[key] ?? d.count;
          if (before > 0 && after <= 0) newlyDone++;
        }
        if (newlyDone > 0) {
          final sp = ref.read(sharedPreferencesProvider);
          final current = sp.getInt(_kLifetimeAzkarReadsKey) ?? 0;
          sp.setInt(_kLifetimeAzkarReadsKey, current + newlyDone);
        }
      }

      final wasAllDone = prev != null &&
          relevant.every((d) => (prev[(period, d.order)] ?? d.count) <= 0);
      final allDone = relevant.every(
        (d) => (next[(period, d.order)] ?? d.count) <= 0,
      );
      if (allDone) {
        userPrefs.bumpCategoryStreakIfNewDay(category).then((_) {
          ref.read(categoryStreakVersionProvider.notifier).bump();
          if (!wasAllDone && context.mounted) {
            _openCompletionSummary(
              context,
              ref,
              period: period,
              allAzkar: list,
              periodList: relevant,
            );
          }
        });
      }
    });

    final azkarAsync = ref.watch(azkarListProvider);

    return Scaffold(
      body: IslamicPatternBackground(
        child: azkarAsync.when(
          loading: () => const LoadingState(label: 'جارٍ تحميل الأذكار…'),
          error: (e, _) => ErrorState(
            title: 'تعذّر تحميل الأذكار',
            subtitle: 'تأكد من توفر بيانات الأذكار ثم أعد المحاولة.',
            onRetry: () => ref.invalidate(azkarListProvider),
          ),
          data: (all) {
            final periodList = all.where((d) => d.appliesTo(period)).toList();

            return Column(
              children: [
                _AzkarHeader(title: _title, period: period, azkarList: periodList),
                _AzkarProgressStrip(
                  period: period,
                  category: category,
                  azkarList: periodList,
                ),
                Expanded(child: _PeriodAzkarList(period: period)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// رأس خفيف: عنوان + تاريخ هجري صغير + وضع التركيز + قائمة إجراءات.
class _AzkarHeader extends ConsumerWidget {
  const _AzkarHeader({
    required this.title,
    required this.period,
    required this.azkarList,
  });

  final String title;
  final AzkarPeriod period;
  final List<Dhikr> azkarList;

  Future<void> _completeAll(BuildContext context, WidgetRef ref) async {
    final hour = DateTime.now().hour;
    final isNormalTime = period == AzkarPeriod.morning
        ? (hour >= 4 && hour < 15)
        : (hour >= 13);
    if (!isNormalTime) {
      final confirm = await AppConfirmationDialog.show(
        context,
        title: 'تأكيد إتمام الأذكار',
        message: period == AzkarPeriod.morning
            ? 'أنت خارج وقت أذكار الصباح المعتاد (من الفجر حتى الزوال). هل تود تأكيد إتمامها الآن؟'
            : 'أنت خارج وقت أذكار المساء المعتاد (يبدأ بعد الظهر/العصر). هل تود تأكيد إتمامها الآن؟',
        confirmLabel: 'تأكيد الإتمام',
        icon: Icons.check_circle_outline_rounded,
      );
      if (confirm != true) return;
    }

    final orders = azkarList.map((d) => d.order).toList();
    ref.read(azkarProgressProvider.notifier).completePeriod(period, orders);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تسجيل إتمام جميع أذكار هذه الفترة'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _openFocus(BuildContext context, WidgetRef ref) {
    final ordered = [
      ...azkarList.where((d) => d.count < 10),
      ...azkarList.where((d) => d.count >= 10),
    ];
    final progress = ref.read(azkarProgressProvider);
    var index = ordered.indexWhere(
      (d) => (progress[(period, d.order)] ?? d.count) > 0,
    );
    if (index < 0) index = 0;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AzkarFocusModeScreen(
          azkar: ordered,
          period: period,
          initialIndex: index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideDone = ref.watch(hideCompletedAzkarProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          4,
          MediaQuery.of(context).padding.top + 4,
          6,
          10,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: isDark
                ? const [Color(0xFF0B1B18), Color(0xFF071412)]
                : const [Color(0xFF17614F), Color(0xFF0D4A3D)],
          ),
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: 'رجوع',
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_forward, color: Colors.white),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'حصن المسلم · ${toArabicDigits(azkarList.length)} ذكرًا',
                    style: const TextStyle(
                      color: AppColors.goldSoft,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'تيسير ورخصة من السنّة النبوية',
              icon: const Icon(
                Icons.spa_outlined,
                color: AppColors.goldSoft,
                size: 20,
              ),
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                  ),
                  builder: (_) => const Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: _SunnahGuidanceBanner(initiallyExpanded: true),
                  ),
                );
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'وضع التركيز',
              icon: const Icon(
                Icons.center_focus_strong,
                color: Colors.white,
                size: 21,
              ),
              onPressed: () => _openFocus(context, ref),
            ),
            PopupMenuButton<_AzkarMenuAction>(
              tooltip: 'خيارات',
              icon: const Icon(Icons.more_vert, color: Colors.white, size: 21),
              onSelected: (action) async {
                switch (action) {
                  case _AzkarMenuAction.focus:
                    _openFocus(context, ref);
                  case _AzkarMenuAction.completeAll:
                    await _completeAll(context, ref);
                  case _AzkarMenuAction.toggleHide:
                    await ref
                        .read(hideCompletedAzkarProvider.notifier)
                        .toggle();
                  case _AzkarMenuAction.reset:
                    ref
                        .read(azkarProgressProvider.notifier)
                        .resetPeriod(period);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('تمت إعادة ضبط عداد الأذكار'),
                        ),
                      );
                    }
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: _AzkarMenuAction.focus,
                  child: _MenuRow(
                    icon: Icons.center_focus_strong,
                    label: 'وضع التركيز',
                  ),
                ),
                const PopupMenuItem(
                  value: _AzkarMenuAction.completeAll,
                  child: _MenuRow(
                    icon: Icons.done_all_rounded,
                    label: 'إتمام الكل',
                  ),
                ),
                PopupMenuItem(
                  value: _AzkarMenuAction.toggleHide,
                  child: _MenuRow(
                    icon: hideDone
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    label: hideDone
                        ? 'إظهار الأذكار المكتملة'
                        : 'إخفاء الأذكار المكتملة',
                  ),
                ),
                const PopupMenuItem(
                  value: _AzkarMenuAction.reset,
                  child: _MenuRow(
                    icon: Icons.refresh,
                    label: 'إعادة ضبط العدّ',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _AzkarMenuAction { focus, completeAll, toggleHide, reset }

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 13)),
      ],
    );
  }
}

/// شريط تقدّم رفيع (سطران) بدل البطاقة الكبيرة — يوفّر مساحة لأول ذكر.
class _AzkarProgressStrip extends ConsumerWidget {
  const _AzkarProgressStrip({
    required this.period,
    required this.category,
    required this.azkarList,
  });
  final AzkarPeriod period;
  final String category;
  final List<Dhikr> azkarList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (azkarList.isEmpty) return const SizedBox.shrink();
    ref.watch(categoryStreakVersionProvider);
    final progress = ref.watch(azkarProgressProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final total = azkarList.length;
    final done = azkarList
        .where((d) => (progress[(period, d.order)] ?? d.count) <= 0)
        .length;
    final ratio = total > 0 ? done / total : 0.0;
    final streak = userPrefs.activeStreakDaysFor(category);
    final allDone = done >= total;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final timeSubtitle = period == AzkarPeriod.morning
        ? 'من الفجر إلى شروق الشمس'
        : 'من بعد العصر إلى منتصف الليل';

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF13362E), Color(0xFF0C241E)]
                : const [Color(0xFF17614F), Color(0xFF0B3D32)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22093529),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.goldSoft.withValues(alpha: 0.3),
                      width: 0.8,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.spa_rounded,
                    size: 14,
                    color: AppColors.goldSoft,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        period == AzkarPeriod.morning
                            ? 'وِرد الصباح'
                            : 'وِرد المساء',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        timeSubtitle,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${toArabicDigits((ratio * 100).round())}٪',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: AppColors.goldSoft,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${toArabicDigits(done)} من ${toArabicDigits(total)}',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: ratio),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 4,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  valueColor: const AlwaysStoppedAnimation(AppColors.goldSoft),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                Icon(
                  Icons.refresh_rounded,
                  size: 11,
                  color: AppColors.goldSoft.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 4),
                Text(
                  allDone
                      ? 'أتممت جميع أذكار هذه الفترة بحمد الله'
                      : 'يُصفَّر تلقائيًا كل يوم · متبقّي ${toArabicDigits(total - done)} أذكار',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),
                const Spacer(),
                if (streak > 0) ...[
                  const Icon(
                    Icons.local_fire_department_rounded,
                    size: 11,
                    color: AppColors.goldSoft,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${toArabicDigits(streak)} يوم',
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.goldSoft,
                    ),
                  ),
                ],
              ],
            ),
            if (allDone)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.goldSoft.withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.goldSoft,
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      period == AzkarPeriod.morning
                          ? 'تمت قراءة أذكار الصباح كاملة اليوم'
                          : 'تمت قراءة أذكار المساء كاملة اليوم',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AzkarGradeFilterBar extends StatelessWidget {
  const _AzkarGradeFilterBar({
    required this.periodList,
    required this.selected,
    required this.onSelect,
  });

  final List<Dhikr> periodList;
  final DhikrHadithGrade selected;
  final ValueChanged<DhikrHadithGrade> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final counts = <DhikrHadithGrade, int>{
      DhikrHadithGrade.all: periodList.length,
      DhikrHadithGrade.sahih: periodList
          .where((d) => gradeForMorningEveningDhikr(d) == DhikrHadithGrade.sahih)
          .length,
      DhikrHadithGrade.hasan: periodList
          .where((d) => gradeForMorningEveningDhikr(d) == DhikrHadithGrade.hasan)
          .length,
      DhikrHadithGrade.weak: periodList
          .where((d) => gradeForMorningEveningDhikr(d) == DhikrHadithGrade.weak)
          .length,
    };

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        children: [
          for (final g in DhikrHadithGrade.values)
            if (g == DhikrHadithGrade.all || (counts[g] ?? 0) > 0)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 7),
                child: ChoiceChip(
                  selected: selected == g,
                  onSelected: (_) => onSelect(g),
                  visualDensity: VisualDensity.compact,
                  selectedColor: g.color,
                  backgroundColor: AppCard.surface(context),
                  side: BorderSide(
                    color: selected == g
                        ? g.color
                        : (isDark ? AppColors.lineDark : AppColors.line),
                  ),
                  label: Text(
                    '${g.label} (${toArabicDigits(counts[g] ?? 0)})',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: selected == g
                          ? Colors.white
                          : (isDark ? Colors.white70 : g.color),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

Color _textStrong(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? AppColors.inkOnDark
    : Theme.of(c).colorScheme.primary;
Color _textSoft(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? AppColors.inkSoftOnDark
    : AppColors.inkSoft;

class _SunnahGuidanceBanner extends StatefulWidget {
  const _SunnahGuidanceBanner({this.initiallyExpanded = false});

  final bool initiallyExpanded;

  @override
  State<_SunnahGuidanceBanner> createState() => _SunnahGuidanceBannerState();
}

class _SunnahGuidanceBannerState extends State<_SunnahGuidanceBanner> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final bg = isDark
        ? primary.withValues(alpha: 0.15)
        : primary.withValues(alpha: 0.06);
    final border = isDark
        ? primary.withValues(alpha: 0.4)
        : primary.withValues(alpha: 0.22);
    final titleColor = isDark ? const Color(0xFF6EE7B7) : primary;
    final textColor = isDark
        ? Colors.white.withValues(alpha: 0.9)
        : AppColors.ink;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: _expanded ? 12 : 8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.spa_outlined, size: 18, color: titleColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _expanded
                            ? 'تيسير ورخصة من السنّة النبوية'
                            : 'رخصة التيسير: اقرأ ما تيسّر لك بيقين',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                    ),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 19,
                      color: titleColor,
                    ),
                  ],
                ),
                if (_expanded) ...[
                  const SizedBox(height: 6),
                  Text(
                    'هذه الأذكار المباركة صحّت عن رسول الله ﷺ في أحوال وأوقات متفرقة، ولم يكن يجمعها كلها في كل يوم تيسيراً ورحمةً بأمته؛ فبإمكانك أن تقرأ ما تيسّر لك منها بيقين وحضور قلب دون مشقة أو حرج، وإن قرأتها كاملة فذلك خير عظيم وأجر مضاعف بإذن الله.',
                    style: TextStyle(fontSize: 12, height: 1.5, color: textColor),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodAzkarList extends ConsumerStatefulWidget {
  const _PeriodAzkarList({required this.period});
  final AzkarPeriod period;

  @override
  ConsumerState<_PeriodAzkarList> createState() => _PeriodAzkarListState();
}

class _PeriodAzkarListState extends ConsumerState<_PeriodAzkarList> {
  /// أوامر ظهرت مكتملة للتوّ — تبقى باهتة مع زر «تراجع» ٥ ثوانٍ.
  final Map<int, Timer> _undoTimers = {};
  final Set<int> _recentlyDone = {};

  /// أوامر انسحبت بسلاسة بعد انتهاء مهلة التراجع.
  final Set<int> _collapsed = {};

  @override
  void initState() {
    super.initState();
    // استئناف جلسة سابقة: المكتمل يبدأ مطويًا بلا مهلة تراجع.
    if (!ref.read(hideCompletedAzkarProvider)) return;
    final progress = ref.read(azkarProgressProvider);
    final all = ref.read(azkarListProvider).value;
    if (all == null) return;
    for (final d in all.where((d) => d.appliesTo(widget.period))) {
      if ((progress[(widget.period, d.order)] ?? d.count) <= 0) {
        _collapsed.add(d.order);
      }
    }
  }

  @override
  void dispose() {
    for (final t in _undoTimers.values) {
      t.cancel();
    }
    super.dispose();
  }

  void _markCompleted(int order) {
    _undoTimers.remove(order)?.cancel();
    if (!ref.read(hideCompletedAzkarProvider)) {
      if (mounted) setState(() => _recentlyDone.remove(order));
      return;
    }
    setState(() {
      _recentlyDone.add(order);
      _collapsed.remove(order);
    });
    _undoTimers[order] = Timer(const Duration(seconds: 5), () {
      _undoTimers.remove(order);
      if (!mounted) return;
      setState(() {
        _recentlyDone.remove(order);
        _collapsed.add(order);
      });
    });
  }

  void _undoCompleted(int order, {bool reset = true}) {
    _undoTimers.remove(order)?.cancel();
    if (reset) {
      ref
          .read(azkarProgressProvider.notifier)
          .resetSingle(widget.period, order);
    }
    if (!mounted) return;
    setState(() {
      _recentlyDone.remove(order);
      _collapsed.remove(order);
    });
  }

  /// عند تبديل «إخفاء المكتمل»: نطوي المكتمل فوراً أو نعيد إظهاره.
  void _syncVisibility() {
    final hide = ref.read(hideCompletedAzkarProvider);
    if (!hide) {
      for (final t in _undoTimers.values) {
        t.cancel();
      }
      _undoTimers.clear();
      if (_recentlyDone.isNotEmpty || _collapsed.isNotEmpty) {
        setState(() {
          _recentlyDone.clear();
          _collapsed.clear();
        });
      }
      return;
    }
    final all = ref.read(azkarListProvider).value;
    if (all == null) return;
    final progress = ref.read(azkarProgressProvider);
    setState(() {
      for (final d in all.where((d) => d.appliesTo(widget.period))) {
        final done = (progress[(widget.period, d.order)] ?? d.count) <= 0;
        if (done && !_recentlyDone.contains(d.order)) {
          _collapsed.add(d.order);
        } else if (!done) {
          _collapsed.remove(d.order);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final period = widget.period;
    final azkarAsync = ref.watch(azkarListProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final loc = ref.watch(locationPrefsProvider);
    final locked = !hasMomentArrivedToday(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
      moment: period == AzkarPeriod.morning
          ? PrayerMoment.fajr
          : PrayerMoment.asr,
    );

    final hideCompleted = ref.watch(hideCompletedAzkarProvider);
    final progress = ref.watch(azkarProgressProvider);

    ref.listen(hideCompletedAzkarProvider, (_, _) => _syncVisibility());
    ref.listen(azkarProgressProvider, (prev, next) {
      if (prev == null) return;
      final all = ref.read(azkarListProvider).value;
      if (all == null) return;
      for (final d in all.where((d) => d.appliesTo(period))) {
        final key = (period, d.order);
        final before = prev[key] ?? d.count;
        final after = next[key] ?? d.count;
        if (before > 0 && after <= 0) {
          _markCompleted(d.order);
        } else if (before <= 0 && after > 0) {
          _undoCompleted(d.order, reset: false);
        }
      }
    });

    return azkarAsync.when(
      loading: () => const LoadingState(label: 'جارٍ تحميل الأذكار…'),
      error: (e, _) => ErrorState(
        title: 'تعذّر تحميل الأذكار',
        subtitle: 'أعد المحاولة بعد لحظات.',
        onRetry: () => ref.invalidate(azkarListProvider),
      ),
      data: (all) {
        final rawList = all.where((d) => d.appliesTo(period)).toList();
        // ترتيب الأذكار: القصيرة والمتوسطة أولاً (< 10)، والأذكار المطوّلة (10 تكرارات فأكثر) في آخر القائمة
        final shortMedium = rawList.where((d) => d.count < 10).toList();
        final longRepetition = rawList.where((d) => d.count >= 10).toList();
        final list = [...shortMedium, ...longRepetition];

        final doneCount = list
            .where((d) => (progress[(period, d.order)] ?? d.count) <= 0)
            .length;
        final allDone = list.isNotEmpty && doneCount == list.length;

        final showCompletedFooter = allDone && hideCompleted;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
          itemCount: 1 + list.length + (showCompletedFooter ? 1 : 0),
          itemBuilder: (context, i) {
            if (i == 0) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: _SunnahGuidanceBanner(),
              );
            }
            if (i == list.length + 1) {
              return _CompletedSessionCard(total: list.length);
            }
            final dhikr = list[i - 1];
            final collapsed = hideCompleted && _collapsed.contains(dhikr.order);
            return AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: collapsed
                  ? const SizedBox(width: double.infinity)
                  : _DhikrCard(
                      key: ValueKey('${period.name}_${dhikr.order}'),
                      dhikr: dhikr,
                      period: period,
                      onSurface: onSurface,
                      locked: locked,
                      recentlyDone: _recentlyDone.contains(dhikr.order),
                      onUndo: () => _undoCompleted(dhikr.order),
                    ),
            );
          },
        );
      },
    );
  }
}

/// ملخص صغير بعد إتمام كل أذكار الفترة.
class _CompletedSessionCard extends StatelessWidget {
  const _CompletedSessionCard({required this.total});
  final int total;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: AppColors.tealDeep,
              size: 24,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'هنيئاً لك! أتممت $total ذكراً',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _textStrong(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'تقبّل الله طاعتك. يمكنك إظهار المكتمل من قائمة الخيارات.',
                  style: TextStyle(fontSize: 10.5, color: _textSoft(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DhikrCard extends ConsumerWidget {
  const _DhikrCard({
    super.key,
    required this.dhikr,
    required this.period,
    required this.onSurface,
    this.locked = false,
    this.recentlyDone = false,
    this.onUndo,
  });
  final Dhikr dhikr;
  final AzkarPeriod period;
  final Color onSurface;
  final bool locked;

  /// أُنجز للتوّ — تبقى البطاقة باهتة مع زر «تراجع» ٥ ثوانٍ قبل الانسحاب.
  final bool recentlyDone;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remaining = ref.watch(
      azkarProgressProvider.select(
        (m) => m[(period, dhikr.order)] ?? dhikr.count,
      ),
    );
    final done = remaining <= 0;
    final notStarted = remaining == dhikr.count;

    final String countLabel = dhikr.count <= 1
        ? 'مرة واحدة'
        : notStarted
        ? '${dhikr.count} مرات'
        : '$remaining من ${dhikr.count} مرة';

    void handleTap() {
      if (locked && !done) return;
      if (remaining <= 1) {
        HapticFeedback.lightImpact();
      }
      ref
          .read(azkarProgressProvider.notifier)
          .tap(period, dhikr.order, dhikr.count);
    }

    void handleComplete() {
      if (locked) return;
      HapticFeedback.lightImpact();
      ref.read(azkarProgressProvider.notifier).complete(period, dhikr.order);
    }

    void openFocus() {
      final all = ref.read(azkarListProvider).value;
      if (all == null) return;
      final list = all.where((d) => d.appliesTo(period)).toList();
      final index = list.indexWhere((d) => d.order == dhikr.order);
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AzkarFocusModeScreen(
            azkar: list,
            period: period,
            initialIndex: index >= 0 ? index : 0,
          ),
        ),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      opacity: recentlyDone || (locked && !done) ? 0.55 : 1.0,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.surfaceDark
              : (!notStarted && !done
                    ? const Color(0xFFFDF8EC)
                    : AppColors.paper),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? AppColors.lineDark
                : (!notStarted && !done
                      ? const Color(0xFFE2CFA2)
                      : AppColors.line),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: handleTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // رأس البطاقة: الترقيم والعنوان وشارة التكرار وزر التركيز
                  Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: AppColors.tealSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          toArabicDigits(dhikr.order),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.green,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'الذكر ${toArabicDigits(dhikr.order)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _textSoft(context),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.center_focus_strong_rounded,
                          size: 17,
                          color: isDark
                              ? AppColors.goldSoft
                              : AppColors.goldDeep,
                        ),
                        tooltip: 'وضع التركيز الكامل',
                        onPressed: openFocus,
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: !notStarted && !done
                              ? AppColors.green
                              : AppColors.goldPale,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          dhikr.count <= 1
                              ? 'مرة واحدة'
                              : notStarted
                              ? '${toArabicDigits(dhikr.count)} مرات'
                              : '${toArabicDigits(remaining)} من ${toArabicDigits(dhikr.count)}',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: !notStarted && !done
                                ? Colors.white
                                : AppColors.goldDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // نص الذكر الشريف
                  DhikrTextFrame(text: dhikr.content, done: done),
                  if (dhikr.fadl != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      dhikr.fadl!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.6),
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),

                  // ذيل البطاقة: المصدر وزر إتمام الذكر
                  Container(
                    padding: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : const Color(0xFFECE3D1),
                          width: 1,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.format_quote_rounded,
                                size: 13,
                                color: onSurface.withValues(alpha: 0.4),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  locked && !done
                                      ? 'لم يحن وقت هذه الفترة بعد'
                                      : (dhikr.source != null
                                            ? dhikr.source!
                                            : countLabel),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: onSurface.withValues(alpha: 0.55),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (locked && !done)
                          Icon(
                            Icons.lock_outline,
                            size: 16,
                            color: onSurface.withValues(alpha: 0.4),
                          )
                        else if (done && recentlyDone)
                          TextButton.icon(
                            onPressed: onUndo,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.tealDeep,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.undo_rounded, size: 15),
                            label: const Text(
                              'تراجع',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!done) ...[
                                InkWell(
                                  onTap: handleComplete,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.teal.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppColors.teal.withValues(
                                          alpha: 0.35,
                                        ),
                                        width: 0.9,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.done_all_rounded,
                                          size: 13,
                                          color: AppColors.teal,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'تمّ',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.teal,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              _CountBadge(
                                done: done,
                                remaining: remaining,
                                total: dhikr.count,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شارة حالة الذكر — ثلاث حالات مطابقة للوحة التصميم المعتمدة: دائرة
/// خضراء بعلامة صح (اكتمل)، حلقة تقدّم ملوّنة بالمتبقّي بمركزها (جارٍ)،
/// أو دائرة بحدّ فارغة (لم يبدأ بعد).
class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.done,
    required this.remaining,
    required this.total,
  });
  final bool done;
  final int remaining;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (done) {
      return Container(
        width: 28,
        height: 28,
        decoration: const BoxDecoration(
          color: AppColors.teal,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.check, size: 15, color: Colors.white),
      );
    }

    final notStarted = remaining == total;
    if (notStarted) {
      return Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: _cardBorder(context).withValues(alpha: 0.9),
            width: 1.6,
          ),
        ),
      );
    }

    final color = themeAccent(context);
    final progress = total > 0
        ? ((total - remaining) / total).clamp(0.0, 1.0)
        : 0.0;
    return SizedBox(
      width: 32,
      height: 32,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 3.5,
              strokeCap: StrokeCap.round,
              backgroundColor: color.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          Text(
            '$remaining',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

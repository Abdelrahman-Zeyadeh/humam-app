import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/user/khatma_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show UserCategories;
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import '../auth/cloud_sync_service.dart';
import '../mushaf/mushaf_screen.dart';
import '../mushaf/mushaf_surah_index_sheet.dart';
import '../notifications/smart_reminder_sync.dart';

Color _textSoft(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? AppColors.inkSoftOnDark
    : AppColors.inkSoft;

/// خطط ختمة: يحدّد المستخدم عدد الأيام أو مقدار القراءة اليومي (بوحدات
/// المصحف التقليدية)، ونقطة بداية اختيارية (لا صفحة ١ إلزامياً). **أكثر
/// من خطة بنفس الوقت** (بطلب صاحب المشروع: توحيد سلوك الختمة مع قسم
/// الحفظ) — راجع توثيق `KhatmaPlan` بـ`user_repository.dart`. تقدّم كل
/// خطة **مستقل تماماً** عن القراءة العامة (`plan.currentPage`، يُحدَّث
/// فقط أثناء "تابع القراءة" لهذه الخطة تحديداً — راجع
/// `MushafScreen.khatmaPracticeMode`).
class KhatmaScreen extends ConsumerWidget {
  const KhatmaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(khatmaVersionProvider); // يجبر إعادة البناء بعد bump()
    final khatmaPrefs = ref.watch(khatmaPrefsProvider);
    final plans = khatmaPrefs.activePlans;
    final userPrefs = ref.watch(userPrefsProvider);
    final suggestedStartPage = userPrefs.lastReadPage ?? 1;

    return Scaffold(
      appBar: GradientAppBar(
        title: 'وِرد الختمة',
        colors: const [AppColors.green, AppColors.greenDeep],
        actions: [
          IconButton(
            tooltip: ref.watch(showHomeKhatmaCardProvider)
                ? 'إخفاء بطاقة الختمة من الواجهة الرئيسية'
                : 'إظهار بطاقة الختمة في الواجهة الرئيسية',
            icon: Icon(
              ref.watch(showHomeKhatmaCardProvider)
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              color: Colors.white,
            ),
            onPressed: () {
              final current = ref.read(showHomeKhatmaCardProvider);
              ref.read(showHomeKhatmaCardProvider.notifier).toggle();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    current
                        ? 'تم إخفاء بطاقة الختمة من الواجهة الرئيسية'
                        : 'تم إظهار بطاقة الختمة في الواجهة الرئيسية',
                  ),
                  duration: const Duration(seconds: 1),
                ),
              );
            },
          ),
        ],
        titleWidget: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'وِرد الختمة',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            if (plans.isNotEmpty)
              Text(
                'الخطة الحالية · ${toArabicDigits(plans.first.targetDays)} يومًا',
                style: const TextStyle(
                  color: AppColors.goldSoft,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
      body: IslamicPatternBackground(
        child: plans.isEmpty
            ? _StartPlanView(
                initialStartPage: suggestedStartPage,
                onStart: (days, startPage) =>
                    _start(context, ref, days, startPage),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
                  for (final plan in plans) ...[
                    _ActivePlanView(
                      plan: plan,
                      streakDays: userPrefs.streakDays,
                      onCancel: () => _confirmCancel(context, ref, plan),
                      onStartCompensation: (pagesPerDay) =>
                          _startCompensation(context, ref, plan.id, pagesPerDay),
                      onCancelCompensation: () =>
                          _cancelCompensation(context, ref, plan.id),
                    ),
                    const SizedBox(height: 16),
                  ],
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('خطة ختمة جديدة'),
                    onPressed: () =>
                        _startNewPlanSheet(context, ref, suggestedStartPage),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _start(
    BuildContext context,
    WidgetRef ref,
    int days,
    int startPage,
  ) async {
    await ref.read(khatmaPrefsProvider).start(days, startPage: startPage);
    ref.read(khatmaVersionProvider.notifier).bump();
  }

  Future<void> _startNewPlanSheet(
    BuildContext context,
    WidgetRef ref,
    int suggestedStartPage,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: _StartPlanView(
            initialStartPage: suggestedStartPage,
            onStart: (days, startPage) async {
              await _start(context, ref, days, startPage);
              if (sheetContext.mounted) Navigator.of(sheetContext).pop();
            },
          ),
        ),
      ),
    );
  }

  Future<void> _confirmCancel(
    BuildContext context,
    WidgetRef ref,
    KhatmaPlan plan,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'إلغاء خطة الختمة؟',
      message: 'لن يمكن التراجع عن هذا — يمكنك بدء خطة جديدة لاحقاً.',
      confirmLabel: 'إلغاء الخطة',
      cancelLabel: 'تراجع',
      isDestructive: true,
      icon: Icons.bookmark_remove_rounded,
    );
    if (confirmed != true) return;
    await ref.read(khatmaPrefsProvider).cancel(plan.id);
    ref.read(khatmaVersionProvider.notifier).bump();
    ref.read(cloudSyncControllerProvider.notifier).scheduleDebouncedSync();
  }

  Future<void> _startCompensation(
    BuildContext context,
    WidgetRef ref,
    int planId,
    int pagesPerDay,
  ) async {
    await ref
        .read(khatmaPrefsProvider)
        .startCompensation(planId, pagesPerDay);
    ref.read(khatmaVersionProvider.notifier).bump();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم تفعيل خطة التعويض: ${toArabicDigits(pagesPerDay)} صفحات يوميًا',
        ),
      ),
    );
  }

  Future<void> _cancelCompensation(
    BuildContext context,
    WidgetRef ref,
    int planId,
  ) async {
    await ref.read(khatmaPrefsProvider).cancelCompensation(planId);
    ref.read(khatmaVersionProvider.notifier).bump();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم إلغاء التعويض — عدنا للجدول الأصلي')),
    );
  }
}

/// طريقتا تحديد خطة الختمة: كم يوم، أو مقدار القراءة اليومي بوحدات المصحف
/// التقليدية — بطلب صاحب المشروع: "شيل كم اية ومقدار القراءة خليه مثلا
/// حزب وربع نص حزب جزء ثلاثة اجزاء وبتحكيله كم صفحة"، ثم "مقدار القراءة
/// مش هيك ثابت خليه اتحكم فيه ازيد وانقص زي عداد" (شرائح ثابتة أولاً، ثم
/// طُلب عدّاد +/- بدلها).
enum _PlanMode { days, unit }

/// وحدة القياس الذرّية "ربع حزب" (٦٠٤ ÷ ٢٤٠) — العدّاد يتحرّك بخطوات
/// ربع-حزب، و[_quarterHizbLabel] يترجم أي عدد أرباع لنص عربي مفهوم
/// (حزب/أحزاب + كسر متبقٍّ). ٢٤٠ ربعاً = المصحف كاملاً كحد أقصى منطقي.
const double _kQuarterHizbPages = 604 / 240;
const int _kMaxQuarters = 240;

const Map<int, String> _kFractionLabel = {1: 'ربع', 2: 'نصف', 3: 'ثلاثة أرباع'};

/// نص العدد الحالي من الأرباع — مثلاً ٤ → "حزب"، ٦ → "حزب ونصف"،
/// ٣ → "ثلاثة أرباع حزب"، **وبطلب صاحب المشروع "احكي كم الجزء... بس يصير
/// حزبان يوضح انه جزء"**: أي مضاعف لـ٨ أرباع (= حزبان = جزء كامل) يُعرَض
/// بوحدة "جزء" مباشرة بدل "حزبان"/"٤ أحزاب" — ٨ → "جزء"، ١٦ → "جزءان"،
/// ٢٤ → "٣ أجزاء". غير مضاعفات ٨ (حزب أو ٣ أحزاب مثلاً) تبقى بوحدة الحزب.
String _quarterHizbLabel(int quarters) {
  if (quarters % 8 == 0) {
    final juz = quarters ~/ 8;
    return switch (juz) {
      1 => 'جزء',
      2 => 'جزءان',
      _ => '${toArabicDigits(juz)} أجزاء',
    };
  }
  final hizb = quarters ~/ 4;
  final rest = quarters % 4;
  if (hizb == 0) return '${_kFractionLabel[rest]} حزب';
  final hizbPart = switch (hizb) {
    1 => 'حزب',
    2 => 'حزبان',
    _ => '${toArabicDigits(hizb)} أحزاب',
  };
  return rest == 0 ? hizbPart : '$hizbPart و${_kFractionLabel[rest]}';
}

class _StartPlanView extends StatefulWidget {
  const _StartPlanView({required this.initialStartPage, required this.onStart});
  final int initialStartPage;

  /// `(days, startPage)`.
  final void Function(int days, int startPage) onStart;

  @override
  State<_StartPlanView> createState() => _StartPlanViewState();
}

class _StartPlanViewState extends State<_StartPlanView> {
  _PlanMode _mode = _PlanMode.days;
  int _days = 30;
  int _quarters = 4; // افتراضي: حزب واحد يومياً
  late int _startPage = widget.initialStartPage;

  /// عدد الصفحات المتبقّية للختمة من نقطة البداية المختارة — ٦٠٤ لو بدأت
  /// من الصفحة ١.
  int get _totalPagesToRead => 604 - _startPage + 1;

  double get _unitPages => _quarters * _kQuarterHizbPages;

  int get _computedDays => switch (_mode) {
    _PlanMode.days => _days,
    _PlanMode.unit => (_totalPagesToRead / _unitPages).ceil().clamp(1, 604),
  };

  Future<void> _pickStartPage() async {
    final page = await MushafSurahIndexSheet.show(
      context,
      currentPage: _startPage,
    );
    if (page != null && mounted) setState(() => _startPage = page);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: HumamOrnamentCard(
          radius: 22,
          rosetteSize: 112,
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // حلقة بداية الختمة
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.72),
                    width: 4,
                  ),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'صفحة',
                      style: TextStyle(
                        fontSize: 11,
                        color: _textSoft(context),
                      ),
                    ),
                    Text(
                      toArabicDigits(_startPage),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'خطة الختمة',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const GoldHairlineDivider(horizontalPadding: 16, opacity: 0.3),
              const SizedBox(height: 14),
              // نقطة البداية — مقترحة تلقائياً من آخر صفحة مقروءة فعلياً،
              // قابلة للتغيير من فهرس المصحف مباشرة. بطلب صاحب المشروع "ضيف
              // اقتراح مكان بداية الختمة".
              OutlinedButton.icon(
                icon: const Icon(Icons.bookmark_border, size: 18),
                label: Text(
                  _startPage == widget.initialStartPage
                      ? 'نقطة البداية: صفحة ${toArabicDigits(_startPage)} (من حيث توقّفت)'
                      : 'نقطة البداية: صفحة ${toArabicDigits(_startPage)}',
                ),
                onPressed: _pickStartPage,
              ),
              const SizedBox(height: 20),
              SegmentedButton<_PlanMode>(
                segments: const [
                  ButtonSegment(value: _PlanMode.days, label: Text('كم يوم')),
                  ButtonSegment(
                    value: _PlanMode.unit,
                    label: Text('مقدار القراءة'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
                showSelectedIcon: false,
              ),
              const SizedBox(height: 20),
              switch (_mode) {
                _PlanMode.days => _PresetStepper(
                  presets: const [7, 14, 30, 60],
                  presetSuffix: 'يوم',
                  value: _days,
                  min: 1,
                  max: 604,
                  onChanged: (v) => setState(() => _days = v),
                  summary:
                      'الورد اليومي: ${toArabicDigits((_totalPagesToRead / _days).ceil())} صفحة تقريباً',
                ),
                // بلا شرائح جاهزة هون — بطلب صاحب المشروع "مقدار القراءة...
                // شيل الثوابت خليه عداد": عدّاد +/- بحت لمقدار القراءة (خلافاً
                // لوضع "كم يوم" الذي أبقى شرائحه، لم يُشتكَ منها).
                _PlanMode.unit => _PresetStepper(
                  presets: const [],
                  value: _quarters,
                  min: 1,
                  max: _kMaxQuarters,
                  onChanged: (v) => setState(() => _quarters = v),
                  labelBuilder: _quarterHizbLabel,
                  summary:
                      'كل يوم ~${toArabicDigits(_unitPages.toStringAsFixed(1))} صفحة — ختمة كل ~${toArabicDigits(_computedDays)} يوماً',
                ),
              },
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => widget.onStart(_computedDays, _startPage),
                  child: const Text('ابدأ الختمة'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شرائح جاهزة (`presets`) + خطوة يدوية دقيقة (+/-) لقيمة رقمية واحدة —
/// بطلب صاحب المشروع "مقدار القراءة مش هيك ثابت خليه اتحكم فيه ازيد
/// وانقص زي عداد" (كانت شرائح ثابتة بلا +/- بوضع "مقدار القراءة"، صار
/// [_PresetStepper] هذا مستخدَماً بكلا الوضعين الآن). [labelBuilder]
/// اختياري لتنسيق نص غير خطي (مثلاً "حزب ونصف" بدل رقم خام) — لو غاب
/// يُستخدَم `'$value $presetSuffix'` العادي.
class _PresetStepper extends StatelessWidget {
  const _PresetStepper({
    required this.presets,
    this.presetSuffix = '',
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.summary,
    this.labelBuilder,
  });
  final List<int> presets;
  final String presetSuffix;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final String summary;
  final String Function(int)? labelBuilder;

  String _label(int v) => labelBuilder?.call(v) ?? '${toArabicDigits(v)} $presetSuffix';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // بلا شرائح إطلاقاً لو `presets` فارغة — عدّاد +/- بحت (راجع توثيق
        // موقع الاستدعاء بوضع "مقدار القراءة").
        if (presets.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: presets.map((p) {
              return ChoiceChip(
                label: Text(_label(p)),
                selected: value == p,
                onSelected: (_) => onChanged(p),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'إنقاص',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: value > min ? () => onChanged(value - 1) : null,
            ),
            SizedBox(
              width: 110,
              child: Text(
                _label(value),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: 'زيادة',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: value < max ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          summary,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.inkSoft, fontSize: 13),
        ),
      ],
    );
  }
}

class _ActivePlanView extends StatelessWidget {
  const _ActivePlanView({
    required this.plan,
    required this.streakDays,
    required this.onCancel,
    required this.onStartCompensation,
    required this.onCancelCompensation,
  });
  final KhatmaPlan plan;
  final int streakDays;
  final VoidCallback onCancel;
  final Future<void> Function(int pagesPerDay) onStartCompensation;
  final Future<void> Function() onCancelCompensation;

  @override
  Widget build(BuildContext context) {
    // مقارنة **القراءة الفعلية** بالجدول (لا `currentPage` الذي قد يتقدّم
    // بـ«انتقال فقط») — راجع `KhatmaPlan.pagesRead`. أثناء التعويض نعتمد
    // على وتيرة التعويض نفسها بدل جدول `targetDays` الأصلي.
    final expectedYesterdayPages = plan.pagesByEndOfDay(plan.daysElapsed - 1);
    final behind =
        !plan.isCompensating && plan.pagesRead < expectedYesterdayPages;
    final portionStart = plan.resumePage;
    final portionEnd = plan.activePortionEndPage;
    final isNextPortion = plan.isTodayDone && !plan.isCompleted;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final heroColors = isDark
        ? const [Color(0xFF194B40), Color(0xFF11352D)]
        : const [Color(0xFF12705B), Color(0xFF0C5646)];
    final heroBorderColor = isDark
        ? AppColors.goldOnDark.withValues(alpha: 0.36)
        : const Color(0xFF1F8C72);
    final heroGold = isDark ? AppColors.goldOnDark : const Color(0xFFF6DF9E);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------- Hero Card (Compact v2 Emerald with Light/Dark contrast) ----------
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: heroColors,
            ),
            border: Border.all(color: heroBorderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.35)
                    : const Color(0x2E093529),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'الختمة الحالية',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: heroGold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: heroGold.withValues(alpha: 0.4),
                        width: 0.9,
                      ),
                    ),
                    child: Text(
                      'اليوم ${toArabicDigits(plan.daysElapsed)} من ${toArabicDigits(plan.targetDays)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              toArabicDigits(plan.displayPage),
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'من ٦٠٤',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.85),
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _showEditPageDialog(context, plan),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(
                                  Icons.edit_outlined,
                                  size: 16,
                                  color: heroGold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          plan.isCompleted
                              ? 'أكملت الختمة بحمد الله'
                              : 'آخر ما قرأت: صفحة ${toArabicDigits(plan.resumePage)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.86),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: plan.progress.clamp(0.0, 1.0),
                          strokeWidth: 5,
                          strokeCap: StrokeCap.round,
                          backgroundColor: Colors.white.withValues(alpha: 0.16),
                          valueColor: AlwaysStoppedAnimation(heroGold),
                        ),
                        Text(
                          '${toArabicDigits((plan.progress * 100).round())}٪',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: heroGold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.16),
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    _HeroStat(
                      value: toArabicDigits(plan.pagesRead),
                      label: 'صفحة قرأتها',
                    ),
                    Container(
                      width: 1,
                      height: 22,
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    _HeroStat(
                      value: toArabicDigits(plan.remainingPages),
                      label: 'صفحة متبقية',
                    ),
                    Container(
                      width: 1,
                      height: 22,
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    _HeroStat(
                      value: toArabicDigits(
                        (plan.targetDays - plan.daysElapsed).clamp(0, 604),
                      ),
                      label: 'يومًا متبقيًا',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // ---------- Gentle Compensation ----------
        if (plan.isCompensating) ...[
          const SizedBox(height: 10),
          _CompensationStatusCard(
            plan: plan,
            onCancel: onCancelCompensation,
          ),
        ] else if (behind && !plan.isCompleted) ...[
          const SizedBox(height: 10),
          _CompensationPromptCard(
            plan: plan,
            onStart: onStartCompensation,
          ),
        ],

        // ---------- Weekly Momentum Chart ----------
        const SizedBox(height: 10),
        _WeeklyChart(plan: plan, streakDays: streakDays),

        // ---------- Today's Wird Card ----------
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.tealSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.menu_book_rounded,
                      size: 19,
                      color: AppColors.green,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ورد اليوم · ${toArabicDigits(plan.readToday)} من ${toArabicDigits(plan.todayTarget)} صفحة',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'تبدأ من صفحة ${toArabicDigits(portionStart)}',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: _textSoft(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DailyProgressBar(plan: plan),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: plan.isCompleted
                          ? 'مراجعة الختمة'
                          : 'ورد هذه الجلسة: من صفحة ${toArabicDigits(portionStart)} إلى صفحة ${toArabicDigits(portionEnd)}',
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => MushafScreen(
                              initialPage: portionStart,
                              khatmaPracticeMode: true,
                              khatmaPlanId: plan.id,
                              wirdTargetPage: plan.isCompleted ? null : portionEnd,
                            ),
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isNextPortion ? 'التالي' : 'تابع القراءة',
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _MarkDoneButton(plan: plan),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: () {
                      final pct = (plan.progress * 100).round();
                      final text = plan.isCompleted
                          ? 'أتممت بحمد الله وفضله ختمة القرآن الكريم كاملة عبر تطبيق هُمَام.'
                          : 'أقرأ في ختمة القرآن الكريم عبر تطبيق هُمَام:\n'
                              'أنجزت ${toArabicDigits(pct)}٪ (صفحة ${toArabicDigits(plan.displayPage)} من ٦٠٤)\n'
                              'سلسلة الانتظام: ${toArabicDigits(streakDays)} يوم\n'
                              'رزقنا الله وإياكم تلاوته وتدبره والعمل به.';
                      SharePlus.instance.share(ShareParams(text: text));
                    },
                    icon: const Icon(Icons.share_outlined),
                    tooltip: 'مشاركة تقدّم الختمة',
                    color: themeAccent(context),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: onCancel,
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'إلغاء الخطة',
                    color: _textSoft(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showEditPageDialog(BuildContext context, KhatmaPlan plan) async {
    final controller = TextEditingController(text: '${plan.displayPage}');
    await showDialog<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (dialogCtx, ref, _) => AppConfirmationDialog(
          title: 'تعديل صفحة الختمة',
          icon: Icons.edit_note_rounded,
          confirmLabel: 'حفظ',
          cancelLabel: 'إلغاء',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'أدخل رقم الصفحة التي وصلت إليها في قراءتك (١ - ٦٠٤):',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  labelText: 'رقم الصفحة',
                  suffixText: '/ ٦٠٤',
                ),
              ),
            ],
          ),
          onConfirm: () async {
            final page = int.tryParse(controller.text.trim());
            if (page == null || page < 1 || page > 604) return;
            Navigator.of(dialogCtx).pop();
            await ref
                .read(khatmaPrefsProvider)
                .markProgress(plan.id, page);
            ref.read(khatmaVersionProvider.notifier).bump();
          },
          onCancel: () => Navigator.of(dialogCtx).pop(),
        ),
      ),
    );
    controller.dispose();
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeeklyChart extends StatelessWidget {
  const _WeeklyChart({required this.plan, required this.streakDays});
  final KhatmaPlan plan;
  final int streakDays;

  static const _days = ['سبت', 'أحد', 'اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة'];

  int get _todayIndex => switch (DateTime.now().weekday) {
        DateTime.saturday => 0,
        DateTime.sunday => 1,
        DateTime.monday => 2,
        DateTime.tuesday => 3,
        DateTime.wednesday => 4,
        DateTime.thursday => 5,
        DateTime.friday => 6,
        _ => 0,
      };

  @override
  Widget build(BuildContext context) {
    final todayIdx = _todayIndex;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.bar_chart_rounded,
                size: 16,
                color: AppColors.goldDeep,
              ),
              const SizedBox(width: 6),
              const Text(
                'هذا الأسبوع',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  '${toArabicDigits(streakDays)} يوم',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.goldSoft : AppColors.goldDeep,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 92,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 7; i++) ...[
                  Expanded(
                    child: _DayBarCol(
                      dayName: _days[i],
                      isToday: i == todayIdx,
                      isDone: i == todayIdx &&
                          plan.readToday >= plan.todayTarget &&
                          plan.todayTarget > 0,
                      valueText: i == todayIdx
                          ? (plan.readToday > 0
                                ? toArabicDigits(plan.readToday)
                                : '—')
                          : '—',
                      ratio: i == todayIdx
                          ? (plan.todayTarget > 0
                                ? (plan.readToday / plan.todayTarget)
                                      .clamp(0.15, 1.0)
                                : 0.15)
                          : 0.15,
                    ),
                  ),
                  if (i < 6) const SizedBox(width: 4),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayBarCol extends StatelessWidget {
  const _DayBarCol({
    required this.dayName,
    required this.isToday,
    required this.isDone,
    required this.valueText,
    required this.ratio,
  });

  final String dayName;
  final bool isToday;
  final bool isDone;
  final String valueText;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final barHeight = (42 * ratio).clamp(8.0, 42.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final barColor = isToday
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE0C17C), Color(0xFFC9A24B)],
          )
        : isDone
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF2B856C), Color(0xFF135B4C)],
              )
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [Colors.white12, Colors.white10]
                    : [const Color(0xFFE8E2D2), const Color(0xFFDDD6C5)],
              );

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          height: 18,
          child: Center(
            child: Text(
              valueText,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.0,
                fontWeight: FontWeight.w800,
                color: isToday
                    ? (isDark ? AppColors.goldOnDark : AppColors.goldDeep)
                    : isDone
                        ? (isDark ? AppColors.greenOnDark : AppColors.green)
                        : (isDark ? AppColors.inkSoftOnDark : AppColors.inkFaint),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: barHeight,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: barColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 18,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isToday ? 'اليوم' : dayName,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.0,
                  fontWeight: isToday ? FontWeight.w900 : FontWeight.w700,
                  color: isToday
                      ? (isDark ? AppColors.goldOnDark : AppColors.goldDeep)
                      : (isDark ? AppColors.inkSoftOnDark : AppColors.inkFaint),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// بطاقة تنبيه عند التأخّر عن الجدول — مدخل خطة التعويض اللطيف.
class _CompensationPromptCard extends StatelessWidget {
  const _CompensationPromptCard({required this.plan, required this.onStart});

  final KhatmaPlan plan;
  final Future<void> Function(int pagesPerDay) onStart;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Future<void> openSheet() async {
      final pages = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _CompensationSheet(plan: plan),
      );
      if (pages != null) await onStart(pages);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF262013) : const Color(0xFFFBF1DC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF4A3C1C) : const Color(0xFFE9D6AB),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14A9822F),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: isDark ? 0.1 : 0.7),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.refresh_rounded,
              size: 18,
              color: AppColors.goldDeep,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Flexible(
                      child: Text(
                        'إعادة توزيع الورد',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.goldDeep,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.goldDeep.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'تعويض لطيف',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldDeep,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'نوزّع ${toArabicDigits(plan.remainingPages)} صفحة على الأيام الباقية، '
                  'بلا يوم صعب وبلا مشقة.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: isDark ? AppColors.goldPale : const Color(0xFF7F6525),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: openSheet,
                      icon: const Icon(Icons.check, size: 14),
                      label: const Text('تعويض'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        minimumSize: Size.zero,
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// حالة خطة التعويض النشطة — الوتيرة وتاريخ الانتهاء الجديد وزر الإلغاء.
class _CompensationStatusCard extends StatelessWidget {
  const _CompensationStatusCard({required this.plan, required this.onCancel});

  final KhatmaPlan plan;
  final Future<void> Function() onCancel;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.tealSoft.withValues(alpha: isDark ? 0.15 : 0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.green.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppColors.green.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.speed_rounded,
              size: 18,
              color: AppColors.green,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'خطة التعويض نشطة — ${toArabicDigits(plan.compensationPagesPerDay)} صفحات يوميًا',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: AppColors.green,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'المتبقّي ${toArabicDigits(plan.remainingPages)} صفحة · '
                  'الانتهاء ${_formatDate(plan.expectedEndDate)}',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(
              foregroundColor: onSurface.withValues(alpha: 0.6),
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('إلغاء', style: TextStyle(fontSize: 11.5)),
          ),
        ],
      ),
    );
  }
}

/// اختيار وتيرة التعويض مع معاينة فورية للمدة وتاريخ الانتهاء الجديد.
class _CompensationSheet extends StatefulWidget {
  const _CompensationSheet({required this.plan});

  final KhatmaPlan plan;

  @override
  State<_CompensationSheet> createState() => _CompensationSheetState();
}

class _CompensationSheetState extends State<_CompensationSheet> {
  int _pages = 4;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final remaining = widget.plan.remainingPages;
    final days = remaining <= 0 ? 0 : (remaining / _pages).ceil();
    final end = DateTime.now().add(
      Duration(days: days > 0 ? days - 1 : 0),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(
                    Icons.speed_rounded,
                    size: 20,
                    color: AppColors.tealDeep,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'خطة تعويض',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              Text(
                'المتبقّي ${toArabicDigits(remaining.clamp(0, 604))} صفحة. اختر وتيرة يومية '
                'واقعية، وسنعيد حساب تاريخ انتهاء الختمة من اليوم.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 14),
              // خطة مقترحة لأسرع إنجاز واقعي
              Builder(
                builder: (_) {
                  final suggestedFast = (remaining / 10).ceil().clamp(2, 30);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                      label: Text(
                        'خطة مقترحة لأسرع إنجاز: ${toArabicDigits(suggestedFast)} صفحات يومياً',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      onPressed: () => setState(() => _pages = suggestedFast),
                    ),
                  );
                },
              ),
              // عدّاد يدوي مرن + اختيارات سريعة
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : AppColors.cream,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.38),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: _pages > 1
                          ? () => setState(() => _pages--)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                      color: themeAccent(context),
                    ),
                    Column(
                      children: [
                        Text(
                          '${toArabicDigits(_pages)} صفحات في اليوم',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'اختر العدد الذي يناسب وقتك',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: _pages < remaining.clamp(1, 60)
                          ? () => setState(() => _pages++)
                          : null,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      color: themeAccent(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final pages in const [2, 4, 6, 8, 10]) ...[
                    Expanded(
                      child: _PagesPerDayOption(
                        pages: pages,
                        selected: _pages == pages,
                        onTap: () => setState(() => _pages = pages),
                      ),
                    ),
                    if (pages != 10) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : const Color(0xFFF7F8FA),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? AppColors.lineDark : AppColors.line,
                  ),
                ),
                child: Column(
                  children: [
                    _SummaryLine(
                      label: 'المتبقّي',
                      value: '${toArabicDigits(remaining)} صفحة',
                    ),
                    const SizedBox(height: 7),
                    _SummaryLine(
                      label: 'المدة المتوقّعة',
                      value: days <= 0 ? '—' : '${toArabicDigits(days)} يوم',
                    ),
                    const SizedBox(height: 7),
                    _SummaryLine(
                      label: 'تاريخ الانتهاء الجديد',
                      value: days <= 0 ? '—' : _formatDate(end),
                      highlight: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: remaining <= 0
                    ? null
                    : () => Navigator.of(context).pop(_pages),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: const Text('ابدأ خطة التعويض'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'يبدأ التعويض من اليوم، ولا يغيّر الصفحات المسجَّلة سابقًا. '
                'يمكنك إلغاؤه والعودة للجدول الأصلي في أي وقت.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.5,
                  color: onSurface.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PagesPerDayOption extends StatelessWidget {
  const _PagesPerDayOption({
    required this.pages,
    required this.selected,
    required this.onTap,
  });

  final int pages;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.tealDeep.withValues(alpha: isDark ? 0.18 : 0.09)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.tealDeep
                : (isDark ? AppColors.lineDark : AppColors.line),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              toArabicDigits(pages),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: selected
                    ? AppColors.tealDeep
                    : onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 1),
            Text(
              'صفحات / يوم',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: selected
                    ? AppColors.tealDeep
                    : onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: highlight
                  ? AppColors.tealDeep
                  : onSurface.withValues(alpha: 0.85),
            ),
          ),
        ),
      ],
    );
  }
}

String _formatDate(DateTime d) => toArabicDigits('${d.year}/${d.month}/${d.day}');

// ---------------------------------------------------------------------------
// شريط التقدم اليومي
// ---------------------------------------------------------------------------

/// يحسب كم صفحة قرأ المستخدم اليوم لهذه الخطة (الفرق بين `currentPage`
/// وما يجب أن تكون عليه في نهاية أمس) ويرسم شريطاً يوضّح التقدم نحو الورد
/// اليومي الكامل وكم صفحة باقية.
class _DailyProgressBar extends StatelessWidget {
  const _DailyProgressBar({required this.plan});
  final KhatmaPlan plan;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final int todayTarget = plan.todayTarget;
    final int readToday = plan.readToday;
    final bool done = plan.isTodayDone;
    final int remainingToday = plan.remainingToday;
    final double ratio = plan.isCompleted || todayTarget <= 0
        ? 1.0
        : (readToday / todayTarget).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              done ? Icons.check_circle_rounded : Icons.today_outlined,
              size: 14,
              color: done ? AppColors.tealDeep : _textSoft(context),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                plan.isCompleted
                    ? 'أكملت الختمة بحمد الله'
                    : done
                    ? 'أتممت ورد اليوم بحمد الله'
                    : 'ورد اليوم: ${toArabicDigits(readToday)} من ${toArabicDigits(todayTarget)} صفحة (متبقٍّ ${toArabicDigits(remainingToday)})',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: done
                      ? AppColors.tealDeep
                      : onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
            Text(
              '${toArabicDigits((ratio * 100).round())}٪',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 7,
            backgroundColor: accent.withValues(alpha: 0.12),
            valueColor: AlwaysStoppedAnimation(
              done ? AppColors.tealDeep : accent,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// زر "تمت القراءة"
// ---------------------------------------------------------------------------

/// زر إجراء يُتيح تسجيل ورد اليوم يدوياً بدون فتح المصحف (إذا قرأ من مصحف ورقي أو مكان آخر).
class _MarkDoneButton extends ConsumerWidget {
  const _MarkDoneButton({required this.plan});
  final KhatmaPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool done = plan.isTodayDone;

    return Tooltip(
      message: done ? 'أتممت ورد اليوم' : 'تمت القراءة من مصحف آخر',
      child: OutlinedButton.icon(
        icon: Icon(
          done ? Icons.check_circle_rounded : Icons.done_all_rounded,
          size: 16,
          color: done ? AppColors.tealDeep : null,
        ),
        label: Text(
          done ? 'مكتمل' : 'تمت القراءة',
          style: TextStyle(
            fontSize: 12,
            color: done ? AppColors.tealDeep : null,
          ),
        ),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          minimumSize: const Size(0, 36),
          side: done
              ? const BorderSide(color: AppColors.tealDeep, width: 1.3)
              : null,
        ),
        onPressed: done
            ? null
            : () async {
                // نُسجّل **بقدر ورد اليوم المتبقّي فقط** من آخر موضع فعلي —
                // لا قفزة إلى `expectedPageByNow` (كانت تحتسب مئات الصفحات
                // كقراءة عند التأخّر). المصحف الورقي يعني قراءة ورد اليوم،
                // لا «إكمال كل المتأخّر».
                final pagesToLog = plan.remainingToday > 0
                    ? plan.remainingToday
                    : plan.todayTarget;
                final logged = pagesToLog <= 0
                    ? 0
                    : await ref
                          .read(khatmaPrefsProvider)
                          .markPortionRead(
                            plan.id,
                            fromPage: plan.resumePage,
                            pagesToRead: pagesToLog,
                          );
                if (logged > 0) {
                  // تحديث سلسلة القراءة اليومية وسلسلة الورد أيضاً
                  await ref.read(userPrefsProvider).bumpStreakIfNewDay();
                  await ref
                      .read(userPrefsProvider)
                      .bumpCategoryStreakIfNewDay(UserCategories.dailyWird);
                  await syncDailyWirdReminder(ref.read(userPrefsProvider));
                }
                ref.read(khatmaVersionProvider.notifier).bump();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        logged > 0
                            ? 'بارك الله فيك، تم احتساب ${toArabicDigits(logged)} صفحة من ورد اليوم'
                            : 'لم تُسجَّل صفحات جديدة — ورد اليوم مسجَّل مسبقاً',
                      ),
                      duration: const Duration(seconds: 3),
                    ),
                  );
                }
              },
      ),
    );
  }
}

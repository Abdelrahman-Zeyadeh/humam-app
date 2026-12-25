import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/hadith/hadith_database.dart' show Hadith;
import '../../../core/data/hadith/hadith_providers.dart';
import '../../../core/data/hadith/hadith_repository.dart' show hadithMatnOnly;
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/data/user/hifz_prefs.dart';
import '../../../core/data/user/user_repository.dart' show HifzPlan, UserCategories;
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../auth/cloud_sync_service.dart';
import '../../azkar/streak_status_row.dart';
import '../../mushaf/mushaf_screen.dart';
import '../../mushaf/mushaf_settings.dart' show hifzPickerProvider;
import '../../notifications/adhan_notification_service.dart';
import '../../notifications/reminder_messages.dart' show hifzReminderMessages;
import '../clean_tasmee_screen.dart';
import '../hifz_mushaf_screen.dart';
import '../hifz_range_picker_sheet.dart';
import '../hifz_review_screen.dart';
import '../hifz_schedule_store.dart';
import '../hifz_spaced_repetition.dart';
import 'hifz_schedule_setup_sheet.dart';

final _hifzScheduleMetaProvider =
    FutureProvider.family<HifzPlanScheduleMeta?, int>((ref, planId) {
  ref.watch(hifzVersionProvider);
  return HifzScheduleStore.load(planId);
});

Color _textSoft(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? AppColors.inkSoftOnDark
    : AppColors.inkSoft;

const _kHifzVirtueHadiths = [
  (
    bookId: 1,
    number: 4937,
    narrator: 'عَنْ عَائِشَةَ رضي الله عنها، عَنِ النَّبِيِّ ﷺ قَالَ',
    source: 'رواه البخاري (٤٩٣٧)',
  ),
  (
    bookId: 1,
    number: 5033,
    narrator: 'عَنْ أَبِي مُوسَى رضي الله عنه، عَنِ النَّبِيِّ ﷺ قَالَ',
    source: 'رواه البخاري (٥٠٣٣)',
  ),
  (
    bookId: 2,
    number: 1844,
    narrator: 'عَنْ أَبِي مُوسَى رضي الله عنه، عَنِ النَّبِيِّ ﷺ قَالَ',
    source: 'رواه مسلم (١٨٤٤)',
  ),
];

String _cleanHadithQuoteForDisplay(String raw) {
  return hadithMatnOnly(raw)
      .replaceAll(RegExp(r'[\u200E\u200F\u202A-\u202E\u2066-\u2069]'), '')
      .replaceAll('"', '')
      .replaceFirst(RegExp(r'\s*وَلَفْظُ الْحَدِيثِ.*$'), '')
      .replaceFirst(RegExp(r'^\s*\.\s*'), '')
      .replaceFirst(RegExp(r'\s*\.\s*$'), '')
      .trim();
}

final _hifzVirtueHadithProvider =
    FutureProvider<({Hadith? hadith, String narrator, String source})>((
      ref,
    ) async {
      final dayOfYear = DateTime.now()
          .difference(DateTime(DateTime.now().year))
          .inDays;
      final pick = _kHifzVirtueHadiths[dayOfYear % _kHifzVirtueHadiths.length];
      final hadith = await ref
          .watch(hadithRepositoryProvider)
          .hadithByBookAndNumber(pick.bookId, pick.number);
      return (hadith: hadith, narrator: pick.narrator, source: pick.source);
    });

final _hifzRangeLabelProvider =
    FutureProvider.family<String, (int from, int to)>((ref, range) async {
      final quran = ref.watch(quranRepositoryProvider);
      final fromAyah = await quran.ayahById(range.$1);
      final toAyah = await quran.ayahById(range.$2);
      final surah = await quran.surahById(fromAyah.surah);
      return '${surah.nameAr} — من آية ${fromAyah.ayah} إلى آية ${toAyah.ayah}';
    });

final _dueReviewCountProvider = FutureProvider.family<int, int>((ref, planId) {
  ref.watch(hifzVersionProvider);
  return ref.read(hifzPrefsProvider).dueReviewCount(planId);
});

enum _StartChoice { surah, mushaf }

/// ودجت النظرة العامة وخطط الحفظ الموحدة
class HifzPlansOverview extends ConsumerWidget {
  const HifzPlansOverview({super.key, this.onNavigateTab});

  final void Function(int tabIndex)? onNavigateTab;

  void _showReminderSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppCard.border(ctx),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const _ReminderSection(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(hifzVersionProvider);
    final hifzPrefs = ref.watch(hifzPrefsProvider);
    final plans = hifzPrefs.plans;
    final reminderOn = hifzPrefs.reminderEnabled;
    final accent = themeAccent(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // ١. بطاقة الحديث النبوي بأعلى الصفحة بشكل مضغوط وأنيق
        const _HifzVirtueCard(),
        const SizedBox(height: 10),

        // ٢. صف السلسلة المدمج + زر جرس التذكير اليومي
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Expanded(
              child: StreakStatusRow(category: UserCategories.hifz),
            ),
            const SizedBox(width: 8),
            Material(
              color: reminderOn
                  ? accent.withValues(alpha: 0.14)
                  : AppCard.surface(context),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _showReminderSheet(context),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: reminderOn
                          ? accent.withValues(alpha: 0.45)
                          : AppCard.border(context),
                    ),
                  ),
                  child: Icon(
                    reminderOn
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_outlined,
                    size: 20,
                    color: reminderOn ? accent : _textSoft(context),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ٣. اختصار التسميع الصوتي المباشر من صفحة المصحف (دون تكرار المتشابهات الموجودة في «أدواتي»)
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          borderColor: AppColors.green.withValues(alpha: 0.28),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const CleanTasmeeScreen(),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.green.withValues(alpha: 0.14),
                radius: 17,
                child: Icon(
                  Icons.mic_rounded,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.greenOnDark
                      : AppColors.green,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'التسميع الصوتي من المصحف',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    Text(
                      'يُخفي آيات الصفحة ويكشف كل كلمة أثناء تلاوتك',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: _textSoft(context)),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: _textSoft(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ٤. بطاقات الخطط + مراجعة اليوم (بمسافات مدمجة ومريحة)
        if (plans.isEmpty)
          _EmptyState(onStart: () => _startNewPlan(context, ref))
        else ...[
          for (final plan in plans) ...[
            _PlanCard(
              plan: plan,
              onContinue: () => _continue(context, ref, plan),
              onDelete: () => _confirmDelete(context, ref, plan),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label: const Text('خطة حفظ جديدة'),
            onPressed: () => _startNewPlan(context, ref),
          ),
          const SizedBox(height: 10),
          TodayReviewSectionCard(
            compact: true,
            onOpenPage: (page) => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => HifzMushafScreen(
                  initialMode: HifzMushafMode.review,
                  initialPage: page,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _startNewPlan(BuildContext context, WidgetRef ref) async {
    final choice = await showModalBottomSheet<_StartChoice>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => const _StartChoiceSheet(),
    );
    if (choice == null || !context.mounted) return;

    final hifzPrefs = ref.read(hifzPrefsProvider);
    final HifzRange? range;
    if (choice == _StartChoice.surah) {
      range = await HifzRangePickerSheet.show(context);
    } else {
      ref.read(hifzPickerProvider.notifier).activate();
      range = await Navigator.of(context).push<HifzRange>(
        MaterialPageRoute(
          builder: (_) => const MushafScreen(pickingHifzRange: true),
        ),
      );
    }
    if (range == null || !context.mounted) return;

    final quranRepo = ref.read(quranRepositoryProvider);
    final startAyah = await quranRepo.ayahById(range.from);
    final endAyah = await quranRepo.ayahById(range.to);
    final surah = await quranRepo.surahById(startAyah.surah);
    final totalAyahs = (range.to - range.from + 1).clamp(1, 6236);
    final totalPages = (endAyah.page - startAyah.page + 1).clamp(1, 604);
    final rangeTitle = startAyah.surah == endAyah.surah
        ? 'سورة ${surah.nameAr} (${toArabicDigits(startAyah.ayah)}–${toArabicDigits(endAyah.ayah)})'
        : 'من سورة ${surah.nameAr}';
    if (!context.mounted) return;

    final setup = await HifzScheduleSetupSheet.show(
      context,
      rangeTitle: rangeTitle,
      totalPages: totalPages,
      totalAyahs: totalAyahs,
      initialReminderEnabled: hifzPrefs.reminderEnabled || hifzPrefs.reminderHour == null,
      initialReminderHour: hifzPrefs.reminderHour ?? 20,
      initialReminderMinute: hifzPrefs.reminderMinute,
    );
    if (setup == null || !context.mounted) return;

    final plan = await hifzPrefs.start(fromAyahId: range.from, toAyahId: range.to);
    final meta = HifzPlanScheduleMeta(
      planId: plan.id,
      unit: setup.unit,
      targetDays: setup.targetDays,
      dailyQuota: setup.dailyQuota,
      totalPages: totalPages,
      totalAyahs: totalAyahs,
      dailyReminderEnabled: setup.dailyReminderEnabled,
      reminderHour: setup.reminderHour,
      reminderMinute: setup.reminderMinute,
    );
    await HifzScheduleStore.save(meta);
    if (setup.dailyReminderEnabled) {
      await hifzPrefs.setReminder(
        enabled: true,
        hour: setup.reminderHour,
        minute: setup.reminderMinute,
      );
      try {
        await AdhanNotificationService.instance.requestPermissions();
        final baseMsgs = await hifzReminderMessages(
          ref.read(hadithRepositoryProvider),
        );
        final planMsg =
            'موعد ورد الحفظ ($rangeTitle): ${meta.dailyQuotaLabel} لإتمام الخطة خلال ${toArabicDigits(meta.targetDays)} يوماً';
        await AdhanNotificationService.instance.scheduleHifzReminder(
          hour: setup.reminderHour,
          minute: setup.reminderMinute,
          messages: [planMsg, ...baseMsgs],
        );
      } catch (_) {}
    }
    ref.read(hifzVersionProvider.notifier).bump();
  }

  Future<void> _continue(
    BuildContext context,
    WidgetRef ref,
    HifzPlan plan,
  ) async {
    final page =
        (await ref.read(quranRepositoryProvider).ayahById(plan.currentAyahId))
            .page;
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HifzMushafScreen(
          initialPage: page,
          initialMode: HifzMushafMode.review,
          planId: plan.id,
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    HifzPlan plan,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'حذف خطة الحفظ؟',
      message: 'سيُحذف تقدّم هذه الخطة نهائياً ولا يمكن التراجع عن الحذف.',
      confirmLabel: 'حذف',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (confirmed != true) return;
    await ref.read(hifzPrefsProvider).cancel(plan.id);
    await HifzScheduleStore.delete(plan.id);
    ref.read(hifzVersionProvider.notifier).bump();
    ref.read(cloudSyncControllerProvider.notifier).scheduleDebouncedSync();
  }
}

class _HifzVirtueCard extends ConsumerWidget {
  const _HifzVirtueCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;
    final pick = ref.watch(_hifzVirtueHadithProvider).value;
    final hadith = pick?.hadith;
    if (hadith == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF151E1B) : const Color(0xFFFAF6EC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.28 : 0.36),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_stories_outlined, color: accent, size: 15),
              const SizedBox(width: 6),
              Text(
                'حديث اليوم في فضل الحفظ',
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                pick!.source,
                style: TextStyle(
                  color: onSurface.withValues(alpha: 0.55),
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${pick.narrator}: «${_cleanHadithQuoteForDisplay(hadith.content)}».',
            textDirection: TextDirection.rtl,
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.9),
              fontSize: 12.5,
              height: 1.65,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.school_outlined, size: 48, color: themeAccent(context)),
          const SizedBox(height: 16),
          const Text(
            'لا خطط حفظ بعد',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'اختر نطاق آيات تريد حفظه — من سورة مباشرة، أو حدّده بنفسك من المصحف. يمكنك بدء أكثر من خطة في الوقت نفسه لاحقاً.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.inkSoft, fontSize: 13),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('ابدأ خطة حفظ'),
            onPressed: onStart,
          ),
        ],
      ),
    );
  }
}

class _StartChoiceSheet extends StatelessWidget {
  const _StartChoiceSheet();

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'خطة حفظ جديدة',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.list_alt_outlined),
              label: const Text('اختر من سورة'),
              onPressed: () => Navigator.of(context).pop(_StartChoice.surah),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('حدّد من المصحف'),
              onPressed: () => Navigator.of(context).pop(_StartChoice.mushaf),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({
    required this.plan,
    required this.onContinue,
    required this.onDelete,
  });
  final HifzPlan plan;
  final VoidCallback onContinue;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final labelAsync = ref.watch(
      _hifzRangeLabelProvider((plan.fromAyahId, plan.toAyahId)),
    );
    final scheduleMeta = ref.watch(_hifzScheduleMetaProvider(plan.id)).value;
    final accent = themeAccent(context);

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: plan.progress.clamp(0.0, 1.0),
                        strokeWidth: 6,
                        strokeCap: StrokeCap.round,
                        backgroundColor: AppColors.purple.withValues(
                          alpha: 0.14,
                        ),
                        valueColor: const AlwaysStoppedAnimation(
                          AppColors.purple,
                        ),
                      ),
                    ),
                    Text(
                      '${(plan.progress * 100).round()}٪',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.purple,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    labelAsync.when(
                      loading: () => const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      error: (e, _) => const Text(
                        'تعذّر تحميل بيانات النطاق',
                        style: TextStyle(
                          color: AppColors.inkSoft,
                          fontSize: 13,
                        ),
                      ),
                      data: (label) => Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: onSurface,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'بدأت بتاريخ ${_formatDate(plan.createdAt)}',
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.5),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (scheduleMeta != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.22)),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 17, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الورد اليومي: ${scheduleMeta.dailyQuotaLabel}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'متبقٍّ ${toArabicDigits(scheduleMeta.remainingDaysFrom(plan.createdAt))} من ${toArabicDigits(scheduleMeta.targetDays)} يوم • ${scheduleMeta.equivalentLabel}',
                          style: TextStyle(
                            fontSize: 11,
                            color: onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                    tooltip: 'تعديل الخطة الزمنية',
                    color: accent,
                    visualDensity: VisualDensity.compact,
                    onPressed: () async {
                      final setup = await HifzScheduleSetupSheet.show(
                        context,
                        rangeTitle: labelAsync.value ?? 'خطة الحفظ',
                        totalPages: scheduleMeta.totalPages,
                        totalAyahs: scheduleMeta.totalAyahs,
                        initialUnit: scheduleMeta.unit,
                        initialDays: scheduleMeta.targetDays,
                        initialReminderEnabled: scheduleMeta.dailyReminderEnabled,
                        initialReminderHour: scheduleMeta.reminderHour ?? 20,
                        initialReminderMinute: scheduleMeta.reminderMinute,
                      );
                      if (setup == null) return;
                      final updated = HifzPlanScheduleMeta(
                        planId: plan.id,
                        unit: setup.unit,
                        targetDays: setup.targetDays,
                        dailyQuota: setup.dailyQuota,
                        totalPages: scheduleMeta.totalPages,
                        totalAyahs: scheduleMeta.totalAyahs,
                        dailyReminderEnabled: setup.dailyReminderEnabled,
                        reminderHour: setup.reminderHour,
                        reminderMinute: setup.reminderMinute,
                      );
                      await HifzScheduleStore.save(updated);
                      if (setup.dailyReminderEnabled) {
                        await ref.read(hifzPrefsProvider).setReminder(
                              enabled: true,
                              hour: setup.reminderHour,
                              minute: setup.reminderMinute,
                            );
                        try {
                          final baseMsgs = await hifzReminderMessages(
                            ref.read(hadithRepositoryProvider),
                          );
                          final title = labelAsync.value ?? 'خطة الحفظ';
                          final planMsg =
                              'موعد ورد الحفظ ($title): ${updated.dailyQuotaLabel} لإتمام الخطة خلال ${toArabicDigits(updated.targetDays)} يوماً';
                          await AdhanNotificationService.instance
                              .scheduleHifzReminder(
                            hour: setup.reminderHour,
                            minute: setup.reminderMinute,
                            messages: [planMsg, ...baseMsgs],
                          );
                        } catch (_) {}
                      }
                      ref.read(hifzVersionProvider.notifier).bump();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onContinue,
                  child: const Text('تابع الحفظ'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'حذف الخطة',
                color: _textSoft(context),
                onPressed: onDelete,
              ),
            ],
          ),
          _DueReviewRow(planId: plan.id),
        ],
      ),
    );
  }
}

class _DueReviewRow extends ConsumerWidget {
  const _DueReviewRow({required this.planId});
  final int planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = ref.watch(_dueReviewCountProvider(planId)).value ?? 0;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.psychology_outlined, size: 18),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              due > 0
                  ? 'مراجعة وتثبيت اليوم ($due آية مستحقة)'
                  : 'مراجعة وتثبيت الحفظ',
            ),
          ),
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => HifzReviewScreen(planId: planId)),
            );
            ref.invalidate(_dueReviewCountProvider(planId));
          },
        ),
      ),
    );
  }
}

String _formatDate(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

class _ReminderSection extends ConsumerWidget {
  // ignore: prefer_const_constructors_in_immutables
  const _ReminderSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(hifzVersionProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final hifzPrefs = ref.watch(hifzPrefsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'تذكير يومي',
          style: TextStyle(
            color: onSurface,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'إشعار يتكرر كل يوم بالساعة اللي تختارها لتذكيرك بمتابعة الحفظ — يخص كل خططك معاً.',
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.6),
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('تفعيل التذكير'),
          value: hifzPrefs.reminderEnabled,
          activeThumbColor: themeAccent(context),
          onChanged: (v) => _toggleEnabled(context, ref, v),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.access_time),
          title: Text(
            hifzPrefs.reminderHour != null
                ? formatTimeOfDay(
                    hifzPrefs.reminderHour!,
                    hifzPrefs.reminderMinute,
                  )
                : 'اختر الساعة',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _pickTime(context, ref),
        ),
      ],
    );
  }

  Future<void> _pickTime(BuildContext context, WidgetRef ref) async {
    final hifzPrefs = ref.read(hifzPrefsProvider);
    final initial = TimeOfDay(
      hour: hifzPrefs.reminderHour ?? 20,
      minute: hifzPrefs.reminderMinute,
    );
    final picked = await showTimePicker(
      context: context,
      initialEntryMode: TimePickerEntryMode.input,
      initialTime: initial,
    );
    if (picked == null || !context.mounted) return;
    await hifzPrefs.setReminder(
      enabled: true,
      hour: picked.hour,
      minute: picked.minute,
    );
    ref.read(hifzVersionProvider.notifier).bump();
    if (!context.mounted) return;
    await _applyReminderState(context, ref);
  }

  Future<void> _toggleEnabled(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final hifzPrefs = ref.read(hifzPrefsProvider);
    if (value && hifzPrefs.reminderHour == null) {
      await _pickTime(context, ref);
      return;
    }
    await hifzPrefs.setReminder(enabled: value);
    ref.read(hifzVersionProvider.notifier).bump();
    if (!context.mounted) return;
    await _applyReminderState(context, ref);
  }

  Future<void> _applyReminderState(BuildContext context, WidgetRef ref) async {
    final hifzPrefs = ref.read(hifzPrefsProvider);
    try {
      if (hifzPrefs.reminderEnabled && hifzPrefs.reminderHour != null) {
        await AdhanNotificationService.instance.requestPermissions();
        final messages = await hifzReminderMessages(
          ref.read(hadithRepositoryProvider),
        );
        await AdhanNotificationService.instance.scheduleHifzReminder(
          hour: hifzPrefs.reminderHour!,
          minute: hifzPrefs.reminderMinute,
          messages: messages,
        );
      } else {
        await AdhanNotificationService.instance.cancelHifzReminder();
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر ضبط تذكير الحفظ على هذا الجهاز: $e')),
      );
    }
  }
}

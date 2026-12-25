import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/custom_habits_prefs.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import '../notifications/adhan_notification_service.dart';

/// تقدّم اليوم لعادة معيّنة — `FutureProvider.family` لأن الاستعلام مباشر
/// من `CustomHabitLogs` (لا تحميل بالذاكرة، نفس منطق `qiyamAyahCountFor`).
/// `ref.watch(customHabitsVersionProvider)` داخل الدالة يجبر إعادة الجلب
/// بعد أي `bump()` (نفس نمط `_hifzRangeLabelProvider`).
final _habitProgressTodayProvider = FutureProvider.family<int, int>((
  ref,
  habitId,
) {
  ref.watch(customHabitsVersionProvider);
  return ref.read(customHabitsPrefsProvider).progressToday(habitId);
});

final _habitStreakProvider =
    FutureProvider.family<int, (int habitId, int target)>((ref, key) {
      ref.watch(customHabitsVersionProvider);
      return ref.read(customHabitsPrefsProvider).streakDays(key.$1, key.$2);
    });

/// هل جاء وقت هذه العادة اليوم؟ — نفس مبدأ `hasMomentArrivedToday` بشاشة
/// الصلاة بالضبط (`prayer_times_service.dart`) لكن مبني على وقت حرّ
/// (ساعة/دقيقة) يختاره المستخدم نفسه بدل موقع جغرافي، بطلب صريح: عادة
/// بلا وقت تذكير محدَّد أصلاً **تبقى مفتوحة دائماً** (لا مرجع زمني نقفلها
/// عليه، ولا داعي لإجبار المستخدم على اختيار وقت لمجرّد رفع القفل — نفس
/// فلسفة "لا نقفل ميزة كاملة بسبب غياب بيانات" المعتمدة بالمشروع).
/// كذلك عادة **أُوقف تذكيرها** تعود مفتوحة (بند ٤-٤): القفل كان مرتبطاً
/// بوقت التذكير الفعّال، وبعد الإيقاف لا مرجع زمني فعّال يبرّر القفل.
bool _habitTimeArrived(CustomHabit habit) {
  if (!habit.remindersEnabled || habit.reminderHour == null) return true;
  final now = TimeOfDay.now();
  return now.hour * 60 + now.minute >=
      habit.reminderHour! * 60 + habit.reminderMinute;
}

/// خيارا تعديل التذكير المفعّل — «إيقافه» لم يكن ممكناً إطلاقاً (بند ٤-٤).
enum _ReminderAction { changeTime, disable }

/// شاشة "عاداتي" — عادات يعرّفها المستخدم بنفسه (عنوان/هدف يومي/تذكير حرّ)،
/// **مستقلة تماماً** عن أنظمة الأنشطة المتخصّصة الجاهزة (أذكار/قيام/حفظ/
/// ختمة). راجع خطة الميزة بـ`memory/humam-app-project.md`.
class CustomHabitsScreen extends ConsumerWidget {
  const CustomHabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(customHabitsVersionProvider); // يجبر إعادة البناء بعد bump()
    final habits = ref.watch(customHabitsPrefsProvider).habits;

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'عاداتي',
        centerTitle: true,
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      floatingActionButton: habits.isEmpty
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('عادة جديدة'),
              onPressed: () => _createHabit(context, ref),
            ),
      body: IslamicPatternBackground(
        child: habits.isEmpty
            ? _EmptyState(onCreate: () => _createHabit(context, ref))
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                children: [
                  for (final habit in habits) ...[
                    _HabitCard(habit: habit),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
      ),
    );
  }

  Future<void> _createHabit(BuildContext context, WidgetRef ref) async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => const _CreateHabitSheet(),
    );
    if (created == true) {
      ref.read(customHabitsVersionProvider.notifier).bump();
    }
  }
}

class _HabitPresetItem {
  const _HabitPresetItem({
    required this.title,
    required this.target,
    required this.subtitle,
    required this.icon,
  });
  final String title;
  final int target;
  final String subtitle;
  final IconData icon;
}

const _kSuggestedPresets = [
  _HabitPresetItem(
    title: 'ركعتا الضحى',
    target: 1,
    subtitle: 'صلاة الأوابين بعد الشروق',
    icon: Icons.wb_sunny_outlined,
  ),
  _HabitPresetItem(
    title: 'قيام الليل والوتر',
    target: 1,
    subtitle: 'شرف المؤمن وسكون الأسحار',
    icon: Icons.nightlight_round_outlined,
  ),
  _HabitPresetItem(
    title: 'ورد القرآن اليومي',
    target: 5,
    subtitle: 'قراءة ٥ صفحات تدبراً',
    icon: Icons.menu_book_rounded,
  ),
  _HabitPresetItem(
    title: 'الاستغفار والتسبيح',
    target: 100,
    subtitle: '١٠٠ مرة في اليوم والليلة',
    icon: Icons.fingerprint_rounded,
  ),
  _HabitPresetItem(
    title: 'صيام الإثنين والخميس',
    target: 1,
    subtitle: 'سنة المصطفى ﷺ أسبوعياً',
    icon: Icons.event_available_rounded,
  ),
];

class _EmptyState extends ConsumerWidget {
  const _EmptyState({required this.onCreate});
  final VoidCallback onCreate;

  Future<void> _addPreset(BuildContext context, WidgetRef ref, _HabitPresetItem preset) async {
    final prefs = ref.read(customHabitsPrefsProvider);
    await prefs.create(
      title: preset.title,
      targetDaily: preset.target,
    );
    ref.read(customHabitsVersionProvider.notifier).bump();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('أُضيفت عادة "${preset.title}" بنجاح'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.tealDeep.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.checklist_rtl_rounded,
              size: 40,
              color: themeAccent(context),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'بناء العادات الصالحة',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          'اختر من النماذج المباركة المقترحة أدناه بنقرة واحدة، أو أنشئ عادتك الخاصة:',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.65),
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 20),
        for (final item in _kSuggestedPresets) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppCard.surface(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppColors.lineDark : AppColors.line,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: themeAccent(context).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(item.icon, color: themeAccent(context), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: onSurface,
                        ),
                      ),
                      Text(
                        item.subtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: onSurface.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('إضافة'),
                  style: TextButton.styleFrom(
                    foregroundColor: themeAccent(context),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                  onPressed: () => _addPreset(context, ref, item),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Center(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.edit_note_rounded),
            label: const Text('إنشاء عادة مخصصة'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: onCreate,
          ),
        ),
      ],
    );
  }
}

class _HabitCard extends ConsumerWidget {
  const _HabitCard({required this.habit});
  final CustomHabit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final progress =
        ref.watch(_habitProgressTodayProvider(habit.id)).value ?? 0;
    final streak =
        ref.watch(_habitStreakProvider((habit.id, habit.targetDaily))).value ??
        0;
    final done = progress >= habit.targetDaily;
    // مقفلة فقط لو فيها وقت تذكير محدَّد ولسا ما جاء — ولو انتهت أصلاً
    // اليوم (`done`) ما تُقفَل بأثر رجعي (نفس مبدأ القفل أحادي الاتجاه
    // بشاشة الصلاة: قبل الوقت مقفل، بعده مفتوح للأبد بلا إغلاق ثانٍ).
    final locked = !done && !_habitTimeArrived(habit);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (locked) ...[
                  Icon(
                    Icons.lock_outline,
                    size: 16,
                    color: onSurface.withValues(alpha: 0.4),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    habit.title,
                    style: TextStyle(
                      color: locked ? onSurface.withValues(alpha: 0.6) : onSurface,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (streak > 0) ...[
                  const Icon(
                    Icons.local_fire_department,
                    color: AppColors.goldDeep,
                    size: 16,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$streak',
                    style: const TextStyle(
                      color: AppColors.goldDeep,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'حذف العادة',
                  color: onSurface.withValues(alpha: 0.5),
                  onPressed: () => _confirmDelete(context, ref),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: habit.targetDaily <= 0
                          ? (done ? 1 : 0)
                          : (progress / habit.targetDaily).clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: AppColors.line,
                      color: done ? AppColors.teal : themeAccent(context),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$progress/${habit.targetDaily}',
                  style: TextStyle(
                    color: onSurface.withValues(alpha: 0.7),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: locked
                      ? Tooltip(
                          message: 'لم يحن وقتها بعد',
                          child: OutlinedButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.lock_outline, size: 16),
                            label: Text(
                              'يُفتح الساعة ${formatTimeOfDay(habit.reminderHour!, habit.reminderMinute)}',
                            ),
                          ),
                        )
                      : OutlinedButton.icon(
                          icon: Icon(
                            done ? Icons.check_circle_outline : Icons.add,
                            size: 18,
                          ),
                          label: Text(done ? 'تمّ اليوم' : 'سجّل تقدّماً (+١)'),
                          onPressed: () async {
                            await ref
                                .read(customHabitsPrefsProvider)
                                .addProgress(habit.id);
                            ref.read(customHabitsVersionProvider.notifier).bump();
                          },
                        ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: Icon(
                    habit.remindersEnabled
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_none_outlined,
                  ),
                  tooltip: 'تذكير يومي',
                  color: habit.remindersEnabled
                      ? themeAccent(context)
                      : onSurface.withValues(alpha: 0.5),
                  onPressed: () => _pickReminder(context, ref),
                ),
              ],
            ),
            if (habit.remindersEnabled && habit.reminderHour != null) ...[
              const SizedBox(height: 4),
              Text(
                'تذكير يومي: ${formatTimeOfDay(habit.reminderHour!, habit.reminderMinute)}',
                style: TextStyle(
                  color: onSurface.withValues(alpha: 0.5),
                  fontSize: 11.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickReminder(BuildContext context, WidgetRef ref) async {
    // كان التذكير يُشغَّل من هنا بلا **أي** طريق لإيقافه بعد ذلك (بند ٤-٤):
    // لو مفعّلاً نعرض خياري التغيير/الإيقاف أولاً، وإلا ننتقل للوقت مباشرة.
    if (habit.remindersEnabled) {
      final action = await showModalBottomSheet<_ReminderAction>(
        context: context,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.schedule_outlined),
                title: const Text('تغيير وقت التذكير'),
                subtitle: habit.reminderHour == null
                    ? null
                    : Text(
                        'حالياً ${formatTimeOfDay(habit.reminderHour!, habit.reminderMinute)}',
                      ),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_ReminderAction.changeTime),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_off_outlined),
                title: const Text('إيقاف التذكير اليومي'),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_ReminderAction.disable),
              ),
            ],
          ),
        ),
      );
      if (action == null || !context.mounted) return;
      if (action == _ReminderAction.disable) {
        await _disableReminder(context, ref);
        return;
      }
    }

    final initial = TimeOfDay(
      hour: habit.reminderHour ?? 20,
      minute: habit.reminderMinute,
    );
    final picked = await showTimePicker(
      context: context,
      initialEntryMode: TimePickerEntryMode.input,
      initialTime: initial,
    );
    if (picked == null || !context.mounted) return;

    final prefs = ref.read(customHabitsPrefsProvider);
    await prefs.setReminder(
      habit.id,
      enabled: true,
      hour: picked.hour,
      minute: picked.minute,
    );
    ref.read(customHabitsVersionProvider.notifier).bump();
    if (!context.mounted) return;
    await _scheduleReminder(
      context,
      ref,
      hour: picked.hour,
      minute: picked.minute,
    );
  }

  /// جدولة تذكير العادة مع رسالة فشل صريحة وزر إعادة محاولة (بند ٤-٤) —
  /// كان الخطأ هنا سيُعرض كاستثناء خام، وفي مسار الإنشاء يُبتلع كلياً.
  Future<void> _scheduleReminder(
    BuildContext context,
    WidgetRef ref, {
    required int hour,
    required int minute,
  }) async {
    try {
      await AdhanNotificationService.instance.requestPermissions();
      await AdhanNotificationService.instance.scheduleCustomHabitReminder(
        habit.id,
        title: habit.title,
        hour: hour,
        minute: minute,
      );
    } catch (e) {
      debugPrint('جدولة تذكير "${habit.title}" فشلت: $e');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذّر ضبط تذكير "${habit.title}" على هذا الجهاز'),
          action: SnackBarAction(
            label: 'إعادة المحاولة',
            onPressed: () {
              if (!context.mounted) return;
              _scheduleReminder(context, ref, hour: hour, minute: minute);
            },
          ),
        ),
      );
    }
  }

  /// إيقاف التذكير اليومي — يُوقف الإعداد ويلغي الإشعار المجدول، وبفشل
  /// الإلغاء نُخبر بصراحة بدل الفشل الصامت (بند ٤-٤).
  Future<void> _disableReminder(BuildContext context, WidgetRef ref) async {
    await ref
        .read(customHabitsPrefsProvider)
        .setReminder(habit.id, enabled: false);
    try {
      await AdhanNotificationService.instance.cancelCustomHabitReminder(
        habit.id,
      );
    } catch (e) {
      debugPrint('إلغاء إشعار تذكير "${habit.title}" تعذّر: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'أُوقف التذكير، لكن تعذّر مسح الإشعار المجدول على هذا الجهاز',
            ),
          ),
        );
      }
    }
    ref.read(customHabitsVersionProvider.notifier).bump();
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'حذف العادة؟',
      message: 'سيُحذف "${habit.title}" وسلسلة استمراره نهائياً.',
      confirmLabel: 'حذف',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (confirmed != true) return;
    await ref.read(customHabitsPrefsProvider).delete(habit.id);
    if (habit.remindersEnabled) {
      try {
        await AdhanNotificationService.instance.cancelCustomHabitReminder(
          habit.id,
        );
      } catch (e) {
        debugPrint('إلغاء تذكير العادة المحذوفة تعذّر: $e');
      }
    }
    ref.read(customHabitsVersionProvider.notifier).bump();
  }
}

class _CreateHabitSheet extends ConsumerStatefulWidget {
  const _CreateHabitSheet();

  @override
  ConsumerState<_CreateHabitSheet> createState() => _CreateHabitSheetState();
}

class _CreateHabitSheetState extends ConsumerState<_CreateHabitSheet> {
  final _titleController = TextEditingController();
  int _target = 1;
  TimeOfDay? _reminderTime;
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'عادة جديدة',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _titleController,
              textDirection: TextDirection.rtl,
              decoration: const InputDecoration(
                labelText: 'اسم العادة',
                hintText: 'مثلاً: قراءة كتاب ديني',
              ),
              autofocus: true,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Text('الهدف اليومي'),
                const Spacer(),
                IconButton(
                  tooltip: 'إنقاص الهدف',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: _target > 1
                      ? () => setState(() => _target--)
                      : null,
                ),
                Text(
                  '$_target',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                IconButton(
                  tooltip: 'زيادة الهدف',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => setState(() => _target++),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.access_time),
              title: Text(
                _reminderTime == null
                    ? 'بلا تذكير (اختياري)'
                    : 'تذكير الساعة ${formatTimeOfDay(_reminderTime!.hour, _reminderTime!.minute)}',
              ),
              trailing: _reminderTime != null
                  ? IconButton(
                      tooltip: 'إلغاء التذكير',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _reminderTime = null),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialEntryMode: TimePickerEntryMode.input,
                  initialTime:
                      _reminderTime ?? const TimeOfDay(hour: 20, minute: 0),
                );
                if (picked != null) setState(() => _reminderTime = picked);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    setState(() => _saving = true);

    final prefs = ref.read(customHabitsPrefsProvider);
    final habit = await prefs.create(
      title: title,
      targetDaily: _target,
      reminderHour: _reminderTime?.hour,
      reminderMinute: _reminderTime?.minute ?? 0,
    );

    var reminderFailed = false;
    if (_reminderTime != null) {
      try {
        await AdhanNotificationService.instance.requestPermissions();
        await AdhanNotificationService.instance.scheduleCustomHabitReminder(
          habit.id,
          title: habit.title,
          hour: _reminderTime!.hour,
          minute: _reminderTime!.minute,
        );
      } catch (e) {
        // العادة تُحفظ دائماً، لكن لا يُبتلع فشل الجدولة بصمت (بند ٤-٤) —
        // نُخبر المستخدم بصراحة مع خطوة واضحة لضبط التذكير يدوياً.
        reminderFailed = true;
        debugPrint('جدولة تذكير العادة الجديدة "${habit.title}" فشلت: $e');
      }
    }

    if (!mounted) return;
    if (reminderFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'حُفظت العادة، لكن تعذّر ضبط تذكيرها على هذا الجهاز — اضبطه من أيقونة الجرس ببطاقة العادة',
          ),
        ),
      );
    }
    Navigator.of(context).pop(true);
  }
}


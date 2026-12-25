import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../mushaf/widgets/ayah_share_format.dart' show toArabicDigits;
import '../../notifications/adhan_notification_service.dart';
import '../../notifications/hourly_dhikr_levels.dart';

class HourlyDhikrSection extends ConsumerStatefulWidget {
  const HourlyDhikrSection({super.key});

  @override
  ConsumerState<HourlyDhikrSection> createState() => _HourlyDhikrSectionState();
}

class _HourlyDhikrSectionState extends ConsumerState<HourlyDhikrSection> {
  @override
  void initState() {
    super.initState();
    // تطبيع أي فاصل محفوظ من الواجهة القديمة (٤٥/١٢٠/١٨٠/٢٤٠ دقيقة) بعد أول
    // إطار — لا نكتب تفضيلات أثناء البناء. القيم الحالية ١٥/٣٠/٦٠ لا تتغير.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _normalizeLegacyInterval();
    });
  }

  Future<void> _normalizeLegacyInterval() async {
    final userPrefs = ref.read(userPrefsProvider);
    if (!userPrefs.hourlyDhikrEnabled) return;
    final current = userPrefs.hourlyDhikrIntervalMinutes;
    if (HourlyDhikrLevel.exactForMinutes(current) != null) return;
    await _applyLevel(HourlyDhikrLevel.nearestForMinutes(current));
  }

  Future<void> _setEnabled(bool enabled) async {
    final userPrefs = ref.read(userPrefsProvider);
    final level =
        HourlyDhikrLevel.exactForMinutes(
          userPrefs.hourlyDhikrIntervalMinutes,
        ) ??
        HourlyDhikrLevel.nearestForMinutes(
          userPrefs.hourlyDhikrIntervalMinutes,
        );
    await userPrefs.setHourlyDhikr(
      enabled: enabled,
      intervalMinutes: level.minutes,
    );
    if (!mounted) return;
    ref.read(hourlyDhikrVersionProvider.notifier).bump();
    await AdhanNotificationService.instance.rescheduleHourlyDhikr(
      isEnabled: enabled,
      startHour: userPrefs.hourlyDhikrStartHour,
      endHour: userPrefs.hourlyDhikrEndHour,
      intervalMinutes: level.minutes,
    );
  }

  Future<void> _applyLevel(HourlyDhikrLevel level) async {
    final userPrefs = ref.read(userPrefsProvider);
    if (userPrefs.hourlyDhikrIntervalMinutes == level.minutes) return;
    await userPrefs.setHourlyDhikr(
      enabled: true,
      intervalMinutes: level.minutes,
    );
    if (!mounted) return;
    ref.read(hourlyDhikrVersionProvider.notifier).bump();
    await AdhanNotificationService.instance.rescheduleHourlyDhikr(
      isEnabled: true,
      startHour: userPrefs.hourlyDhikrStartHour,
      endHour: userPrefs.hourlyDhikrEndHour,
      intervalMinutes: level.minutes,
    );
  }

  Future<void> _pickHourRange() async {
    final userPrefs = ref.read(userPrefsProvider);
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (dialogContext) => _HourRangePickerDialog(
        initialStart: userPrefs.hourlyDhikrStartHour,
        initialEnd: userPrefs.hourlyDhikrEndHour,
      ),
    );
    if (result == null || !mounted) return;
    final (start, end) = result;
    await userPrefs.setHourlyDhikr(
      enabled: true,
      startHour: start,
      endHour: end,
    );
    if (!mounted) return;
    ref.read(hourlyDhikrVersionProvider.notifier).bump();
    await AdhanNotificationService.instance.rescheduleHourlyDhikr(
      isEnabled: true,
      startHour: start,
      endHour: end,
      intervalMinutes: userPrefs.hourlyDhikrIntervalMinutes,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(hourlyDhikrVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final enabled = userPrefs.hourlyDhikrEnabled;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final level =
        HourlyDhikrLevel.exactForMinutes(
          userPrefs.hourlyDhikrIntervalMinutes,
        ) ??
        HourlyDhikrLevel.nearestForMinutes(
          userPrefs.hourlyDhikrIntervalMinutes,
        );
    final dailyCount = level.dailyNotificationCount(
      startHour: userPrefs.hourlyDhikrStartHour,
      endHour: userPrefs.hourlyDhikrEndHour,
    );

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'أذكار وأدعية دورية',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                'إشعار بذكر مأثور أو دعاء صحيح من الكتاب والسنة — اختر الفترة ومستوى التذكير',
                style: TextStyle(
                  fontSize: 12,
                  color: onSurface.withValues(alpha: 0.6),
                ),
              ),
              value: enabled,
              activeThumbColor: themeAccent(context),
              onChanged: _setEnabled,
            ),
            if (enabled) ...[
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.schedule_outlined,
                  size: 18,
                  color: onSurface.withValues(alpha: 0.6),
                ),
                title: Text(
                  'من ${_hour12Label(userPrefs.hourlyDhikrStartHour)} إلى ${_hour12Label(userPrefs.hourlyDhikrEndHour)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: onSurface.withValues(alpha: 0.8),
                  ),
                ),
                subtitle: Text(
                  'الفترة اليومية للتذكير',
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.55),
                  ),
                ),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: _pickHourRange,
              ),
              const SizedBox(height: 6),
              Text(
                'مستوى التذكير',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final option in HourlyDhikrLevel.values) ...[
                    if (option != HourlyDhikrLevel.values.first)
                      const SizedBox(width: 8),
                    Expanded(
                      child: _LevelChip(
                        level: option,
                        selected: option == level,
                        onTap: () => _applyLevel(option),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '≈ ${toArabicDigits(dailyCount)} إشعاراً يومياً',
                style: TextStyle(
                  fontSize: 11,
                  color: onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip({
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final HourlyDhikrLevel level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = themeAccent(context);
    final borderColor = selected
        ? accent
        : scheme.onSurface.withValues(alpha: 0.14);
    return Semantics(
      button: true,
      selected: selected,
      label: '${level.label}، ${level.perHourLabel}',
      child: Material(
        color: selected ? accent.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: selected ? 1.4 : 1),
            ),
            child: Column(
              children: [
                Text(
                  level.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? accent
                        : scheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  level.perHourLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: scheme.onSurface.withValues(
                      alpha: selected ? 0.75 : 0.5,
                    ),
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

String _hour12Label(int hour24) {
  final period = hour24 < 12 ? 'ص' : 'م';
  var h = hour24 % 12;
  if (h == 0) h = 12;
  return '$h:00 $period';
}

/// حوار اختيار فترة التذكير اليومية (من ساعة إلى ساعة) — قائمتان منسدلتان
/// (٠-٢٣) بدل `showTimePicker` (لا معنى للدقائق هون، كل إشعار بساعة كاملة).
/// مستوى التكرار صار ثلاث بطاقات خارج الحوار (`_LevelChip`)، فلا ازدواج.
/// يمنع حفظ نهاية قبل أو تساوي البداية.
class _HourRangePickerDialog extends StatefulWidget {
  const _HourRangePickerDialog({
    required this.initialStart,
    required this.initialEnd,
  });

  final int initialStart;
  final int initialEnd;

  @override
  State<_HourRangePickerDialog> createState() => _HourRangePickerDialogState();
}

class _HourRangePickerDialogState extends State<_HourRangePickerDialog> {
  late int _start = widget.initialStart;
  late int _end = widget.initialEnd;

  @override
  Widget build(BuildContext context) {
    final invalid = _end <= _start;
    return AppConfirmationDialog(
      title: 'أذكار وأدعية دورية',
      icon: Icons.access_time_rounded,
      confirmLabel: 'حفظ',
      cancelLabel: 'إلغاء',
      confirmEnabled: !invalid,
      onConfirm: invalid ? null : () => Navigator.of(context).pop((_start, _end)),
      onCancel: () => Navigator.of(context).pop(),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: _HourDropdown(
                    label: 'من',
                    value: _start,
                    onChanged: (v) => setState(() => _start = v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _HourDropdown(
                    label: 'إلى',
                    value: _end,
                    onChanged: (v) => setState(() => _end = v),
                  ),
                ),
              ],
            ),
            if (invalid) ...[
              const SizedBox(height: 10),
              const Text(
                'وقت النهاية لازم يكون بعد وقت البداية',
                style: TextStyle(color: Color(0xFFB3261E), fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.verified_outlined,
                    size: 16,
                    color: Color(0xFFD4AF37),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'المصدر: أذكار مأثورة من صحيح البخاري ومسلم وحصن المسلم',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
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

class _HourDropdown extends StatelessWidget {
  const _HourDropdown({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<int>(
          initialValue: value,
          isExpanded: true,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            border: OutlineInputBorder(),
          ),
          items: [
            for (var h = 0; h < 24; h++)
              DropdownMenuItem(value: h, child: Text(_hour12Label(h))),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../hifz_schedule_store.dart';

/// نتيجة ضبط الجدول الزمني لخطة الحفظ الجديدة (أو تعديل خطة قائمة).
class HifzScheduleSetupResult {
  const HifzScheduleSetupResult({
    required this.unit,
    required this.targetDays,
    required this.dailyQuota,
    required this.dailyReminderEnabled,
    required this.reminderHour,
    required this.reminderMinute,
  });

  final HifzScheduleUnit unit;
  final int targetDays;
  final double dailyQuota;
  final bool dailyReminderEnabled;
  final int reminderHour;
  final int reminderMinute;
}

/// شيت اختيار نظام الحفظ (بالصفحة أو بعدد الآيات) والمدة الزمنية المطلوبة
/// لإتمام الحفظ (مثل حفظ سورة البقرة في ٤٨ يوماً)، مع حساب الورد اليومي
/// تلقائياً وضبط التذكير اليومي.
class HifzScheduleSetupSheet extends StatefulWidget {
  const HifzScheduleSetupSheet({
    super.key,
    required this.rangeTitle,
    required this.totalPages,
    required this.totalAyahs,
    this.initialUnit = HifzScheduleUnit.pages,
    this.initialDays,
    this.initialReminderEnabled = true,
    this.initialReminderHour = 20,
    this.initialReminderMinute = 0,
  });

  final String rangeTitle;
  final int totalPages;
  final int totalAyahs;
  final HifzScheduleUnit initialUnit;
  final int? initialDays;
  final bool initialReminderEnabled;
  final int initialReminderHour;
  final int initialReminderMinute;

  static Future<HifzScheduleSetupResult?> show(
    BuildContext context, {
    required String rangeTitle,
    required int totalPages,
    required int totalAyahs,
    HifzScheduleUnit initialUnit = HifzScheduleUnit.pages,
    int? initialDays,
    bool initialReminderEnabled = true,
    int initialReminderHour = 20,
    int initialReminderMinute = 0,
  }) {
    return showModalBottomSheet<HifzScheduleSetupResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => HifzScheduleSetupSheet(
        rangeTitle: rangeTitle,
        totalPages: totalPages,
        totalAyahs: totalAyahs,
        initialUnit: initialUnit,
        initialDays: initialDays,
        initialReminderEnabled: initialReminderEnabled,
        initialReminderHour: initialReminderHour,
        initialReminderMinute: initialReminderMinute,
      ),
    );
  }

  @override
  State<HifzScheduleSetupSheet> createState() => _HifzScheduleSetupSheetState();
}

class _HifzScheduleSetupSheetState extends State<HifzScheduleSetupSheet> {
  late HifzScheduleUnit _unit = widget.initialUnit;
  bool _byDuration = true; // true = يحدد المدة ونحسب الورد، false = يحدد الورد ونحسب المدة
  late int _days = (widget.initialDays ?? widget.totalPages.clamp(7, 48)).clamp(1, 3650);
  double _manualDailyQuota = 1;
  late bool _reminderEnabled = widget.initialReminderEnabled;
  late int _reminderHour = widget.initialReminderHour;
  late int _reminderMinute = widget.initialReminderMinute;

  late final TextEditingController _daysCtrl = TextEditingController(text: '$_days');
  late final TextEditingController _quotaCtrl = TextEditingController(text: '1');

  int get _totalInUnit =>
      _unit == HifzScheduleUnit.pages ? widget.totalPages : widget.totalAyahs;

  double get _computedDailyQuota => _byDuration
      ? HifzPlanScheduleMeta.computeDailyQuota(
          totalCount: _totalInUnit,
          targetDays: _days,
        )
      : _manualDailyQuota;

  int get _computedDays => _byDuration
      ? _days
      : HifzPlanScheduleMeta.computeDaysForQuota(
          totalCount: _totalInUnit,
          dailyQuota: _manualDailyQuota,
        );

  @override
  void initState() {
    super.initState();
    _syncQuotaFromDays();
  }

  @override
  void dispose() {
    _daysCtrl.dispose();
    _quotaCtrl.dispose();
    super.dispose();
  }

  void _syncQuotaFromDays() {
    final q = HifzPlanScheduleMeta.computeDailyQuota(
      totalCount: _totalInUnit,
      targetDays: _days,
    );
    _manualDailyQuota = _unit == HifzScheduleUnit.ayahs
        ? q.ceilToDouble().clamp(1, _totalInUnit.toDouble())
        : (q < 0.5 ? 0.5 : double.parse(q.toStringAsFixed(1)));
    _quotaCtrl.text = _unit == HifzScheduleUnit.ayahs
        ? '${_manualDailyQuota.round()}'
        : _manualDailyQuota == _manualDailyQuota.roundToDouble()
            ? '${_manualDailyQuota.round()}'
            : _manualDailyQuota.toStringAsFixed(1);
  }

  void _setDays(int value) {
    final clamped = value.clamp(1, 3650);
    setState(() {
      _days = clamped;
      _daysCtrl.text = '$clamped';
      _syncQuotaFromDays();
    });
  }

  void _setManualQuota(double value) {
    final maxQ = _totalInUnit.toDouble().clamp(1.0, 999.0);
    final clamped = value.clamp(_unit == HifzScheduleUnit.pages ? 0.5 : 1.0, maxQ);
    setState(() {
      _manualDailyQuota = clamped;
      _days = HifzPlanScheduleMeta.computeDaysForQuota(
        totalCount: _totalInUnit,
        dailyQuota: clamped,
      );
      _daysCtrl.text = '$_days';
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final previewMeta = HifzPlanScheduleMeta(
      planId: 0,
      unit: _unit,
      targetDays: _computedDays,
      dailyQuota: _computedDailyQuota,
      totalPages: widget.totalPages,
      totalAyahs: widget.totalAyahs,
      dailyReminderEnabled: _reminderEnabled,
      reminderHour: _reminderHour,
      reminderMinute: _reminderMinute,
    );
    final endDate = DateTime.now().add(Duration(days: _computedDays));
    final endDateStr =
        '${toArabicDigits(endDate.year)}/${toArabicDigits(endDate.month.toString().padLeft(2, '0'))}/${toArabicDigits(endDate.day.toString().padLeft(2, '0'))}';

    final List<int> dayPresets = {
      7,
      14,
      30,
      if (widget.totalPages >= 20 && widget.totalPages <= 100 && widget.totalPages != 30)
        widget.totalPages,
      48,
      60,
      90,
    }.toList()
      ..sort();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppCard.border(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'جدولة خطة الحفظ',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.rangeTitle} • ${toArabicDigits(widget.totalPages)} صفحة · ${toArabicDigits(widget.totalAyahs)} آية',
                style: TextStyle(
                  fontSize: 12.5,
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 16),

              // 1. اختيار نظام الحفظ (صفحة أو آيات)
              Text(
                'نظام الحفظ اليومي',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<HifzScheduleUnit>(
                segments: const [
                  ButtonSegment(
                    value: HifzScheduleUnit.pages,
                    icon: Icon(Icons.menu_book_outlined, size: 17),
                    label: Text('بالصفحات'),
                  ),
                  ButtonSegment(
                    value: HifzScheduleUnit.ayahs,
                    icon: Icon(Icons.format_list_numbered_rtl_rounded, size: 17),
                    label: Text('بعدد الآيات'),
                  ),
                ],
                selected: {_unit},
                onSelectionChanged: (sel) {
                  setState(() {
                    _unit = sel.first;
                    _syncQuotaFromDays();
                  });
                },
              ),
              const SizedBox(height: 14),

              // 2. التبديل بين تحديد المدة الزمنية أو تحديد المقدار اليومي
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('تحديد المدة بالأيام')),
                      selected: _byDuration,
                      onSelected: (_) => setState(() => _byDuration = true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('تحديد الورد اليومي')),
                      selected: !_byDuration,
                      onSelected: (_) => setState(() {
                        _byDuration = false;
                        _syncQuotaFromDays();
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_byDuration) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in dayPresets)
                      ChoiceChip(
                        label: Text('${toArabicDigits(d)} يوم'),
                        selected: _days == d,
                        onSelected: (_) => _setDays(d),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'أو اكتب عدد الأيام لإتمام الحفظ:',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: onSurface.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _days > 1 ? () => _setDays(_days - 1) : null,
                    ),
                    SizedBox(
                      width: 68,
                      child: TextField(
                        controller: _daysCtrl,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 8),
                          suffixText: 'يوم',
                        ),
                        onChanged: (v) {
                          final parsed = int.tryParse(v.trim());
                          if (parsed != null && parsed > 0) {
                            setState(() {
                              _days = parsed.clamp(1, 3650);
                              _syncQuotaFromDays();
                            });
                          }
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: _days < 3650 ? () => _setDays(_days + 1) : null,
                    ),
                  ],
                ),
              ] else ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _unit == HifzScheduleUnit.pages
                      ? [
                          for (final p in const [0.5, 1.0, 2.0, 3.0, 5.0])
                            ChoiceChip(
                              label: Text(
                                p == 0.5
                                    ? 'نصف صفحة'
                                    : '${toArabicDigits(p.round())} صفحة',
                              ),
                              selected: (_manualDailyQuota - p).abs() < 0.05,
                              onSelected: (_) {
                                _quotaCtrl.text = p == p.roundToDouble()
                                    ? '${p.round()}'
                                    : '$p';
                                _setManualQuota(p);
                              },
                            ),
                        ]
                      : [
                          for (final a in const [3, 5, 7, 10, 15, 20])
                            ChoiceChip(
                              label: Text('${toArabicDigits(a)} آيات'),
                              selected: _manualDailyQuota.round() == a,
                              onSelected: (_) {
                                _quotaCtrl.text = '$a';
                                _setManualQuota(a.toDouble());
                              },
                            ),
                        ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _unit == HifzScheduleUnit.pages
                            ? 'أو اكتب عدد الصفحات يومياً:'
                            : 'أو اكتب عدد الآيات يومياً:',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: onSurface.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 82,
                      child: TextField(
                        controller: _quotaCtrl,
                        textAlign: TextAlign.center,
                        keyboardType: _unit == HifzScheduleUnit.pages
                            ? const TextInputType.numberWithOptions(decimal: true)
                            : TextInputType.number,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 8),
                          suffixText:
                              _unit == HifzScheduleUnit.pages ? 'ص' : 'آية',
                        ),
                        onChanged: (v) {
                          final parsed = double.tryParse(v.trim());
                          if (parsed != null && parsed > 0) {
                            _setManualQuota(parsed);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 14),

              // 3. بطاقة الملخص المحسوب لحظياً
              AppCard(
                padding: const EdgeInsets.all(14),
                borderColor: accent.withValues(alpha: 0.35),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.event_available_rounded, size: 18, color: accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'المطلوب حفظه يومياً: ${previewMeta.dailyQuotaLabel}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${previewMeta.equivalentLabel} • تُتِمّ الحفظ بإذن الله خلال ${toArabicDigits(_computedDays)} يوماً (بحلول $endDateStr)',
                      style: TextStyle(
                        fontSize: 12,
                        color: onSurface.withValues(alpha: 0.72),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // 4. ضبط التذكير اليومي بالحفظ
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'تذكير يومي بورد الحفظ',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        _reminderEnabled
                            ? 'يصلك إشعار يومي الساعة ${formatTimeOfDay(_reminderHour, _reminderMinute)}'
                            : 'بدون تذكير تلقائي لهذه الخطة',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: onSurface.withValues(alpha: 0.62),
                        ),
                      ),
                      value: _reminderEnabled,
                      activeThumbColor: accent,
                      onChanged: (v) => setState(() => _reminderEnabled = v),
                    ),
                    if (_reminderEnabled)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.access_time_rounded, size: 18),
                        title: Text(
                          'موعد التذكير: ${formatTimeOfDay(_reminderHour, _reminderMinute)}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        trailing: const Text(
                          'تغيير',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: _reminderHour,
                              minute: _reminderMinute,
                            ),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _reminderHour = picked.hour;
                              _reminderMinute = picked.minute;
                            });
                          }
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              FilledButton.icon(
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('اعتماد وبدء خطة الحفظ'),
                onPressed: () {
                  Navigator.of(context).pop(
                    HifzScheduleSetupResult(
                      unit: _unit,
                      targetDays: _computedDays,
                      dailyQuota: _computedDailyQuota,
                      dailyReminderEnabled: _reminderEnabled,
                      reminderHour: _reminderHour,
                      reminderMinute: _reminderMinute,
                    ),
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

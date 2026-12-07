import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../home/home_dashboard_data.dart' show homeDashboardDataProvider;
import '../../home/home_widget_sync.dart' show dispatchHomeWidgetSync;
import '../../notifications/adhan_notification_prefs.dart';
import '../../notifications/adhan_notification_service.dart';
import '../adhan_voices.dart' show adhanVoiceById;
import '../prayer_location_controller.dart' show rescheduleAdhanNotifications;
import '../prayer_times_service.dart';
import 'prayer_display_helpers.dart';
import 'prayer_voice_picker_sheet.dart';

/// ورقة ضبط إعدادات الصلاة المفردة بتصميم هُمَام الأندلسي (تعديل الوقت،
/// صوت المؤذن، التذكير قبل الأذان، والإقامة).
void showPrayerDetailBottomSheet(
  BuildContext context,
  WidgetRef ref,
  LocationPrefs prefs,
  PrayerMoment moment,
  DateTime time,
  List<PrayerMomentTime> dayTimes,
) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _PrayerDetailSheetContent(
      prefs: prefs,
      moment: moment,
      originalTime: time,
      dayTimes: dayTimes,
    ),
  );
}

class _PrayerDetailSheetContent extends ConsumerStatefulWidget {
  const _PrayerDetailSheetContent({
    required this.prefs,
    required this.moment,
    required this.originalTime,
    required this.dayTimes,
  });

  final LocationPrefs prefs;
  final PrayerMoment moment;
  final DateTime originalTime;
  final List<PrayerMomentTime> dayTimes;

  @override
  ConsumerState<_PrayerDetailSheetContent> createState() =>
      _PrayerDetailSheetContentState();
}

class _PrayerDetailSheetContentState
    extends ConsumerState<_PrayerDetailSheetContent> {
  late int _offset;
  late bool _adhanEnabled;
  late String _adhanMode; // 'adhan' or 'silent'
  late int _preAdhanMins;
  late bool _iqamahEnabled;
  late int _iqamahMins;
  bool _applyToAllPrayers = false;

  Timer? _longPressTimer;

  @override
  void initState() {
    super.initState();
    final userPrefs = ref.read(userPrefsProvider);
    final notifPrefs = ref.read(adhanNotificationPrefsProvider);

    _offset = userPrefs.prayerOffsetFor(widget.moment.name);
    _adhanEnabled = notifPrefs.effectivelyEnabled(widget.moment);
    _adhanMode = notifPrefs.notificationModeFor(widget.moment);
    if (_adhanMode == 'off' || _adhanMode == 'tone') {
      _adhanMode = 'adhan';
    }
    _preAdhanMins = userPrefs.preAdhanMinutesFor(widget.moment.name);
    _iqamahEnabled =
        userPrefs.iqamahNotificationEnabledFor(widget.moment.name);
    _iqamahMins = userPrefs.iqamahMinutesFor(widget.moment.name);
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    super.dispose();
  }

  void _resetToDefault() {
    setState(() {
      _offset = 0;
      _adhanEnabled = true;
      _adhanMode = 'adhan';
      _preAdhanMins = 10;
      _iqamahEnabled = true;
      _iqamahMins = widget.moment == PrayerMoment.fajr
          ? 20
          : (widget.moment == PrayerMoment.maghrib ? 10 : 15);
    });
  }

  void _startContinuousChange(int delta) {
    _changeOffset(delta);
    _longPressTimer?.cancel();
    _longPressTimer = Timer.periodic(const Duration(milliseconds: 120), (_) {
      _changeOffset(delta);
    });
  }

  void _stopContinuousChange() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  void _changeOffset(int delta) {
    setState(() {
      _offset = (_offset + delta).clamp(-120, 120);
    });
  }

  Future<void> _saveAndClose() async {
    final userPrefs = ref.read(userPrefsProvider);
    final notifPrefs = ref.read(adhanNotificationPrefsProvider);

    final prayersToUpdate = _applyToAllPrayers
        ? [
            PrayerMoment.fajr,
            PrayerMoment.dhuhr,
            PrayerMoment.asr,
            PrayerMoment.maghrib,
            PrayerMoment.isha,
          ]
        : [widget.moment];

    for (final m in prayersToUpdate) {
      if (!_applyToAllPrayers || m == widget.moment) {
        await userPrefs.setPrayerOffsetFor(m.name, _offset);
      }
      await notifPrefs.setNotificationModeFor(
        m,
        _adhanEnabled ? _adhanMode : 'off',
      );
      await userPrefs.setPreAdhanMinutesFor(m.name, _preAdhanMins);
      await userPrefs.setIqamahNotificationEnabledFor(m.name, _iqamahEnabled);
      await userPrefs.setIqamahMinutesFor(m.name, _iqamahMins);
    }

    ref.read(adhanNotificationVersionProvider.notifier).bump();
    if (widget.prefs.hasLocation) {
      unawaited(rescheduleAdhanNotifications(ref, widget.prefs));
      final dashboard = ref.read(homeDashboardDataProvider).asData?.value;
      if (dashboard != null) {
        final dayTimes = computeDayTimes(
          lat: widget.prefs.lat!,
          lon: widget.prefs.lon!,
          date: DateTime.now(),
          methodKey: widget.prefs.calculationMethod,
        );
        dispatchHomeWidgetSync(
          data: dashboard,
          dayTimes: dayTimes,
          accentId: userPrefs.accentColorId,
          userPrefs: userPrefs,
        );
      }
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(adhanNotificationVersionProvider);
    ref.watch(adhanVoiceVersionProvider);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final green = isDark ? AppColors.greenOnDark : AppColors.green;
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final currentVoiceId =
        ref.read(userPrefsProvider).adhanVoiceFor(widget.moment.name);
    final currentVoice = adhanVoiceById(currentVoiceId);

    final adjustedAdhanTime =
        widget.originalTime.add(Duration(minutes: _offset));
    final reminderTime = _preAdhanMins > 0
        ? adjustedAdhanTime.subtract(Duration(minutes: _preAdhanMins))
        : null;
    final iqamahTime = _iqamahEnabled
        ? adjustedAdhanTime.add(Duration(minutes: _iqamahMins))
        : null;

    final offsetLabel = _offset == 0
        ? 'بلا تعديل'
        : (_offset > 0
            ? '+${toArabicDigits(_offset)} دقيقة'
            : '${toArabicDigits(_offset)} دقيقة');

    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ترويسة أندلسية بهوية هُمَام
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: isDark
                        ? const [Color(0xFF132E27), AppColors.bgDark]
                        : const [AppColors.green, AppColors.greenDeep],
                  ),
                ),
                child: Column(
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.goldOnDark.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.goldOnDark.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Icon(
                            prayerMomentIcon(widget.moment),
                            color: AppColors.goldOnDark,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ضبط صلاة ${widget.moment.nameAr}',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'الوقت الفلكي الأصلي ${formatPrayerTime12h(widget.originalTime)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white.withValues(alpha: 0.78),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'استعادة الافتراضي',
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: AppColors.goldOnDark,
                            size: 21,
                          ),
                          onPressed: _resetToDefault,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // شريط الأوقات الأفقي السريع (التذكير · الأذان · الإقامة)
                    Row(
                      children: [
                        _MiniTimePill(
                          label: 'التذكير',
                          time: reminderTime != null
                              ? formatPrayerTime12h(reminderTime)
                              : 'معطّل',
                          highlight: false,
                        ),
                        const SizedBox(width: 8),
                        _MiniTimePill(
                          label: 'الأذان',
                          time: formatPrayerTime12h(adjustedAdhanTime),
                          highlight: true,
                        ),
                        const SizedBox(width: 8),
                        _MiniTimePill(
                          label: 'الإقامة',
                          time: iqamahTime != null
                              ? formatPrayerTime12h(iqamahTime)
                              : 'معطّلة',
                          highlight: false,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. بطاقة تعديل وقت الصلاة
                    AppCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'تقديم أو تأخير الأذان',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: onSurface,
                                ),
                              ),
                              Text(
                                offsetLabel,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _offset == 0 ? onSurface.withValues(alpha: 0.6) : green,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _StepCircleButton(
                                icon: Icons.add_rounded,
                                color: green,
                                onTap: () => _changeOffset(1),
                                onLongPressStart: (_) => _startContinuousChange(1),
                                onLongPressEnd: (_) => _stopContinuousChange(),
                              ),
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final d in [-5, 0, 5])
                                    InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => d == 0
                                          ? setState(() => _offset = 0)
                                          : _changeOffset(d),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? AppColors.surface2Dark
                                              : AppColors.paper2,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(
                                            color: AppCard.border(context),
                                          ),
                                        ),
                                        child: Text(
                                          d == 0
                                              ? 'أصلي'
                                              : (d > 0
                                                  ? '+${toArabicDigits(d)} د'
                                                  : '${toArabicDigits(d)} د'),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: onSurface.withValues(alpha: 0.8),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              _StepCircleButton(
                                icon: Icons.remove_rounded,
                                color: green,
                                onTap: () => _changeOffset(-1),
                                onLongPressStart: (_) => _startContinuousChange(-1),
                                onLongPressEnd: (_) => _stopContinuousChange(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 2. بطاقة تنبيه الأذان والتذكير قبله
                    AppCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'تنبيه الأذان',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: onSurface,
                                      ),
                                    ),
                                    Text(
                                      'إشعار دخول وقت الصلاة والتذكير قبله',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: onSurface.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch.adaptive(
                                value: _adhanEnabled,
                                onChanged: (v) =>
                                    setState(() => _adhanEnabled = v),
                              ),
                            ],
                          ),
                          if (_adhanEnabled) ...[
                            Divider(height: 18, color: AppCard.border(context)),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => showVoicePickerForMoment(
                                context,
                                ref,
                                widget.prefs,
                                widget.moment,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.record_voice_over_outlined,
                                      size: 18,
                                      color: green,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'المؤذن:',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: onSurface.withValues(alpha: 0.7),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        currentVoice.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: green,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.chevron_left_rounded,
                                      size: 18,
                                      color: green,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                _AlertModePill(
                                  icon: Icons.volume_up_rounded,
                                  label: 'أذان بصوت',
                                  selected: _adhanMode == 'adhan',
                                  accent: green,
                                  onTap: () =>
                                      setState(() => _adhanMode = 'adhan'),
                                ),
                                const SizedBox(width: 8),
                                _AlertModePill(
                                  icon: Icons.notifications_off_outlined,
                                  label: 'إشعار صامت',
                                  selected: _adhanMode == 'silent',
                                  accent: green,
                                  onTap: () =>
                                      setState(() => _adhanMode = 'silent'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final svc = AdhanNotificationService.instance;
                                  await svc.requestPermissions();
                                  await svc.scheduleTestAdhan(
                                    currentVoice.id,
                                    delaySeconds: 5,
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'سيصدح أذان تجربة (${currentVoice.label}) بعد ٥ ثوانٍ',
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                },
                                icon: Icon(
                                  Icons.notifications_active_outlined,
                                  size: 16,
                                  color: green,
                                ),
                                label: Text(
                                  'تجربة الأذان الآن (بعد ٥ ثوانٍ)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: green,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          Divider(height: 20, color: AppCard.border(context)),
                          Text(
                            'التذكير قبل الأذان',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: onSurface.withValues(alpha: 0.7),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final m in [0, 5, 10, 15, 20, 30])
                                _SelectionChip(
                                  label: m == 0
                                      ? 'بلا'
                                      : 'قبل ${toArabicDigits(m)} د',
                                  selected: _preAdhanMins == m,
                                  accent: green,
                                  onTap: () => setState(() => _preAdhanMins = m),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 3. بطاقة إشعار الإقامة
                    AppCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'إشعار الإقامة',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: onSurface,
                                      ),
                                    ),
                                    Text(
                                      'بعد الأذان بمدة تناسب مسجدك',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: onSurface.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch.adaptive(
                                value: _iqamahEnabled,
                                onChanged: (v) =>
                                    setState(() => _iqamahEnabled = v),
                              ),
                            ],
                          ),
                          if (_iqamahEnabled) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final m in [5, 10, 15, 20, 25, 30, 45])
                                  _SelectionChip(
                                    label: '${toArabicDigits(m)} د',
                                    selected: _iqamahMins == m,
                                    accent: green,
                                    onTap: () =>
                                        setState(() => _iqamahMins = m),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 4. تطبيق على بقية الصلوات
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(
                        () => _applyToAllPrayers = !_applyToAllPrayers,
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _applyToAllPrayers,
                            activeColor: green,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            onChanged: (v) =>
                                setState(() => _applyToAllPrayers = v ?? false),
                          ),
                          Expanded(
                            child: Text(
                              'تطبيق الأذان والتذكير والإقامة على بقية الصلوات',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),

                    // 5. بطاقة إرشاد البطارية
                    AppCard(
                      padding: EdgeInsets.zero,
                      borderColor: gold.withValues(alpha: 0.35),
                      onTap: () => showBatteryOptimizationDialog(context),
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.battery_alert_rounded,
                          color: gold,
                          size: 21,
                        ),
                        title: Text(
                          'ضمان دقة الأذان في الخلفية',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: onSurface,
                          ),
                        ),
                        subtitle: Text(
                          'إرشادات استثناء التطبيق من قيود توفير الطاقة',
                          style: TextStyle(
                            fontSize: 11,
                            color: onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_left_rounded, size: 20),
                      ),
                    ),
                    const SizedBox(height: 14),

                    AppPrimaryButton(
                      label: 'حفظ الإعدادات',
                      icon: Icons.check_rounded,
                      color: AppColors.green,
                      onPressed: _saveAndClose,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniTimePill extends StatelessWidget {
  const _MiniTimePill({
    required this.label,
    required this.time,
    required this.highlight,
  });

  final String label;
  final String time;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: highlight
              ? AppColors.goldOnDark.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlight
                ? AppColors.goldOnDark.withValues(alpha: 0.55)
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                color: highlight
                    ? AppColors.goldOnDark
                    : Colors.white.withValues(alpha: 0.72),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                time,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: highlight ? AppColors.goldOnDark : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepCircleButton extends StatelessWidget {
  const _StepCircleButton({
    required this.icon,
    required this.color,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressEnd,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final GestureLongPressStartCallback onLongPressStart;
  final GestureLongPressEndCallback onLongPressEnd;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      onLongPressStart: onLongPressStart,
      onLongPressEnd: onLongPressEnd,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: isDark ? AppColors.surface2Dark : AppColors.paper2,
          shape: BoxShape.circle,
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: color),
      ),
    );
  }
}

class _SelectionChip extends StatelessWidget {
  const _SelectionChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.green
              : (isDark ? AppColors.surface2Dark : AppColors.paper2),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? AppColors.green : AppCard.border(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
            color: selected ? Colors.white : onSurface,
          ),
        ),
      ),
    );
  }
}

class _AlertModePill extends StatelessWidget {
  const _AlertModePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.14)
                : (isDark ? AppColors.surface2Dark : AppColors.paper2),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? accent : AppCard.border(context),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? accent : onSurface.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                  color: selected ? accent : onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// نافذة إرشادية للمستخدم لضبط تحسين البطارية ومنع النظام من إيقاف الأذان في الخلفية
void showBatteryOptimizationDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final onSurface = Theme.of(ctx).colorScheme.onSurface;
      final accent = isDark ? AppColors.greenOnDark : AppColors.green;
      final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

      return AlertDialog(
        backgroundColor: AppCard.surface(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Icon(Icons.battery_alert_rounded, color: gold, size: 24),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'ضمان وصول الأذان في وقته',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'تقوم أنظمة أندرويد أحياناً بإيقاف عمل التطبيقات في الخلفية لتوفير البطارية، مما قد يؤخر صوت الأذان أو يمنعه.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: onSurface.withValues(alpha: 0.75),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'الخطوات الموصى بها لضمان دقة الأذان:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              _batteryStepItem(
                number: '١',
                title: 'إلغاء قيود البطارية',
                desc:
                    'من إعدادات الهاتف > التطبيقات > هُمَام > البطارية: اختر "غير مقيّد" (Unrestricted).',
                accent: accent,
                onSurface: onSurface,
              ),
              const SizedBox(height: 8),
              _batteryStepItem(
                number: '٢',
                title: 'السماح بالتشغيل التلقائي',
                desc:
                    'لهواتف شاومي وهواوي: فعّل "التشغيل التلقائي" (Autostart) لتطبيق هُمَام.',
                accent: accent,
                onSurface: onSurface,
              ),
              const SizedBox(height: 8),
              _batteryStepItem(
                number: '٣',
                title: 'قفل التطبيق في الخلفية',
                desc:
                    'افتح شاشة التطبيقات الأخيرة وثبّت بطاقة تطبيق هُمَام.',
                accent: accent,
                onSurface: onSurface,
              ),
            ],
          ),
        ),
        actions: [
          AppPrimaryButton(
            onPressed: () => Navigator.of(ctx).pop(),
            label: 'حسناً، فهمت',
          ),
        ],
      );
    },
  );
}

Widget _batteryStepItem({
  required String number,
  required String title,
  required String desc,
  required Color accent,
  required Color onSurface,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(
          number,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: accent,
          ),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(
              desc,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

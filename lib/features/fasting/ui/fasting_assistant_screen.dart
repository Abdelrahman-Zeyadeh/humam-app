import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/islamic_pattern.dart';
import '../../notifications/adhan_notification_prefs.dart';
import '../../notifications/adhan_notification_service.dart';
import '../../prayer/prayer_location_controller.dart';
import '../data/fasting_prefs.dart';
import '../models/fasting_day.dart';

/// شاشة مساعد صيام التطوع — إعادة تصميم حيوية وفلكية فاخرة:
/// - بطاقة الهيرو الفلكية لمنازل القمر وصيام الأيام البيض والسنن.
/// - تتبع استباقي لأيام الفضل وسجل صيامك السنوي.
/// - تنبيهات ذكية مجدولة لنية الصيام وساعة السحور.
class FastingAssistantScreen extends ConsumerStatefulWidget {
  const FastingAssistantScreen({super.key});

  @override
  ConsumerState<FastingAssistantScreen> createState() => _FastingAssistantScreenState();
}

class _FastingAssistantScreenState extends ConsumerState<FastingAssistantScreen> {
  List<FastingDay> _upcomingDays = FastingDay.getUpcomingFastingDays(daysAhead: 35);
  DateTime? _upcomingDaysForDate;
  Timer? _midnightTimer;
  bool _eveReminder = true;
  bool _suhoorReminder = true;
  int _qadaaTotal = 0;
  int _qadaaDone = 0;
  List<String> _qadaaPlanDates = [];
  String _qadaaPace = 'mon_thu';
  bool _showAllUpcoming = false;
  bool _notificationsExpanded = false;

  @override
  void initState() {
    super.initState();
    _refreshUpcoming();
    _scheduleMidnightRefresh();
    _loadSettings();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    super.dispose();
  }

  void _refreshUpcoming() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_upcomingDaysForDate == today) return;
    _upcomingDaysForDate = today;
    _upcomingDays = FastingDay.getUpcomingFastingDays(daysAhead: 35);
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(
      nextMidnight.difference(now) + const Duration(seconds: 1),
      () {
        if (!mounted) return;
        setState(_refreshUpcoming);
        _scheduleMidnightRefresh();
      },
    );
  }

  Future<void> _loadSettings() async {
    final notifPrefs = ref.read(adhanNotificationPrefsProvider);
    final fastingPrefs = ref.read(fastingPrefsProvider);
    final eve = notifPrefs.sunnahFastingEnabled;
    final suhoor = await fastingPrefs.isSuhoorReminderEnabled();
    final sp = await SharedPreferences.getInstance();
    final qTotal = sp.getInt('qadaa_fasting_total') ?? 0;
    final qDone = sp.getInt('qadaa_fasting_done') ?? 0;
    final qDates = sp.getStringList('qadaa_fasting_plan_dates') ?? [];
    final qPace = sp.getString('qadaa_fasting_pace') ?? 'mon_thu';
    if (mounted) {
      setState(() {
        _eveReminder = eve;
        _suhoorReminder = suhoor;
        _qadaaTotal = qTotal;
        _qadaaDone = qDone;
        _qadaaPlanDates = qDates;
        _qadaaPace = qPace;
      });
    }
  }

  Future<void> _incrementQadaa() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _qadaaDone++;
      if (_qadaaTotal < _qadaaDone) _qadaaTotal = _qadaaDone;
    });
    final sp = await SharedPreferences.getInstance();
    await sp.setInt('qadaa_fasting_done', _qadaaDone);
    await sp.setInt('qadaa_fasting_total', _qadaaTotal);
  }

  List<String> _generateQadaaSchedule(int remainingDays, String pace) {
    if (remainingDays <= 0) return const [];
    final result = <String>[];
    var cursor = DateTime.now().add(const Duration(days: 1));
    var safety = 0;
    while (result.length < remainingDays && safety < 400) {
      safety++;
      final wd = cursor.weekday; // 1=Mon, 4=Thu, 6=Sat
      final matches = switch (pace) {
        'consecutive' => true,
        'three_weekly' => wd == DateTime.saturday || wd == DateTime.monday || wd == DateTime.thursday,
        _ => wd == DateTime.monday || wd == DateTime.thursday,
      };
      if (matches) {
        result.add('${cursor.year}/${cursor.month}/${cursor.day}');
      }
      cursor = cursor.add(const Duration(days: 1));
    }
    return result;
  }

  Future<void> _editQadaaDialog() async {
    final ctrl = TextEditingController(text: _qadaaTotal > 0 ? '$_qadaaTotal' : '');
    final doneCtrl = TextEditingController(text: '$_qadaaDone');
    var pace = _qadaaPace;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppCard.surface(ctx),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('جدولة وضبط أيام القضاء', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'إجمالي الأيام المطلوب قضاؤها',
                    hintText: 'مثال: 6',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: doneCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الأيام التي قضيتها حتى الآن',
                    hintText: 'مثال: 2',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: pace,
                  decoration: const InputDecoration(
                    labelText: 'توزيع وجدولة الأيام المتبقية',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'mon_thu', child: Text('الإثنين والخميس أسبوعياً')),
                    DropdownMenuItem(value: 'three_weekly', child: Text('السبت والإثنين والخميس')),
                    DropdownMenuItem(value: 'consecutive', child: Text('أيام متتالية بدءاً من الغد')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => pace = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.green,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final newTotal = (int.tryParse(ctrl.text.trim()) ?? 0).clamp(0, 365);
                final rawDone = (int.tryParse(doneCtrl.text.trim()) ?? 0).clamp(0, 365);
                final newDone = rawDone > newTotal ? newTotal : rawDone;
                final remaining = (newTotal - newDone).clamp(0, 365);
                final plan = _generateQadaaSchedule(remaining, pace);
                setState(() {
                  _qadaaTotal = newTotal;
                  _qadaaDone = newDone;
                  _qadaaPace = pace;
                  _qadaaPlanDates = plan;
                });
                final sp = await SharedPreferences.getInstance();
                await sp.setInt('qadaa_fasting_total', newTotal);
                await sp.setInt('qadaa_fasting_done', newDone);
                await sp.setString('qadaa_fasting_pace', pace);
                await sp.setStringList('qadaa_fasting_plan_dates', plan);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('حفظ وجدولة'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    doneCtrl.dispose();
  }

  Color get _primaryColor => Theme.of(context).colorScheme.primary;

  @override
  Widget build(BuildContext context) {
    ref.watch(fastingVersionProvider);
    _refreshUpcoming();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final todayHijri = HijriCalendar.now();
    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;

    final nextFastingDay = _upcomingDays.isNotEmpty ? _upcomingDays.first : null;

    return Scaffold(
      appBar: GradientAppBar(
        title: 'مساعد صيام التطوع',
        centerTitle: true,
        colors: isDark
            ? const [AppColors.tealDeep, AppColors.greenDeep]
            : const [AppColors.tealDeep, AppColors.greenMid],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            // 1. حديث فضل صيام التطوع في الأعلى
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF162721), Color(0xFF101D18)]
                      : const [Color(0xFFFFFBF0), Color(0xFFF7EED8)],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: goldColor.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.format_quote_rounded, size: 18, color: goldColor),
                      const SizedBox(width: 6),
                      Text(
                        'فضل صيام التطوع',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: goldColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'قال رسول الله ﷺ: «مَنْ صَامَ يَوْمًا فِي سَبِيلِ اللَّهِ، بَاعَدَ اللَّهُ وَجْهَهُ عَنِ النَّارِ سَبْعِينَ خَرِيفًا»\n[متفق عليه]',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, height: 1.6, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. جدول صيام السنن للأيام القادمة بالأعلى
            Row(
              children: [
                Icon(Icons.calendar_month_rounded, size: 18, color: goldColor),
                const SizedBox(width: 8),
                Text(
                  'جدول صيام السنن للأيام القادمة',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final day in _showAllUpcoming ? _upcomingDays : _upcomingDays.take(3))
              _buildFastingDayCard(context, day, isDark, goldColor),
            if (_upcomingDays.length > 3) ...[
              const SizedBox(height: 4),
              Center(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: goldColor.withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  onPressed: () => setState(() => _showAllUpcoming = !_showAllUpcoming),
                  icon: Icon(
                    _showAllUpcoming ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    color: goldColor,
                    size: 18,
                  ),
                  label: Text(
                    _showAllUpcoming
                        ? 'عرض أيام أقل'
                        : 'عرض بقية الأيام القادمة (${_upcomingDays.length - 3} أيام أخرى)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: goldColor,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),

            // 3. بطاقة الهيرو الفلكية ومنازل القمر والأيام البيض
            _buildCelestialHeroCard(context, todayHijri, nextFastingDay, now, isDark, goldColor),
            const SizedBox(height: 16),
            _buildWhiteDaysStrip(context, todayHijri, isDark, goldColor),
            const SizedBox(height: 16),

            // 4. إعدادات التنبيهات الذكية المتعددة (قابلة للطي)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppCard.surface(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: goldColor.withValues(alpha: isDark ? 0.22 : 0.25),
                  width: 1,
                ),
              ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => setState(() => _notificationsExpanded = !_notificationsExpanded),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: goldColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.notifications_active_outlined,
                            size: 16,
                            color: goldColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'التنبيهات الذكية لصيام التطوع',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : const Color(0xFF1C2B3A),
                                ),
                              ),
                              Text(
                                _eveReminder && _suhoorReminder
                                    ? 'تنبيه المساء والسحور مفعّلان'
                                    : (_eveReminder || _suhoorReminder ? 'أحد التنبيهين مفعّل' : 'التنبيهات متوقفة'),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          _notificationsExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                          color: goldColor,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_notificationsExpanded) ...[
                  const SizedBox(height: 8),
                  Divider(
                    height: 1,
                    color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'تذكير النية مساء اليوم السابق',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'تنبيه الساعة 08:30 م لتجهيز نية الصيام والسحور المبارك',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                    value: _eveReminder,
                    activeThumbColor: isDark ? goldColor : _primaryColor,
                    onChanged: (val) async {
                      setState(() => _eveReminder = val);
                      await ref.read(adhanNotificationPrefsProvider).setSunnahFastingEnabled(val);
                      await ref.read(fastingPrefsProvider).setEveReminderEnabled(val);
                      final userPrefs = ref.read(userPrefsProvider);
                      final fHour = userPrefs.reminderHourFor('sunnah_fasting_hour') ?? 20;
                      final fMin = userPrefs.reminderMinuteFor('sunnah_fasting_hour');
                      await AdhanNotificationService.instance.scheduleFastingReminders(
                        enabled: val,
                        hour: fHour,
                        minute: fMin,
                      );
                      ref.read(adhanNotificationVersionProvider.notifier).bump();
                    },
                  ),
                  Divider(
                    height: 1,
                    color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'تنبيه وقت السحور والإمساك',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'تنبيه قبل أذان الفجر بـ ١٠ دقائق — خلال رمضان وأيام الصيام',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                    value: _suhoorReminder,
                    activeThumbColor: isDark ? goldColor : _primaryColor,
                    onChanged: (val) async {
                      setState(() => _suhoorReminder = val);
                      await ref.read(fastingPrefsProvider).setSuhoorReminderEnabled(val);
                      try {
                        await rescheduleAdhanNotifications(
                          ref,
                          ref.read(locationPrefsProvider),
                        );
                      } catch (e) {
                        debugPrint('إعادة جدولة تذكير السحور تعذّرت: $e');
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          // بطاقة متابعة صيام القضاء والكفارات
          _buildQadaaTrackerCard(context, isDark, goldColor),
          const SizedBox(height: 18),

          // بطاقة دعاء الإفطار المأثور
          _buildIftarDuaCard(context, isDark, goldColor),
        ],
      ),
      ),
    );
  }

  Widget _buildCelestialHeroCard(
    BuildContext context,
    HijriCalendar todayHijri,
    FastingDay? nextFastingDay,
    DateTime now,
    bool isDark,
    Color goldColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF132E27), Color(0xFF0B1915)]
              : const [Color(0xFF104A3E), Color(0xFF0A2B24)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: goldColor.withValues(alpha: 0.4),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
            blurRadius: 18,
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: goldColor.withValues(alpha: 0.4),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  '${todayHijri.hDay} ${todayHijri.longMonthName} ${todayHijri.hYear} هـ',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: goldColor,
                  ),
                ),
              ),
              FutureBuilder<int>(
                future: ref.read(fastingPrefsProvider).totalFastsThisYear(),
                builder: (ctx, snap) => Row(
                  children: [
                    Icon(Icons.stars_rounded, size: 16, color: goldColor),
                    const SizedBox(width: 4),
                    Text(
                      'صمت ${snap.data ?? 0} يوماً هذا العام',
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
          const SizedBox(height: 16),

          if (nextFastingDay != null) ...[
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: goldColor.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: goldColor.withValues(alpha: 0.4),
                      width: 1,
                    ),
                  ),
                  child: const Text('🌙', style: TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nextFastingDay.isToday
                            ? 'اليوم: ${nextFastingDay.title}'
                            : (nextFastingDay.isTomorrow
                                ? 'غداً: ${nextFastingDay.title}'
                                : 'الصيام القادم: ${nextFastingDay.title}'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        nextFastingDay.description,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.12)),
          const SizedBox(height: 14),

          // تسجيل صيام اليوم التفاعلي
          FutureBuilder<bool>(
            future: ref.read(fastingPrefsProvider).isFasted(now),
            builder: (context, snap) {
              final isFasted = snap.data ?? false;
              return InkWell(
                onTap: () async {
                  await ref.read(fastingPrefsProvider).toggleFast(now);
                  ref.read(fastingVersionProvider.notifier).bump();
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: isFasted
                        ? goldColor.withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isFasted
                          ? goldColor
                          : Colors.white.withValues(alpha: 0.2),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isFasted ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                        color: isFasted ? goldColor : Colors.white70,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isFasted ? 'تقبل الله صيامك اليوم ✓' : 'أنا صائم اليوم (اضغط للتسجيل)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: isFasted ? goldColor : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWhiteDaysStrip(
    BuildContext context,
    HijriCalendar todayHijri,
    bool isDark,
    Color goldColor,
  ) {
    final currentDay = todayHijri.hDay;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2A) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: goldColor.withValues(alpha: isDark ? 0.22 : 0.25),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('🌕', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              Text(
                'الأيام البيض لشهر ${todayHijri.longMonthName}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF1C2B3A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _LunarPill(dayNum: 13, label: '١٣ من الشهر', currentDay: currentDay, isDark: isDark),
              const SizedBox(width: 8),
              _LunarPill(dayNum: 14, label: '١٤ قمر كامل', currentDay: currentDay, isDark: isDark, isFullMoon: true),
              const SizedBox(width: 8),
              _LunarPill(dayNum: 15, label: '١٥ من الشهر', currentDay: currentDay, isDark: isDark),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFastingDayCard(
    BuildContext context,
    FastingDay day,
    bool isDark,
    Color goldColor,
  ) {
    final dayNames = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    final dayName = dayNames[day.date.weekday - 1];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2A) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: day.isToday
              ? (isDark ? goldColor : _primaryColor)
              : (isDark ? Colors.white.withValues(alpha: 0.08) : AppColors.line),
          width: day.isToday ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: FutureBuilder<bool>(
        future: ref.read(fastingPrefsProvider).isFasted(day.date),
        builder: (context, snap) {
          final isFasted = snap.data ?? false;

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: (isDark ? goldColor : _primaryColor).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: (isDark ? goldColor : _primaryColor).withValues(alpha: 0.25),
                  width: 0.8,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${day.hijriDate.hDay}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: isDark ? goldColor : _primaryColor,
                      height: 1,
                    ),
                  ),
                  Text(
                    day.hijriDate.longMonthName.split(' ').first,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: isDark ? goldColor : _primaryColor,
                    ),
                  ),
                ],
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    '$dayName • ${day.title}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: day.isToday
                          ? (isDark ? goldColor : _primaryColor)
                          : null,
                    ),
                  ),
                ),
                if (day.isToday) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: (isDark ? goldColor : _primaryColor).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'اليوم',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: isDark ? goldColor : _primaryColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Text(
              '${day.date.day}/${day.date.month}/${day.date.year} م • ${day.description}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            trailing: IconButton(
              icon: Icon(
                isFasted ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
                color: isFasted
                    ? (isDark ? goldColor : const Color(0xFF2E7D32))
                    : Colors.grey.withValues(alpha: 0.4),
                size: 24,
              ),
              tooltip: 'تسجيل الصيام',
              onPressed: () async {
                await ref.read(fastingPrefsProvider).toggleFast(day.date);
                ref.read(fastingVersionProvider.notifier).bump();
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildQadaaTrackerCard(BuildContext context, bool isDark, Color goldColor) {
    final progress = _qadaaTotal > 0 ? (_qadaaDone / _qadaaTotal).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF132E27) : const Color(0xFFE8F5F1),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFF1B8A72).withValues(alpha: isDark ? 0.4 : 0.3),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Icon(Icons.assignment_turned_in_rounded, color: Color(0xFF1B8A72), size: 20),
                  SizedBox(width: 8),
                  Text(
                    'متابعة صيام القضاء والكفارات',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              InkWell(
                onTap: _editQadaaDialog,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    children: const [
                      Icon(Icons.edit_outlined, size: 14, color: Color(0xFF1B8A72)),
                      SizedBox(width: 3),
                      Text('تعديل', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1B8A72))),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _qadaaTotal == 0
                    ? 'لم تحدد أيام قضاء بعد'
                    : 'قضيت $_qadaaDone من $_qadaaTotal يوماً (${(_qadaaTotal - _qadaaDone).clamp(0, 999)} متبقٍ)',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              if (_qadaaTotal > 0 && _qadaaDone >= _qadaaTotal)
                const Text('أتممت القضاء بفضل الله', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1B8A72))),
            ],
          ),
          if (_qadaaPlanDates.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in _qadaaPlanDates.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B8A72).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      d,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF1B8A72)),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: isDark ? Colors.white12 : Colors.black12,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF1B8A72)),
              minHeight: 7,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _incrementQadaa,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('سجّل صيام يوم قضاء اليوم'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B8A72),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIftarDuaCard(BuildContext context, bool isDark, Color goldColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A12) : const Color(0xFFFFFDF7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: goldColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wb_twilight_rounded, color: goldColor, size: 20),
              const SizedBox(width: 6),
              Text(
                'دعاء الصائم المأثور عند الإفطار',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: goldColor),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '«ذَهَبَ الظَّمَأُ، وَابْتَلَّتِ الْعُرُوقُ، وَثَبَتَ الأَجْرُ إِنْ شَاءَ اللَّهُ»',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 18,
              height: 1.8,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '[رواه أبو داود وحسنه الألباني]',
            style: TextStyle(fontSize: 10.5, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),
          ),
        ],
      ),
    );
  }
}

class _LunarPill extends StatelessWidget {
  const _LunarPill({
    required this.dayNum,
    required this.label,
    required this.currentDay,
    required this.isDark,
    this.isFullMoon = false,
  });

  final int dayNum;
  final String label;
  final int currentDay;
  final bool isDark;
  final bool isFullMoon;

  @override
  Widget build(BuildContext context) {
    final isPassed = currentDay > dayNum;
    final isToday = currentDay == dayNum;
    final primaryColor = Theme.of(context).colorScheme.primary;

    const goldColor = Color(0xFFFFD67A);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: isToday
              ? (isDark ? const Color(0xFF1B3B52) : const Color(0xFFE8F4F0))
              : (isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF7F8FA)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isToday
                ? (isDark ? goldColor : primaryColor)
                : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Column(
          children: [
            Icon(
              isFullMoon ? Icons.brightness_7_rounded : Icons.brightness_3_rounded,
              size: 18,
              color: isToday ? (isDark ? goldColor : primaryColor) : goldColor,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                color: isToday
                    ? (isDark ? goldColor : primaryColor)
                    : (isPassed ? Colors.grey : null),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

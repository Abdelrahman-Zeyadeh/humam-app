import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/islamic_pattern.dart';
import '../../notifications/adhan_notification_prefs.dart';
import '../../auth/cloud_sync_service.dart';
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
    ref.watch(excusedModeVersionProvider);
    final isExcused = ref.watch(userPrefsProvider).excusedModeEnabled;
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
            ? const [AppColors.greenDeep, AppColors.bgDark]
            : const [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            if (isExcused) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: themeAccent(context).withValues(alpha: isDark ? 0.16 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: themeAccent(context).withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.spa_rounded, color: themeAccent(context), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'وضع العذر الشرعي مفعّل — تنبيهات ومطالبة الصيام متوقفة مؤقتاً مع الحفاظ على سلاسل الالتزام، والأذكار والتسبيح متاحة كالمعتاد.',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.45,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.82),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            // 1. حديث فضل صيام التطوع في الصدارة
            _buildVirtueHadithCard(context, isDark, goldColor),
            const SizedBox(height: 12),

            // 2. بطاقة اليوم الهجري والصيام القادم وتسجيل صيام اليوم
            _buildCelestialHeroCard(context, todayHijri, nextFastingDay, now, isDark, goldColor),
            const SizedBox(height: 14),

            // 3. جدول صيام السنن للأيام القادمة
            Row(
              children: [
                Icon(Icons.calendar_month_rounded, size: 18, color: goldColor),
                const SizedBox(width: 8),
                Text(
                  'أقرب أيام الصيام القادمة',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final day in _showAllUpcoming ? _upcomingDays : _upcomingDays.take(3))
              _buildFastingDayCard(context, day, isDark, goldColor),
            if (_upcomingDays.length > 3) ...[
              const SizedBox(height: 2),
              Center(
                child: TextButton.icon(
                  onPressed: () => setState(() => _showAllUpcoming = !_showAllUpcoming),
                  icon: Icon(
                    _showAllUpcoming ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    color: goldColor,
                    size: 18,
                  ),
                  label: Text(
                    _showAllUpcoming
                        ? 'عرض أيام أقل'
                        : 'عرض المزيد (${toArabicDigits(_upcomingDays.length - 3)} أيام)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: goldColor,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),

            // 4. الأيام البيض
            _buildWhiteDaysStrip(context, todayHijri, isDark, goldColor),
            const SizedBox(height: 12),

            // 5. إعدادات التنبيهات الذكية (قابلة للطي)
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              borderColor: goldColor.withValues(alpha: isDark ? 0.22 : 0.25),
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
                                  color: Theme.of(context).colorScheme.onSurface,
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
                    color: AppCard.border(context),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'تذكير النية مساء اليوم السابق',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'تنبيه الساعة ${toArabicDigits("08:30")} م لتجهيز نية الصيام والسحور',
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
                      try {
                        await AdhanNotificationService.instance.scheduleFastingReminders(
                          enabled: val,
                          hour: fHour,
                          minute: fMin,
                        );
                      } catch (e) {
                        debugPrint('فشل جدولة تذكير الصيام: $e');
                      }
                      ref.read(adhanNotificationVersionProvider.notifier).bump();
                    },
                  ),
                  Divider(
                    height: 1,
                    color: AppCard.border(context),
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
          const SizedBox(height: 14),

          // 6. بطاقة متابعة صيام القضاء والكفارات
          _buildQadaaTrackerCard(context, isDark, goldColor),
          const SizedBox(height: 14),

          // 7. بطاقة دعاء الإفطار المأثور
          _buildIftarDuaCard(context, isDark, goldColor),
        ],
      ),
      ),
    );
  }

  Widget _buildVirtueHadithCard(BuildContext context, bool isDark, Color goldColor) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      borderColor: goldColor.withValues(alpha: isDark ? 0.28 : 0.34),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: goldColor,
                  size: 15,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'فضل صيام التطوع',
                  style: TextStyle(
                    color: onSurface,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'متفق عليه',
                  style: TextStyle(
                    color: goldColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'عَنْ أَبِي سَعِيدٍ الْخُدْرِيِّ رضي الله عنه قَالَ: قَالَ رَسُولُ اللَّهِ صلى الله عليه وسلم:\n'
            '«مَنْ صَامَ يَوْماً فِي سَبِيلِ اللَّهِ، بَعَّدَ اللَّهُ وَجْهَهُ عَنِ النَّارِ سَبْعِينَ خَرِيفاً»',
            textDirection: TextDirection.rtl,
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.88),
              fontSize: 13,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'رواه البخاري (٢٨٤٠) ومسلم (١١٥٣)',
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.5),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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
      child: Stack(
        children: [
          PositionedDirectional(
            top: -36,
            start: -32,
            child: IslamicRosetteWatermark(
              size: 118,
              color: goldColor,
              opacity: 0.055,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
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
                    '${toArabicDigits(todayHijri.hDay)} ${todayHijri.longMonthName} ${toArabicDigits(todayHijri.hYear)} هـ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: goldColor,
                    ),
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
                      'صمت ${toArabicDigits(snap.data ?? 0)} يوماً هذا العام',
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
                  child: Icon(Icons.nights_stay_rounded, color: goldColor, size: 22),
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
                      Flexible(
                        child: Text(
                          isFasted ? 'تقبل الله صيامك اليوم' : 'أنا صائم اليوم (اضغط للتسجيل)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: isFasted ? goldColor : Colors.white,
                          ),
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
    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: goldColor.withValues(alpha: isDark ? 0.22 : 0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.brightness_4_rounded, size: 17, color: goldColor),
              const SizedBox(width: 7),
              Text(
                'الأيام البيض لشهر ${todayHijri.longMonthName}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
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

    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      borderColor: day.isToday
          ? (isDark ? goldColor : _primaryColor)
          : AppCard.border(context),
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
                    toArabicDigits(day.hijriDate.hDay),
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
              '${toArabicDigits(day.date.day)}/${toArabicDigits(day.date.month)}/${toArabicDigits(day.date.year)} م • ${day.description}',
              maxLines: 2,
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
                ref.read(cloudSyncControllerProvider.notifier).scheduleDebouncedSync();
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildQadaaTrackerCard(BuildContext context, bool isDark, Color goldColor) {
    final progress = _qadaaTotal > 0 ? (_qadaaDone / _qadaaTotal).clamp(0.0, 1.0) : 0.0;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;
    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: accent.withValues(alpha: isDark ? 0.35 : 0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.assignment_turned_in_rounded, color: accent, size: 20),
                  const SizedBox(width: 8),
                  const Text(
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
                    children: [
                      Icon(Icons.edit_outlined, size: 14, color: accent),
                      const SizedBox(width: 3),
                      Text(
                        'تعديل',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: accent),
                      ),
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
                    : 'قضيت ${toArabicDigits(_qadaaDone)} من ${toArabicDigits(_qadaaTotal)} يوماً (${toArabicDigits((_qadaaTotal - _qadaaDone).clamp(0, 999))} متبقٍ)',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              if (_qadaaTotal > 0 && _qadaaDone >= _qadaaTotal)
                Text(
                  'أتممت القضاء بفضل الله',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: accent),
                ),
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
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      toArabicDigits(d),
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: accent),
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
              backgroundColor: isDark ? AppColors.lineDark : AppColors.line,
              valueColor: AlwaysStoppedAnimation(accent),
              minHeight: 7,
            ),
          ),
          const SizedBox(height: 12),
          AppPrimaryButton(
            onPressed: _incrementQadaa,
            icon: Icons.add_rounded,
            label: 'سجّل صيام يوم قضاء اليوم',
          ),
        ],
      ),
    );
  }

  Widget _buildIftarDuaCard(BuildContext context, bool isDark, Color goldColor) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: goldColor.withValues(alpha: 0.35),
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
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: isToday
              ? (isDark ? AppColors.surface2Dark : AppColors.tealSoft)
              : (isDark ? AppColors.bgDark : AppColors.paper2),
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

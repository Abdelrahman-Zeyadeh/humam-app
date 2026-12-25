import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/islamic_pattern.dart';
import 'prayer_times_service.dart';

String _dayAbbr(int weekday) {
  return switch (weekday) {
    DateTime.thursday => 'خم',
    DateTime.friday => 'جم',
    DateTime.saturday => 'سب',
    DateTime.sunday => 'أح',
    DateTime.monday => 'إث',
    DateTime.tuesday => 'ثل',
    DateTime.wednesday => 'أر',
    _ => '',
  };
}

class _PrayerItemDef {
  const _PrayerItemDef({required this.key, required this.label});
  final String key;
  final String label;
}

const _kPrayersList = [
  _PrayerItemDef(key: 'fajr', label: 'الفجر'),
  _PrayerItemDef(key: 'dhuhr', label: 'الظهر'),
  _PrayerItemDef(key: 'asr', label: 'العصر'),
  _PrayerItemDef(key: 'maghrib', label: 'المغرب'),
  _PrayerItemDef(key: 'isha', label: 'العشاء'),
];

class PrayerStatusColors {
  static const Color masjid = AppColors.green;
  static const Color jamaah = Color(0xFF2B8C82);
  static const Color onTime = AppColors.goldDeep;
  static const Color qadaa = Color(0xFFC9A24B);
  static const Color missed = Color(0xFFD64545);
}

/// شاشة إحصائيات وتقارير الصلاة (اليوم / الأسبوع / الشهر) بهوية v2 الأندلسية
class PrayerAnalyticsScreen extends ConsumerStatefulWidget {
  const PrayerAnalyticsScreen({super.key});

  @override
  ConsumerState<PrayerAnalyticsScreen> createState() =>
      _PrayerAnalyticsScreenState();
}

class _PrayerAnalyticsScreenState extends ConsumerState<PrayerAnalyticsScreen> {
  int _selectedTab = 1; // 0: اليوم, 1: الأسبوع, 2: الشهر
  int _reloadKey = 0;

  String _formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTime _logicalNow() {
    final loc = ref.read(locationPrefsProvider);
    return prayerLogicalDay(
      lat: loc.lat,
      lon: loc.lon,
      methodKey: loc.calculationMethod,
    );
  }

  Future<Map<String, Map<String, String>>> _loadHistory(int days) async {
    final sp = await SharedPreferences.getInstance();
    final Map<String, Map<String, String>> history = {};
    final now = _logicalNow();

    for (int i = 0; i < days; i++) {
      final dt = now.subtract(Duration(days: i));
      final dateKey = _formatDateKey(dt);
      final Map<String, String> dayData = {};

      for (final p in _kPrayersList) {
        final val = sp.getString('prayer_perf_${p.key}_$dateKey');
        if (val != null) {
          dayData[p.key] = val;
        }
      }
      history[dateKey] = dayData;
    }
    return history;
  }

  int _calculateStreak(Map<String, Map<String, String>> history) {
    final now = _logicalNow();
    int streak = 0;
    for (int i = 0; i < 60; i++) {
      final dt = now.subtract(Duration(days: i));
      final key = _formatDateKey(dt);
      final dayMap = history[key];
      if (dayMap != null && dayMap.isNotEmpty) {
        streak++;
      } else {
        if (i == 0) continue;
        break;
      }
    }
    return streak;
  }

  String _encouragementForRate(int rate, int totalPerformed) {
    if (totalPerformed == 0) {
      return 'ابدأ بتسجيل صلواتك لتظهر مؤشرات المواظبة والانتظام هنا.';
    }
    if (rate >= 90) {
      return 'ثبات مبارك! محافظتك على الصلوات سبب للبركة والطمأنينة.';
    }
    if (rate >= 60) {
      return 'أداء طيب ومستمر؛ داوم على الفرائض في أول وقتها.';
    }
    return 'بداية طيبة؛ كل صلاة تحافظ عليها تقرّبك وتثبّت خطاك.';
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBorder = AppCard.border(context);

    final daysCount = switch (_selectedTab) {
      0 => 1,
      1 => 7,
      _ => 30,
    };

    return Scaffold(
      appBar: GradientAppBar(
        title: 'إحصاءات الصلوات',
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), AppColors.bgDark]
            : const [AppColors.green, AppColors.greenDeep],
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'تحديث',
            onPressed: () => setState(() => _reloadKey++),
          ),
        ],
      ),
      body: IslamicPatternBackground(
        child: FutureBuilder<Map<String, Map<String, String>>>(
          key: ValueKey('analytics_history_${_selectedTab}_$_reloadKey'),
          future: _loadHistory(60),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LoadingState(label: 'جارٍ تحميل سجل الصلوات…');
            }

            final history = snapshot.data ?? {};
            final now = _logicalNow();

            int totalPerformed = 0;
            int onTimeOrMosqueCount = 0;

            final Map<String, Map<String, int>> prayerStats = {
              for (final p in _kPrayersList)
                p.key: {
                  'masjid': 0,
                  'jamaah': 0,
                  'on_time': 0,
                  'qadaa': 0,
                  'missed': 0,
                  'total': 0,
                },
            };

            for (int i = 0; i < daysCount; i++) {
              final dt = now.subtract(Duration(days: i));
              final dateKey = _formatDateKey(dt);
              final dayData = history[dateKey] ?? {};

              for (final p in _kPrayersList) {
                final status = dayData[p.key];
                if (status == 'missed') {
                  prayerStats[p.key]!['missed'] =
                      (prayerStats[p.key]!['missed'] ?? 0) + 1;
                } else if (status != null) {
                  totalPerformed++;
                  prayerStats[p.key]!['total'] =
                      (prayerStats[p.key]!['total'] ?? 0) + 1;

                  if (status == 'masjid') {
                    onTimeOrMosqueCount++;
                    prayerStats[p.key]!['masjid'] =
                        (prayerStats[p.key]!['masjid'] ?? 0) + 1;
                  } else if (status == 'jamaah') {
                    onTimeOrMosqueCount++;
                    prayerStats[p.key]!['jamaah'] =
                        (prayerStats[p.key]!['jamaah'] ?? 0) + 1;
                  } else if (status == 'on_time') {
                    onTimeOrMosqueCount++;
                    prayerStats[p.key]!['on_time'] =
                        (prayerStats[p.key]!['on_time'] ?? 0) + 1;
                  } else if (status == 'qadaa') {
                    prayerStats[p.key]!['qadaa'] =
                        (prayerStats[p.key]!['qadaa'] ?? 0) + 1;
                  }
                }
                // لا نحسب الأيام التي لم تُسجَّل (مثل ما قبل تثبيت التطبيق)
                // كصلوات فائتة — فقط المسجَّل صراحة كـ 'missed'.
              }
            }

            final totalTargetPrayers = daysCount * 5;
            final performanceRate = totalTargetPrayers > 0
                ? ((totalPerformed / totalTargetPrayers) * 100).round()
                : 0;
            final streakDays = _calculateStreak(history);

            final glanceTitle = switch (_selectedTab) {
              0 => 'يومك في لمحة',
              1 => 'أسبوعك في لمحة',
              _ => 'شهرك في لمحة',
            };

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSegmentedTab(context, isDark),
                  const SizedBox(height: 14),
                  _buildGlanceCard(
                    glanceTitle: glanceTitle,
                    totalPerformed: totalPerformed,
                    totalTarget: totalTargetPrayers,
                    performanceRate: performanceRate,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'أداء الصلوات',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildPerformanceMetricsCard(
                    performanceRate: performanceRate,
                    streakDays: streakDays,
                    onTimeCount: onTimeOrMosqueCount,
                    cardBorder: cardBorder,
                    onSurface: onSurface,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _selectedTab == 2
                        ? 'تقويم الصلوات (آخر ٣٠ يوماً)'
                        : 'تقويم الصلوات (آخر ٧ أيام)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildCalendarCard(
                    history: history,
                    calendarDaysCount: _selectedTab == 2 ? 30 : 7,
                    cardBorder: cardBorder,
                    onSurface: onSurface,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'تفاصيل الصلوات الخمس',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildDetailsCard(
                    prayerStats: prayerStats,
                    daysCount: daysCount,
                    cardBorder: cardBorder,
                    onSurface: onSurface,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSegmentedTab(BuildContext context, bool isDark) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return AppCard(
      padding: const EdgeInsets.all(4),
      borderRadius: 24,
      child: Row(
        children: [
          for (final item in [(0, 'اليوم'), (1, 'الأسبوع'), (2, 'الشهر')])
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _selectedTab = item.$1),
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _selectedTab == item.$1
                        ? AppColors.green
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: _selectedTab == item.$1
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: _selectedTab == item.$1
                          ? Colors.white
                          : onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGlanceCard({
    required String glanceTitle,
    required int totalPerformed,
    required int totalTarget,
    required int performanceRate,
    required bool isDark,
  }) {
    const goldColor = AppColors.goldOnDark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF132E27), AppColors.bgDark]
              : const [AppColors.green, AppColors.greenDeep],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: goldColor.withValues(alpha: 0.4),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                glanceTitle,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.88),
                  fontWeight: FontWeight.w700,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${toArabicDigits(totalPerformed)} / ${toArabicDigits(totalTarget)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: goldColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                toArabicDigits(totalPerformed),
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'صلاة مؤدّاة',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _encouragementForRate(performanceRate, totalPerformed),
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.86),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPerformanceMetricsCard({
    required int performanceRate,
    required int streakDays,
    required int onTimeCount,
    required Color cardBorder,
    required Color onSurface,
    required bool isDark,
  }) {
    final green = isDark ? AppColors.greenOnDark : AppColors.green;
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: _metricColumn(
              value: '${toArabicDigits(performanceRate)}٪',
              label: 'معدّل الأداء',
              color: green,
              onSurface: onSurface,
            ),
          ),
          Container(width: 1, height: 32, color: cardBorder),
          Expanded(
            child: _metricColumn(
              value: toArabicDigits(streakDays),
              label: 'أيام متتالية',
              color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
              onSurface: onSurface,
            ),
          ),
          Container(width: 1, height: 32, color: cardBorder),
          Expanded(
            child: _metricColumn(
              value: toArabicDigits(onTimeCount),
              label: 'في وقتها / جماعة',
              color: onSurface,
              onSurface: onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricColumn({
    required String value,
    required String label,
    required Color color,
    required Color onSurface,
  }) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: onSurface.withValues(alpha: 0.62),
          ),
        ),
      ],
    );
  }

  Widget _buildCalendarCard({
    required Map<String, Map<String, String>> history,
    required int calendarDaysCount,
    required Color cardBorder,
    required Color onSurface,
    required bool isDark,
  }) {
    final now = _logicalNow();
    final List<DateTime> calendarDays = [
      for (int i = calendarDaysCount - 1; i >= 0; i--)
        now.subtract(Duration(days: i)),
    ];
    final isMonthly = calendarDaysCount > 7;

    Widget buildDayHeaders() => Row(
      children: [
        for (final day in calendarDays)
          SizedBox(
            width: isMonthly ? 26 : 34,
            child: Center(
              child: Text(
                isMonthly ? toArabicDigits(day.day) : _dayAbbr(day.weekday),
                style: TextStyle(
                  fontSize: isMonthly ? 10 : 11.5,
                  fontWeight: FontWeight.w600,
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
            ),
          ),
      ],
    );

    Widget buildPrayerRow(_PrayerItemDef prayer) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          for (final day in calendarDays)
            SizedBox(
              width: isMonthly ? 26 : 34,
              child: Center(
                child: _buildCalendarDot(
                  status: history[_formatDateKey(day)]?[prayer.key],
                  isDark: isDark,
                  size: isMonthly ? 16 : 20,
                ),
              ),
            ),
        ],
      ),
    );

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // عمود أسماء الصلوات ثابت
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  const SizedBox(height: 8),
                  for (final p in _kPrayersList)
                    Container(
                      height: (isMonthly ? 16 : 20) + 8,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(left: 10),
                      child: Text(
                        p.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: onSurface.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 20, child: buildDayHeaders()),
                      const SizedBox(height: 8),
                      for (final p in _kPrayersList) buildPrayerRow(p),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: cardBorder),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              _legendItem('مسجد', PrayerStatusColors.masjid),
              _legendItem('جماعة', PrayerStatusColors.jamaah),
              _legendItem('في الوقت', PrayerStatusColors.onTime),
              _legendItem('قضاء', PrayerStatusColors.qadaa),
              _legendItem('فائتة', PrayerStatusColors.missed),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarDot({
    required String? status,
    required bool isDark,
    double size = 20,
  }) {
    if (status == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AppCard.border(context),
            width: 1.4,
          ),
        ),
      );
    }

    final color = switch (status) {
      'masjid' => PrayerStatusColors.masjid,
      'jamaah' => PrayerStatusColors.jamaah,
      'on_time' => PrayerStatusColors.onTime,
      'qadaa' => PrayerStatusColors.qadaa,
      _ => PrayerStatusColors.missed,
    };

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildDetailsCard({
    required Map<String, Map<String, int>> prayerStats,
    required int daysCount,
    required Color cardBorder,
    required Color onSurface,
  }) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (int i = 0; i < _kPrayersList.length; i++) ...[
            Builder(
              builder: (context) {
                final p = _kPrayersList[i];
                final stats = prayerStats[p.key]!;
                final performed = stats['total'] ?? 0;
                final pct = daysCount > 0
                    ? ((performed / daysCount) * 100).round()
                    : 0;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            p.label,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            '${toArabicDigits(pct)}٪',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: onSurface.withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          _detailStatItem(
                            '${toArabicDigits(stats['masjid'] ?? 0)} مسجد',
                            PrayerStatusColors.masjid,
                          ),
                          _detailStatItem(
                            '${toArabicDigits(stats['jamaah'] ?? 0)} جماعة',
                            PrayerStatusColors.jamaah,
                          ),
                          _detailStatItem(
                            '${toArabicDigits(stats['on_time'] ?? 0)} وقت',
                            PrayerStatusColors.onTime,
                          ),
                          _detailStatItem(
                            '${toArabicDigits(stats['qadaa'] ?? 0)} قضاء',
                            PrayerStatusColors.qadaa,
                          ),
                          _detailStatItem(
                            '${toArabicDigits(stats['missed'] ?? 0)} فائتة',
                            PrayerStatusColors.missed,
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            if (i < _kPrayersList.length - 1)
              Divider(height: 1, color: cardBorder),
          ],
        ],
      ),
    );
  }

  Widget _detailStatItem(String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

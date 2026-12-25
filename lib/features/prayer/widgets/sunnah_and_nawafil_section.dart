import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/data/user/user_repository.dart' show UserCategories;
import '../../../core/text/time_format.dart' show toArabicDigits;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../prayer_times_service.dart';
import 'prayer_display_helpers.dart';

/// بند السنّة الراتبة اليومية
class _RawatibSunnahDef {
  const _RawatibSunnahDef({
    required this.id,
    required this.prayerMoment,
    required this.name,
    required this.rakatText,
    required this.rakatCount,
    required this.category,
    required this.isConfirmed,
    required this.benefit,
  });

  final String id;
  final PrayerMoment prayerMoment;
  final String name;
  final String rakatText;
  final int rakatCount;
  final String category;
  final bool isConfirmed;
  final String benefit;
}

const _kRawatibDefs = [
  _RawatibSunnahDef(
    id: 'fajr_qabliyah',
    prayerMoment: PrayerMoment.fajr,
    name: 'سنة الفجر القبلية',
    rakatText: 'ركعتان',
    rakatCount: 2,
    category: UserCategories.sunnahFajrQabliyah,
    isConfirmed: true,
    benefit: 'خيرٌ من الدنيا وما فيها',
  ),
  _RawatibSunnahDef(
    id: 'dhuhr_qabliyah',
    prayerMoment: PrayerMoment.dhuhr,
    name: 'سنة الظهر القبلية',
    rakatText: '٤ ركعات',
    rakatCount: 4,
    category: UserCategories.sunnahDhuhrQabliyah,
    isConfirmed: true,
    benefit: 'أربع ركعات قبل الفريضة',
  ),
  _RawatibSunnahDef(
    id: 'dhuhr_badiyah',
    prayerMoment: PrayerMoment.dhuhr,
    name: 'سنة الظهر البعدية',
    rakatText: 'ركعتان',
    rakatCount: 2,
    category: UserCategories.sunnahDhuhrBadiyah,
    isConfirmed: true,
    benefit: 'ركعتان بعد الفريضة',
  ),
  _RawatibSunnahDef(
    id: 'asr_qabliyah',
    prayerMoment: PrayerMoment.asr,
    name: 'سنة العصر القبلية',
    rakatText: '٤ ركعات',
    rakatCount: 4,
    category: UserCategories.sunnahAsrQabliyah,
    isConfirmed: false,
    benefit: 'مستحبة: رحم الله امرأً صلى قبل العصر أربعاً',
  ),
  _RawatibSunnahDef(
    id: 'maghrib_badiyah',
    prayerMoment: PrayerMoment.maghrib,
    name: 'سنة المغرب البعدية',
    rakatText: 'ركعتان',
    rakatCount: 2,
    category: UserCategories.sunnahMaghribBadiyah,
    isConfirmed: true,
    benefit: 'ركعتان بعد الفريضة',
  ),
  _RawatibSunnahDef(
    id: 'isha_badiyah',
    prayerMoment: PrayerMoment.isha,
    name: 'سنة العشاء البعدية',
    rakatText: 'ركعتان',
    rakatCount: 2,
    category: UserCategories.sunnahIshaBadiyah,
    isConfirmed: true,
    benefit: 'ركعتان بعد الفريضة',
  ),
];

/// قسم السنن الرواتب والنوافل المستقلة — تصميم أندلسي ملكي
/// يتيح متابعة السنن الرواتب الـ 12 وصلاة الضحى والوتر بشكل منفصل وهادئ
class SunnahAndNawafilSection extends ConsumerStatefulWidget {
  const SunnahAndNawafilSection({
    super.key,
    required this.dayTimes,
    required this.prefs,
  });

  final List<PrayerMomentTime> dayTimes;
  final LocationPrefs prefs;

  @override
  ConsumerState<SunnahAndNawafilSection> createState() =>
      _SunnahAndNawafilSectionState();
}

class _SunnahAndNawafilSectionState
    extends ConsumerState<SunnahAndNawafilSection> {
  Map<String, bool> _rawatibStatus = {};
  bool _duhaDone = false;
  bool _witrDone = false;
  bool _expanded = false;

  DateTime _effectiveLogicalDay({DateTime? now}) => prayerLogicalDay(
        lat: widget.prefs.lat,
        lon: widget.prefs.lon,
        methodKey: widget.prefs.calculationMethod,
        now: now,
      );

  String _todayKey({DateTime? now}) => prayerLogicalDateKey(
        lat: widget.prefs.lat,
        lon: widget.prefs.lon,
        methodKey: widget.prefs.calculationMethod,
        now: now,
      );

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final sp = await SharedPreferences.getInstance();
    final dateKey = _todayKey();
    final Map<String, bool> statusMap = {};

    for (final def in _kRawatibDefs) {
      final val = sp.getBool('sunnah_rawatib_${def.id}_$dateKey') ??
          sp.getBool('prayer_sunnah_${def.prayerMoment.name}_$dateKey') ??
          false;
      statusMap[def.id] = val;
    }

    final duha = sp.getBool('sunnah_duha_$dateKey') ?? false;
    final witr = sp.getBool('sunnah_witr_$dateKey') ?? false;

    if (mounted) {
      setState(() {
        _rawatibStatus = statusMap;
        _duhaDone = duha;
        _witrDone = witr;
      });
    }
  }

  int get _confirmedRakatCompleted {
    int total = 0;
    for (final def in _kRawatibDefs) {
      if (def.isConfirmed && (_rawatibStatus[def.id] ?? false)) {
        total += def.rakatCount;
      }
    }
    return total;
  }

  Future<void> _toggleRawatib(_RawatibSunnahDef def) async {
    final now = DateTime.now();
    final prayerTimeObj = widget.dayTimes
        .where((t) => t.moment == def.prayerMoment)
        .firstOrNull;
    final current = _rawatibStatus[def.id] ?? false;

    // قفل السنن قبل دخول وقت الصلاة
    if (!current && prayerTimeObj != null && now.isBefore(prayerTimeObj.time)) {
      HapticFeedback.lightImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Row(
              children: [
                const Icon(Icons.lock_clock_outlined, color: Color(0xFFD4AF67), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'لم يحن وقت ${def.name} بعد — يفتح مع أذان صلاة ${def.prayerMoment.nameAr}',
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    HapticFeedback.lightImpact();
    final next = !current;
    final sp = await SharedPreferences.getInstance();
    final logicalDay = _effectiveLogicalDay(now: now);
    final dateKey = _todayKey(now: now);

    if (next) {
      await sp.setBool('sunnah_rawatib_${def.id}_$dateKey', true);
      // توافقية مع المفاتيح القديمة
      await sp.setBool('prayer_sunnah_${def.prayerMoment.name}_$dateKey', true);
      await ref
          .read(userPrefsProvider)
          .bumpCategoryStreakIfNewDay(def.category, onDay: logicalDay);

      // فحص هل اكتملت الـ 12 ركعة المؤكدة
      final newTotalConfirmed = _confirmedRakatCompleted + (def.isConfirmed ? def.rakatCount : 0);
      if (newTotalConfirmed >= 12) {
        await ref
            .read(userPrefsProvider)
            .bumpCategoryStreakIfNewDay(UserCategories.rawatib, onDay: logicalDay);
      }
      ref.read(categoryStreakVersionProvider.notifier).bump();
    } else {
      await sp.remove('sunnah_rawatib_${def.id}_$dateKey');
    }

    if (mounted) {
      setState(() {
        _rawatibStatus[def.id] = next;
      });

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (next) {
        final totalAfter = _confirmedRakatCompleted;
        if (totalAfter >= 12 && def.isConfirmed) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: const Color(0xFF1B8A72),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              content: const Row(
                children: [
                  Icon(Icons.home_rounded, color: Color(0xFFF5D78E), size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'هنيئاً لك — أتممت الـ ١٢ ركعة من السنن الرواتب! «بُنِيَ لَهُ بَيْتٌ فِي الْجَنَّةِ»',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Color(0xFFD4AF67), size: 18),
                  const SizedBox(width: 8),
                  Text('تقبّل الله طاعتك — تم تسجيل ${def.name} (${def.rakatText})'),
                ],
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  Future<void> _toggleNafilah({
    required String key,
    required String title,
    required String category,
    required bool isWindowOpen,
    required String closedMessage,
  }) async {
    final current = key == 'duha' ? _duhaDone : _witrDone;
    if (!current && !isWindowOpen) {
      HapticFeedback.lightImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Row(
              children: [
                const Icon(Icons.lock_clock_outlined, color: Color(0xFFD4AF67), size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(closedMessage)),
              ],
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    HapticFeedback.lightImpact();
    final next = !current;
    final sp = await SharedPreferences.getInstance();
    final logicalDay = _effectiveLogicalDay();
    final dateKey = _todayKey();

    if (next) {
      await sp.setBool('sunnah_${key}_$dateKey', true);
      await ref
          .read(userPrefsProvider)
          .bumpCategoryStreakIfNewDay(category, onDay: logicalDay);
      ref.read(categoryStreakVersionProvider.notifier).bump();
    } else {
      await sp.remove('sunnah_${key}_$dateKey');
    }

    if (mounted) {
      setState(() {
        if (key == 'duha') _duhaDone = next;
        if (key == 'witr') _witrDone = next;
      });

      if (next) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Color(0xFFD4AF67), size: 18),
                const SizedBox(width: 8),
                Text('تقبّل الله طاعتك — تم تسجيل $title'),
              ],
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final now = DateTime.now();

    final sunrise = widget.dayTimes
        .where((t) => t.moment == PrayerMoment.sunrise)
        .firstOrNull;
    final dhuhr = widget.dayTimes
        .where((t) => t.moment == PrayerMoment.dhuhr)
        .firstOrNull;
    final isha = widget.dayTimes
        .where((t) => t.moment == PrayerMoment.isha)
        .firstOrNull;

    final duhaStart = sunrise?.time.add(const Duration(minutes: 15));
    final duhaEnd = dhuhr?.time.subtract(const Duration(minutes: 10));

    final isDuhaNow = duhaStart != null &&
        duhaEnd != null &&
        now.isAfter(duhaStart) &&
        now.isBefore(duhaEnd);
    final isDuhaOpened = duhaStart != null && !now.isBefore(duhaStart);

    final isWitrNow = isha != null &&
        (now.isAfter(isha.time) || now.isBefore(widget.dayTimes.first.time));

    final confirmedCount = _confirmedRakatCompleted;
    final hasAllConfirmed = confirmedCount >= 12;

    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: hasAllConfirmed
          ? AppColors.gold.withValues(alpha: 0.65)
          : AppCard.border(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ١. عنوان القسم القابل للطي مع مؤشر إنجاز الـ 12 ركعة
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: isDark ? 0.2 : 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.4),
                        width: 1,
                      ),
                    ),
                    child: const Icon(
                      Icons.spa_rounded,
                      size: 19,
                      color: AppColors.goldDeep,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'السنن الرواتب والنوافل',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasAllConfirmed
                              ? 'أتممت الـ ١٢ ركعة المؤكدة اليوم بفضل الله'
                              : 'أنجزت $confirmedCount من ١٢ ركعة مؤكدة',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: hasAllConfirmed
                                ? AppColors.green
                                : onSurface.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: hasAllConfirmed
                          ? AppColors.green
                          : (isDark ? AppColors.surface2Dark : AppColors.paper2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: hasAllConfirmed
                            ? AppColors.gold
                            : AppCard.border(context),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hasAllConfirmed ? Icons.home_rounded : Icons.star_rounded,
                          size: 14,
                          color: hasAllConfirmed ? Colors.white : AppColors.goldDeep,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${toArabicDigits(confirmedCount)} / ١٢',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: hasAllConfirmed ? Colors.white : onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 240),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),

          // ٢. بطاقة الحديث النبوي الشريف
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFD4AF67).withValues(alpha: isDark ? 0.1 : 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFFD4AF67).withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.format_quote_rounded,
                  size: 20,
                  color: Color(0xFFD4AF67),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '«مَن صَلَّى اثْنَتَيْ عَشْرَةَ رَكْعَةً فِي يَوْمٍ وَلَيْلَةٍ بُنِيَ لَهُ بِهِنَّ بَيْتٌ فِي الْجَنَّةِ»',
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w700,
                      color: isDark ? const Color(0xFFF5D78E) : const Color(0xFF8C6D3F),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ٣. شبكة السنن الرواتب التفاعلية
          for (final def in _kRawatibDefs) ...[
            _buildRawatibTile(
              def: def,
              isDone: _rawatibStatus[def.id] ?? false,
              isDark: isDark,
              onSurface: onSurface,
              now: now,
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 10),

          // ٤. بطاقتا صلاة الضحى والوتر
          Row(
            children: [
              Expanded(
                child: _NafilahCard(
                  title: 'صلاة الضحى',
                  rakat: '٢ إلى ٨ ركعات',
                  timeSubtitle: duhaStart != null && duhaEnd != null
                      ? '${formatPrayerTime12h(duhaStart)} - ${formatPrayerTime12h(duhaEnd)}'
                      : 'بعد الشروق حتى الظهر',
                  isNow: isDuhaNow,
                  isDone: _duhaDone,
                  icon: Icons.wb_sunny_rounded,
                  accentColor: const Color(0xFFD4AF67),
                  isDark: isDark,
                  onToggle: () => _toggleNafilah(
                    key: 'duha',
                    title: 'صلاة الضحى',
                    category: UserCategories.sunnahDuha,
                    isWindowOpen: isDuhaOpened,
                    closedMessage:
                        'لم يحن وقت صلاة الضحى بعد — يفتح التسجيل بعد الشروق بـ ١٥ دقيقة',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NafilahCard(
                  title: 'صلاة الوتر',
                  rakat: 'ركعة أو أكثر',
                  timeSubtitle: isha != null ? 'بعد العشاء حتى الفجر' : 'بالليل',
                  isNow: isWitrNow,
                  isDone: _witrDone,
                  icon: Icons.bedtime_rounded,
                  accentColor: const Color(0xFF7E9EC9),
                  isDark: isDark,
                  onToggle: () => _toggleNafilah(
                    key: 'witr',
                    title: 'صلاة الوتر',
                    category: UserCategories.qiyam,
                    isWindowOpen: isWitrNow,
                    closedMessage:
                        'لم يحن وقت صلاة الوتر — يبدأ بعد أذان العشاء وحتى الفجر',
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

  Widget _buildRawatibTile({
    required _RawatibSunnahDef def,
    required bool isDone,
    required bool isDark,
    required Color onSurface,
    required DateTime now,
  }) {
    final pTimeObj = widget.dayTimes
        .where((t) => t.moment == def.prayerMoment)
        .firstOrNull;
    final isLocked = !isDone && pTimeObj != null && now.isBefore(pTimeObj.time);

    return Material(
      color: isDone
          ? const Color(0xFF1B8A72).withValues(alpha: isDark ? 0.18 : 0.08)
          : (isDark ? const Color(0xFF12251F) : const Color(0xFFF9FAFB)),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDone
              ? const Color(0xFF1B8A72).withValues(alpha: 0.5)
              : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
          width: isDone ? 1.2 : 0.8,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _toggleRawatib(def),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              // دائرة التحديد التفاعلية
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: isDone ? const Color(0xFF1B8A72) : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDone
                        ? const Color(0xFF1B8A72)
                        : (isLocked ? Colors.grey : onSurface.withValues(alpha: 0.35)),
                    width: 1.5,
                  ),
                ),
                child: isDone
                    ? const Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: Colors.white,
                      )
                    : (isLocked
                        ? const Icon(
                            Icons.lock_outline_rounded,
                            size: 11,
                            color: Colors.grey,
                          )
                        : null),
              ),
              const SizedBox(width: 10),

              // اسم السنة والتفاصيل
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          def.name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isDone ? FontWeight.w800 : FontWeight.w600,
                            color: isDone
                                ? (isDark ? const Color(0xFF64B5A5) : const Color(0xFF145C4D))
                                : (isLocked ? onSurface.withValues(alpha: 0.5) : onSurface),
                          ),
                        ),
                        if (!def.isConfirmed) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'مستحبة',
                              style: TextStyle(
                                fontSize: 9.5,
                                color: onSurface.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      def.benefit,
                      style: TextStyle(
                        fontSize: 10,
                        color: onSurface.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),

              // عدد الركعات وشارة الحالة
              if (isLocked)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_clock_outlined, size: 11, color: Colors.grey),
                      const SizedBox(width: 3),
                      Text(
                        'لم يحن',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDone
                        ? const Color(0xFF1B8A72).withValues(alpha: 0.15)
                        : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    def.rakatText,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: isDone ? const Color(0xFF1B8A72) : onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بطاقة نافلة مستقلة (الضحى أو الوتر)
class _NafilahCard extends StatelessWidget {
  const _NafilahCard({
    required this.title,
    required this.rakat,
    required this.timeSubtitle,
    required this.isNow,
    required this.isDone,
    required this.icon,
    required this.accentColor,
    required this.isDark,
    required this.onToggle,
  });

  final String title;
  final String rakat;
  final String timeSubtitle;
  final bool isNow;
  final bool isDone;
  final IconData icon;
  final Color accentColor;
  final bool isDark;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Material(
      color: isDone
          ? const Color(0xFF1B8A72).withValues(alpha: isDark ? 0.18 : 0.08)
          : accentColor.withValues(alpha: isDark ? 0.12 : 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDone
              ? const Color(0xFF1B8A72).withValues(alpha: 0.45)
              : accentColor.withValues(alpha: isNow ? 0.5 : 0.2),
          width: isNow || isDone ? 1.2 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: accentColor),
                  ),
                  const Spacer(),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: isDone ? const Color(0xFF1B8A72) : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDone
                            ? const Color(0xFF1B8A72)
                            : onSurface.withValues(alpha: 0.28),
                        width: 1.5,
                      ),
                    ),
                    child: isDone
                        ? const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: onSurface.withValues(alpha: 0.95),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                rakat,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? accentColor : AppColors.goldDeep,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (isNow && !isDone) ...[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF2E7D32),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      isNow ? 'وقتها الآن' : timeSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: isNow ? FontWeight.w700 : FontWeight.w500,
                        color: isNow
                            ? const Color(0xFF2E7D32)
                            : onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

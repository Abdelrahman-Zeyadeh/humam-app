import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hijri/hijri_calendar.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'manual_city_picker.dart' show showPrayerLocationOptionsSheet;
import 'prayer_times_service.dart';

/// نبضة كل ثانية لعدّاد الصلاة القادمة — مشتركة بين شاشة الصلاة والداشبورد.
final prayerTickProvider = StreamProvider<DateTime>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});

class _PrayerDayMemo {
  String? key;
  List<PrayerMomentTime> adjustedDayTimes = const [];
  PrayerMomentTime? lastYesterday;
  PrayerMomentTime? firstTomorrow;
  String hijriStr = '';
}

final _prayerDayMemo = _PrayerDayMemo();

void _ensurePrayerDayMemo({
  required double lat,
  required double lon,
  required String methodKey,
  required DateTime now,
  required UserPrefs userPrefs,
}) {
  final offsetsKey = [
    for (final m in PrayerMoment.values)
      if (m.isPrayer) userPrefs.prayerOffsetFor(m.name),
  ].join(',');
  final key =
      '$lat|$lon|$methodKey|${now.year}-${now.month}-${now.day}|$offsetsKey';
  if (_prayerDayMemo.key == key) return;

  final dayTimes = computeDayTimes(
    lat: lat,
    lon: lon,
    date: now,
    methodKey: methodKey,
  );
  _prayerDayMemo.adjustedDayTimes = [
    for (final t in dayTimes)
      PrayerMomentTime(
        t.moment,
        t.time.add(
          Duration(minutes: userPrefs.prayerOffsetFor(t.moment.name)),
        ),
      ),
  ];

  final yesterday = computeDayTimes(
    lat: lat,
    lon: lon,
    date: now.subtract(const Duration(days: 1)),
    methodKey: methodKey,
  );
  final lastY = yesterday.lastWhere((t) => t.moment.isPrayer);
  _prayerDayMemo.lastYesterday = PrayerMomentTime(
    lastY.moment,
    lastY.time.add(
      Duration(minutes: userPrefs.prayerOffsetFor(lastY.moment.name)),
    ),
  );

  final tomorrow = computeDayTimes(
    lat: lat,
    lon: lon,
    date: now.add(const Duration(days: 1)),
    methodKey: methodKey,
  );
  final firstT = tomorrow.firstWhere((t) => t.moment.isPrayer);
  _prayerDayMemo.firstTomorrow = PrayerMomentTime(
    firstT.moment,
    firstT.time.add(
      Duration(minutes: userPrefs.prayerOffsetFor(firstT.moment.name)),
    ),
  );

  HijriCalendar.language = 'ar';
  final hijri = HijriCalendar.fromDate(now);
  _prayerDayMemo.hijriStr =
      '${toArabicDigits(hijri.hDay)} ${hijri.getLongMonthName()} ${toArabicDigits(hijri.hYear)} هـ';
  _prayerDayMemo.key = key;
}

/// بطاقة مواقيت الصلاة بهوية هُمَام الأندلسية:
/// - زخارف إسلامية واضحة وحاضرة تتصدر الخلفية بتوازن
/// - عدّاد الوقت المتبقي بارز في المنتصف تماماً
/// - شريط الأوقات السبعة كاملة مع مؤشرات حالة حيّة
class PrayerCountdownCard extends ConsumerWidget {
  const PrayerCountdownCard({
    super.key,
    required this.lat,
    required this.lon,
    required this.methodKey,
    this.onTap,
    this.footer,
    this.showChecklistLink = false,
    this.compactHorizontal = false,
  });

  final double lat;
  final double lon;
  final String methodKey;
  final bool showChecklistLink;
  final bool compactHorizontal;
  final VoidCallback? onTap;
  final Widget? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(accentColorVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final locPrefs = ref.watch(locationPrefsProvider);
    final now = ref.watch(prayerTickProvider).value ?? DateTime.now();

    _ensurePrayerDayMemo(
      lat: lat,
      lon: lon,
      methodKey: methodKey,
      now: now,
      userPrefs: userPrefs,
    );
    final adjustedDayTimes = _prayerDayMemo.adjustedDayTimes;

    PrayerMomentTime? recentPrayer;
    for (final t in adjustedDayTimes.where((t) => t.moment.isPrayer)) {
      if (!t.time.isAfter(now)) {
        recentPrayer = t;
      }
    }
    recentPrayer ??= _prayerDayMemo.lastYesterday!;

    final int iqamahMinutes = userPrefs.iqamahMinutesFor(
      recentPrayer.moment.name,
    );
    final DateTime iqamahTarget = recentPrayer.time.add(
      Duration(minutes: iqamahMinutes),
    );
    final bool inIqamahWindow = now.isBefore(iqamahTarget);

    PrayerMomentTime? next;
    for (final t in adjustedDayTimes.where((t) => t.moment.isPrayer)) {
      if (t.time.isAfter(now)) {
        next = t;
        break;
      }
    }
    next ??= _prayerDayMemo.firstTomorrow!;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final greenColor = isDark ? AppColors.greenOnDark : AppColors.green;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.gold;
    final trayBg = isDark ? AppColors.surfaceDark : AppColors.paper;
    final inkColor = isDark ? AppColors.inkOnDark : AppColors.ink;
    final inkSoft = isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft;
    final borderColor = isDark
        ? AppColors.goldOnDark.withValues(alpha: 0.34)
        : AppColors.gold.withValues(alpha: 0.45);

    final target = inIqamahWindow ? iqamahTarget : next.time;
    final diff = target.difference(now);
    final pos = diff.isNegative ? Duration.zero : diff;
    final hh = pos.inHours.toString().padLeft(2, '0');
    final mm = (pos.inMinutes % 60).toString().padLeft(2, '0');
    final ss = (pos.inSeconds % 60).toString().padLeft(2, '0');
    final countdownStr = pos.inHours > 0
        ? '${toArabicDigits(hh)}:${toArabicDigits(mm)}:${toArabicDigits(ss)}'
        : '${toArabicDigits(mm)}:${toArabicDigits(ss)}';

    final totalSpan = target.difference(recentPrayer.time).inSeconds;
    final elapsedSpan = now.difference(recentPrayer.time).inSeconds;
    final progressRatio = totalSpan > 0
        ? (elapsedSpan / totalSpan).clamp(0.0, 1.0)
        : 0.0;

    final cityLabel = locPrefs.cityName?.trim().isNotEmpty == true
        ? locPrefs.cityName!
        : 'موقعي';

    final hijriStr = _prayerDayMemo.hijriStr;

    final statusNote = _recommendedWindowLabel(now, adjustedDayTimes);

    String fmtShort(DateTime t) {
      final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
      final min = t.minute.toString().padLeft(2, '0');
      return '${toArabicDigits(h12)}:${toArabicDigits(min)}';
    }

    final sevenMoments = <PrayerMomentTime>[
      for (final m in const [
        PrayerMoment.fajr,
        PrayerMoment.sunrise,
        PrayerMoment.duha,
        PrayerMoment.dhuhr,
        PrayerMoment.asr,
        PrayerMoment.maghrib,
        PrayerMoment.isha,
      ])
        if (adjustedDayTimes.where((t) => t.moment == m).firstOrNull
            case final match?)
          match,
    ];
    final mainPrayers = sevenMoments.where((t) => t.moment.isPrayer).toList();
    final sunMoments = sevenMoments.where((t) => !t.moment.isPrayer).toList();

    final heroTitle = inIqamahWindow
        ? 'إقامة صلاة ${recentPrayer.moment.nameAr}'
        : 'صلاة ${next.moment.nameAr}';

    final radius = BorderRadius.circular(24);
    final heroText = isDark ? AppColors.inkOnDark : AppColors.greenDeep;
    final subHeroText = isDark
        ? AppColors.inkSoftOnDark
        : AppColors.green.withValues(alpha: 0.85);
    final countdownColor = isDark ? AppColors.goldOnDark : AppColors.green;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: trayBg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: borderColor, width: 1.15),
        ),
        elevation: isDark ? 0 : 3,
        shadowColor: AppColors.green.withValues(alpha: 0.10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isDark
                    ? const [Color(0xFF1A2421), Color(0xFF121917), Color(0xFF0F1513)]
                    : const [Color(0xFFFFFFFF), Color(0xFFFCF9F2), Color(0xFFF6F1E6)],
              ),
            ),
            child: Stack(
              children: [
                // عزل الزخرفة الثابتة والإضاءة في RepaintBoundary حتى لا يُعاد رسمها كل ثانية
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(
                            isComplex: true,
                            willChange: false,
                            painter: AndalusiPatternPainter(
                              color: (isDark
                                      ? AppColors.goldOnDark
                                      : AppColors.green)
                                  .withValues(alpha: isDark ? 0.048 : 0.038),
                              accentColor: (isDark
                                      ? AppColors.greenOnDark
                                      : AppColors.goldDeep)
                                  .withValues(alpha: isDark ? 0.035 : 0.032),
                              tileSize: 82,
                              strokeWidth: 0.68,
                            ),
                          ),
                          PositionedDirectional(
                            top: -38,
                            end: -34,
                            child: IslamicRosetteWatermark(
                              size: 132,
                              color: isDark
                                  ? AppColors.goldOnDark
                                  : AppColors.goldDeep,
                              opacity: isDark ? 0.075 : 0.068,
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(0, -0.35),
                                radius: 0.85,
                                colors: [
                                  (isDark
                                          ? AppColors.goldOnDark
                                          : AppColors.gold)
                                      .withValues(alpha: isDark ? 0.06 : 0.055),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        compactHorizontal ? 10 : 13,
                        16,
                        compactHorizontal ? 8 : 10,
                      ),
                      child: Column(
                        children: [
                          // صف المدينة والتاريخ الهجري — خفيف وبلا إطارات أو قوالب ثقيلة
                          Row(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () async {
                                  HapticFeedback.selectionClick();
                                  await showPrayerLocationOptionsSheet(
                                    context,
                                    ref,
                                    locPrefs,
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.location_on_rounded,
                                        size: 14,
                                        color: isDark
                                            ? AppColors.goldOnDark
                                            : AppColors.goldDeep,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        cityLabel,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: heroText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                hijriStr,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: subHeroText,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: compactHorizontal ? 8 : 11),
                          // اسم الصلاة البارز + العدّاد المركزي الحر اللطيف (بلا قالب أو صندوق ثقيل)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                child: Text(
                                  heroTitle,
                                  key: ValueKey(heroTitle),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: compactHorizontal ? 21 : 24,
                                    fontWeight: FontWeight.w700,
                                    color: heroText,
                                    height: 1.15,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _LivePulseDot(color: countdownColor),
                                  const SizedBox(width: 7),
                                  Text(
                                    'متبقي ',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: subHeroText,
                                    ),
                                  ),
                                  Text(
                                    countdownStr,
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: compactHorizontal ? 25 : 29,
                                      height: 1.1,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.1,
                                      color: countdownColor,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                statusNote ??
                                    'موعد الأذان ${formatTimeOfDayArabic(target.hour, target.minute)}',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: subHeroText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // شريط تقدّم حيّ (خيار أ المعتمد): ومضة ضوء + نقطة موقع نابضة + نسبة مئوية
                          _LivePrayerProgressBar(
                            ratio: progressRatio,
                            startLabel:
                                '${recentPrayer.moment.nameAr} ${fmtShort(recentPrayer.time)}',
                            endLabel:
                                '${(inIqamahWindow ? recentPrayer : next).moment.nameAr} ${fmtShort(target)}',
                            isDark: isDark,
                            accentColor: greenColor,
                            goldColor: goldColor,
                            textSoft: subHeroText,
                          ),
                          const SizedBox(height: 9),
                          const GoldHairlineDivider(opacity: 0.45),
                        ],
                      ),
                    ),

                    // ٢. الصلوات الخمس بمساحة مريحة وواضحة تماماً + سطر هادئ للشروق والضحى
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        0,
                        12,
                        compactHorizontal ? 10 : 12,
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              for (final item in mainPrayers)
                                Expanded(
                                  child: _TimelineMomentCell(
                                    label: item.moment.nameAr,
                                    timeText: fmtShort(item.time),
                                    isNext: !inIqamahWindow &&
                                        item.moment == next.moment &&
                                        item.time.day == next.time.day,
                                    isPast: item.time.isBefore(now),
                                    isSunMoment: false,
                                    isDark: isDark,
                                    greenColor: greenColor,
                                    goldColor: goldColor,
                                    inkColor: inkColor,
                                    inkSoft: inkSoft,
                                  ),
                                ),
                            ],
                          ),
                          if (sunMoments.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 14,
                              runSpacing: 4,
                              children: [
                                for (final item in sunMoments)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        item.moment == PrayerMoment.sunrise
                                            ? Icons.wb_twilight_rounded
                                            : Icons.wb_sunny_outlined,
                                        size: 12,
                                        color: isDark
                                            ? AppColors.goldOnDark
                                                .withValues(alpha: 0.72)
                                            : AppColors.goldDeep
                                                .withValues(alpha: 0.78),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${item.moment.nameAr} ',
                                        style: TextStyle(
                                          fontSize: 10.8,
                                          fontWeight: FontWeight.w600,
                                          color: inkSoft,
                                        ),
                                      ),
                                      Text(
                                        fmtShort(item.time),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: inkColor.withValues(alpha: 0.8),
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                          if (footer != null) ...[
                            const SizedBox(height: 8),
                            footer!,
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _recommendedWindowLabel(
    DateTime now,
    List<PrayerMomentTime> times,
  ) {
    final fajr = times.where((t) => t.moment == PrayerMoment.fajr).firstOrNull?.time;
    final sunrise = times.where((t) => t.moment == PrayerMoment.sunrise).firstOrNull?.time;
    final duha = times.where((t) => t.moment == PrayerMoment.duha).firstOrNull?.time;
    final dhuhr = times.where((t) => t.moment == PrayerMoment.dhuhr).firstOrNull?.time;
    final maghrib = times.where((t) => t.moment == PrayerMoment.maghrib).firstOrNull?.time;
    if (fajr == null || sunrise == null || dhuhr == null || maghrib == null) {
      return null;
    }

    final duhaStart = duha ?? sunrise.add(const Duration(minutes: 15));
    if (now.isAfter(duhaStart) &&
        now.isBefore(dhuhr.subtract(const Duration(minutes: 15)))) {
      return 'وقت مستحب · صلاة الضحى';
    }

    final DateTime targetFajr = now.isBefore(fajr)
        ? fajr
        : fajr.add(const Duration(days: 1));
    final DateTime baseMaghrib = now.isBefore(fajr)
        ? maghrib.subtract(const Duration(days: 1))
        : maghrib;
    final nightMinutes = targetFajr.difference(baseMaghrib).inMinutes;
    if (nightMinutes > 0) {
      final lastThirdStart = baseMaghrib.add(
        Duration(minutes: ((nightMinutes * 2) / 3).round()),
      );
      if (now.isAfter(lastThirdStart) && now.isBefore(targetFajr)) {
        return 'الثلث الأخير من الليل';
      }
    }
    return null;
  }
}

class _TimelineMomentCell extends StatelessWidget {
  const _TimelineMomentCell({
    required this.label,
    required this.timeText,
    required this.isNext,
    required this.isPast,
    required this.isSunMoment,
    required this.isDark,
    required this.greenColor,
    required this.goldColor,
    required this.inkColor,
    required this.inkSoft,
  });

  final String label;
  final String timeText;
  final bool isNext;
  final bool isPast;
  final bool isSunMoment;
  final bool isDark;
  final Color greenColor;
  final Color goldColor;
  final Color inkColor;
  final Color inkSoft;

  @override
  Widget build(BuildContext context) {
    final labelColor = isNext
        ? greenColor
        : isPast
            ? inkSoft.withValues(alpha: 0.6)
            : (isSunMoment ? inkSoft : inkColor.withValues(alpha: 0.88));
    final timeColor = isNext
        ? greenColor
        : isPast
            ? inkSoft.withValues(alpha: 0.55)
            : (isSunMoment ? inkSoft : inkColor);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.symmetric(horizontal: 2.5),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
      decoration: isNext
          ? BoxDecoration(
              color: greenColor.withValues(alpha: isDark ? 0.22 : 0.11),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: goldColor.withValues(alpha: 0.72),
                width: 1.0,
              ),
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 12,
            child: Center(
              child: isPast
                  ? Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: inkSoft.withValues(alpha: 0.38),
                      ),
                    )
                  : Container(
                      width: isNext ? 8 : 5,
                      height: isNext ? 8 : 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isNext
                            ? greenColor
                            : (isDark ? Colors.white24 : AppColors.line),
                        border: isNext
                            ? Border.all(color: goldColor, width: 1.4)
                            : null,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 3.5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.visible,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: isNext ? FontWeight.w800 : FontWeight.w600,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            timeText,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12.2,
              fontWeight: isNext ? FontWeight.w800 : FontWeight.w700,
              color: timeColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// شريط تقدّم حيّ للوقت بين الصلاتين (خيار أ المعتمد):
/// - يبيّن بداية الفترة ونهايتها والنسبة المنقضية بوضوح.
/// - حركة ومضة ضوء هادئة ونقطة موقع نابضة على حافة التقدّم كي لا يبدو جامداً.
class _LivePrayerProgressBar extends StatefulWidget {
  const _LivePrayerProgressBar({
    required this.ratio,
    required this.startLabel,
    required this.endLabel,
    required this.isDark,
    required this.accentColor,
    required this.goldColor,
    required this.textSoft,
  });

  final double ratio;
  final String startLabel;
  final String endLabel;
  final bool isDark;
  final Color accentColor;
  final Color goldColor;
  final Color textSoft;

  @override
  State<_LivePrayerProgressBar> createState() => _LivePrayerProgressBarState();
}

class _LivePrayerProgressBarState extends State<_LivePrayerProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clamped = widget.ratio.clamp(0.03, 1.0);
    final pct = (widget.ratio * 100).round().clamp(0, 100);
    final trackColor = (widget.isDark ? Colors.white : AppColors.green)
        .withValues(alpha: widget.isDark ? 0.12 : 0.11);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              widget.startLabel,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: widget.textSoft,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              'انقضى ${toArabicDigits(pct)}٪',
              style: TextStyle(
                fontSize: 10.8,
                fontWeight: FontWeight.w800,
                color: widget.accentColor,
              ),
            ),
            Text(
              widget.endLabel,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: widget.textSoft,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 16,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final filledWidth = (width * clamped).clamp(10.0, width);
              return AnimatedBuilder(
                animation: _controller,
                builder: (_, __) {
                  final t = _controller.value;
                  // نبضة هادئة حول نقطة الموقع الحالية (1.0 .. 1.45)
                  final pulse = (t <= 0.5 ? t * 2 : (1 - t) * 2);
                  final shimmerPos = -0.35 + (t * 1.7);
                  return Stack(
                    clipBehavior: Clip.none,
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      // المسار الكامل
                      Container(
                        height: 6.5,
                        width: width,
                        decoration: BoxDecoration(
                          color: trackColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      // الجزء المنقضي المتدرّج مع ومضة الضوء المتحركة
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: SizedBox(
                          height: 6.5,
                          width: filledWidth,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: widget.isDark
                                        ? const [
                                            AppColors.greenOnDark,
                                            AppColors.goldOnDark,
                                          ]
                                        : const [
                                            AppColors.green,
                                            AppColors.gold,
                                          ],
                                  ),
                                ),
                              ),
                              FractionallySizedBox(
                                widthFactor: 0.45,
                                alignment: Alignment(shimmerPos * 2 - 1, 0),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.white.withValues(alpha: 0.0),
                                        Colors.white.withValues(alpha: 0.48),
                                        Colors.white.withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // نقطة الموقع النابضة عند حافة التقدّم (تراعي RTL تلقائياً)
                      PositionedDirectional(
                        start: (filledWidth - 8).clamp(0.0, width - 16),
                        top: 0,
                        bottom: 0,
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 10 + (6 * pulse),
                                height: 10 + (6 * pulse),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: widget.goldColor.withValues(
                                    alpha: 0.36 * (1 - pulse * 0.5),
                                  ),
                                ),
                              ),
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: widget.accentColor,
                                  border: Border.all(
                                    color: widget.isDark
                                        ? const Color(0xFFF7ECCD)
                                        : const Color(0xFFFFF8E8),
                                    width: 1.7,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// نقطة نبض حيّة هادئة بجانب العدّاد المركزي تضفي حياةً راقية دون أي تشتيت.
class _LivePulseDot extends StatefulWidget {
  const _LivePulseDot({required this.color});
  final Color color;

  @override
  State<_LivePulseDot> createState() => _LivePulseDotState();
}

class _LivePulseDotState extends State<_LivePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        final t = _controller.value;
        return Container(
          width: 7.5,
          height: 7.5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.65 + (0.35 * t)),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.35 * t),
                blurRadius: 6 * t + 2,
                spreadRadius: 1.5 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

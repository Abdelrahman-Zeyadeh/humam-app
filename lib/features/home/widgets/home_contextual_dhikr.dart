import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../azkar/azkar_full_repository.dart';
import '../../azkar/azkar_library_category_screen.dart';
import '../../azkar/azkar_repository.dart' show AzkarPeriod;
import '../../azkar/azkar_screen.dart';
import '../../azkar/tasbih_screen.dart';
import '../../prayer/prayer_times_service.dart';
import '../../qiyam/qiyam_screen.dart';
import '../../mushaf/mushaf_screen.dart';
import '../../../core/hijri/hijri_occasions.dart' show isRamadan;

enum DaySlot { beforeFajr, morning, duha, midday, evening, night, unknown }

DaySlot slotForDayTimes(List<PrayerMomentTime>? dayTimes, DateTime now) {
  if (dayTimes == null || dayTimes.isEmpty) {
    final h = now.hour;
    if (h < 5) return DaySlot.beforeFajr;
    if (h < 8) return DaySlot.morning;
    if (h < 12) return DaySlot.duha;
    if (h < 16) return DaySlot.midday;
    if (h < 20) return DaySlot.evening;
    return DaySlot.night;
  }
  DateTime? timeOf(PrayerMoment m) =>
      dayTimes.where((t) => t.moment == m).firstOrNull?.time;

  final fajr = timeOf(PrayerMoment.fajr);
  final sunrise = timeOf(PrayerMoment.sunrise);
  final duha = timeOf(PrayerMoment.duha) ??
      sunrise?.add(const Duration(minutes: 20));
  final dhuhr = timeOf(PrayerMoment.dhuhr);
  final asr = timeOf(PrayerMoment.asr);
  final maghrib = timeOf(PrayerMoment.maghrib);

  if (fajr != null && now.isBefore(fajr)) return DaySlot.beforeFajr;
  if (duha != null && now.isBefore(duha)) return DaySlot.morning;
  if (dhuhr != null && now.isBefore(dhuhr)) return DaySlot.duha;
  if (asr != null && now.isBefore(asr)) return DaySlot.midday;
  if (maghrib != null && now.isBefore(maghrib)) return DaySlot.evening;
  return DaySlot.night;
}

Future<void> navigateToDhikrDirectly(
  BuildContext context,
  WidgetRef ref,
  DaySlot slot,
) async {
  switch (slot) {
    case DaySlot.beforeFajr:
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const QiyamScreen()),
      );
      break;
    case DaySlot.morning:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const AzkarScreen(period: AzkarPeriod.morning),
        ),
      );
      break;
    case DaySlot.duha:
    case DaySlot.midday:
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const TasbihScreen()),
      );
      break;
    case DaySlot.evening:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const AzkarScreen(period: AzkarPeriod.evening),
        ),
      );
      break;
    case DaySlot.night:
    case DaySlot.unknown:
      final cached = ref.read(sleepAzkarProvider).value;
      if (cached != null) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AzkarLibraryCategoryScreen(category: cached),
          ),
        );
      } else {
        final cat = await ref.read(sleepAzkarProvider.future);
        if (context.mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AzkarLibraryCategoryScreen(category: cat),
            ),
          );
        }
      }
      break;
  }
}

/// Living Ripple Contextual Dhikr Card (Variant A - المحراب الفلكي الحي)
class _SleepDhikrStep {
  final String title;
  final String subtitle;
  final int targetCount;
  final String reward;

  const _SleepDhikrStep({
    required this.title,
    required this.subtitle,
    required this.targetCount,
    required this.reward,
  });
}

const List<_SleepDhikrStep> _kSleepSteps = [
  _SleepDhikrStep(
    title: 'آية الكرسي • الحفظ والسكينة',
    subtitle: '﴿اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ﴾',
    targetCount: 1,
    reward: 'حِفظٌ من الشيطان حتى تصبح',
  ),
  _SleepDhikrStep(
    title: 'الإخلاص والمعوذتان • ٣ مرات',
    subtitle: '﴿قُلْ هُوَ اللَّهُ أَحَدٌ﴾ و ﴿الْفَلَقِ﴾ و ﴿النَّاسِ﴾',
    targetCount: 3,
    reward: 'تكفيك من كل شيء',
  ),
  _SleepDhikrStep(
    title: 'دعاء النوم المأثور',
    subtitle: '«باسمك ربي وضعت جنبي وبك أرفعه...»',
    targetCount: 1,
    reward: 'حفظ النفس وبركتها',
  ),
  _SleepDhikrStep(
    title: 'تسبيح النوم • وصية النبي ﷺ لفاطمة',
    subtitle: 'سبحان الله (٣٣) • الحمد لله (٣٣) • الله أكبر (٣٤)',
    targetCount: 33,
    reward: 'خيرٌ من خادم وقوة للبدن',
  ),
];

class HomeContextualDhikr extends ConsumerStatefulWidget {
  const HomeContextualDhikr({
    super.key,
    required this.dayTimes,
    required this.now,
  });

  final List<PrayerMomentTime>? dayTimes;
  final DateTime now;

  @override
  ConsumerState<HomeContextualDhikr> createState() => _HomeContextualDhikrState();
}

class _HomeContextualDhikrState extends ConsumerState<HomeContextualDhikr> {
  int _quickCount = 0;
  int _sleepStepIndex = 0;
  static const int _defaultDayTarget = 33;

  void _onQuickTasbihTap(bool isSleep) {
    if (isSleep) {
      final currentStep = _kSleepSteps[_sleepStepIndex];
      final nextCount = _quickCount + 1;
      if (nextCount >= currentStep.targetCount) {
        HapticFeedback.mediumImpact();
        setState(() {
          _quickCount = 0;
          _sleepStepIndex = (_sleepStepIndex + 1) % _kSleepSteps.length;
        });
      } else {
        HapticFeedback.lightImpact();
        setState(() {
          _quickCount = nextCount;
        });
      }
    } else {
      HapticFeedback.lightImpact();
      setState(() {
        _quickCount = (_quickCount + 1) % (_defaultDayTarget + 1);
      });
    }
  }

  String _arabicNumber(int n) {
    const d = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return n.toString().split('').map((c) {
      final i = int.tryParse(c);
      return i != null ? d[i] : c;
    }).join();
  }

  @override
  Widget build(BuildContext context) {
    final slot = slotForDayTimes(widget.dayTimes, widget.now);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final String title;
    final String subtitle;
    final IconData icon;
    final Color color;

    final isFriday = widget.now.weekday == DateTime.friday;
    final inRamadan = isRamadan(widget.now);

    if (inRamadan && slot == DaySlot.beforeFajr) {
      title = 'وقت السحر والاستغفار 🌙';
      subtitle = '«وَالْمُسْتَغْفِرِينَ بِالْأَسْحَارِ» • استغفر ربك وأكثر من الدعاء';
      icon = Icons.nightlight_round;
      color = const Color(0xFF6C63FF);
    } else if (inRamadan && slot == DaySlot.evening) {
      title = 'ساعة الإجابة قُبيل الإفطار 🤲';
      subtitle = '«للصائم عند فطره دعوة لا ترد» • ارفع كفيك بالدعاء والرجاء';
      icon = Icons.volunteer_activism_rounded;
      color = const Color(0xFFC5A059);
    } else if (inRamadan && (slot == DaySlot.night || slot == DaySlot.unknown)) {
      title = 'صلاة التراويح والقرآن 📖';
      subtitle = 'نور ليلك بآيات الرحمن وتدبر القرآن العظيم • استمع لتلاوات خاشعة';
      icon = Icons.auto_stories_rounded;
      color = const Color(0xFF1B8A72);
    } else if (isFriday && (slot == DaySlot.morning || slot == DaySlot.duha || slot == DaySlot.midday)) {
      title = 'سورة الكهف • نور ما بين الجمعتين 🌿';
      subtitle = 'قراءة سورة الكهف والصلاة على النبي ﷺ • اضغط للانتقال للمصحف';
      icon = Icons.auto_stories_rounded;
      color = const Color(0xFF10B981);
    } else if (isFriday && slot == DaySlot.evening) {
      title = 'ساعة الاستجابة يوم الجمعة 🤲';
      subtitle = 'آخر ساعة بعد العصر ترجى فيها الإجابة • أكثر من الدعاء والصلاة';
      icon = Icons.volunteer_activism_rounded;
      color = const Color(0xFFC5A059);
    } else {
      switch (slot) {
        case DaySlot.beforeFajr:
          title = 'وقت قيام الليل والدعاء';
          subtitle = 'استغفر واقرأ ما تيسر من القرآن في الثلث الأخير المبارك';
          icon = Icons.nightlight_round;
          color = const Color(0xFF6C63FF);
          break;
        case DaySlot.morning:
          title = 'أذكار الصباح النورانية';
          subtitle = 'حصن يومك بذكر الله وحمده • اصبحنا واصبح الملك لله';
          icon = Icons.wb_sunny_rounded;
          color = const Color(0xFF10B981);
          break;
        case DaySlot.duha:
          title = 'صلاة الضحى والاستغفار';
          subtitle = 'ركعتا الضحى صدقة عن كل مفصل • صلاة الأوابين';
          icon = Icons.light_mode_rounded;
          color = const Color(0xFFC5A059);
          break;
        case DaySlot.midday:
          title = 'أذكار ما بعد الصلوات والسنن';
          subtitle = 'عمر وقتك بالتسبيح والتحميد والتكبير دبر كل صلاة مكتوبة';
          icon = Icons.access_time_rounded;
          color = const Color(0xFF135B4C);
          break;
        case DaySlot.evening:
          title = 'أذكار المساء وحفظ النفس';
          subtitle = 'أمسينا وأمسى الملك لله • تحصين النفس والأهل قبل الغروب';
          icon = Icons.nights_stay_rounded;
          color = const Color(0xFF10B981);
          break;
        case DaySlot.night:
        case DaySlot.unknown:
          title = 'أذكار النوم والسكينة';
          subtitle = 'باسمك ربي وضعت جنبي وبك أرفعه • طمأنينة وراحة للنفس';
          icon = Icons.bedtime_rounded;
          color = const Color(0xFF6C63FF);
          break;
      }
    }

    final isSleep = slot == DaySlot.night || slot == DaySlot.unknown;
    final currentSleepStep = isSleep ? _kSleepSteps[_sleepStepIndex] : null;
    final activeTitle = isSleep ? currentSleepStep!.title : title;
    final activeSubtitle = isSleep ? currentSleepStep!.subtitle : subtitle;
    final activeTarget = isSleep ? currentSleepStep!.targetCount : _defaultDayTarget;
    final rewardLabel = isSleep ? currentSleepStep!.reward : 'أجرٌ ومغفرة من الله';

    void onOpenFull() {
      if (isFriday && (slot == DaySlot.morning || slot == DaySlot.duha || slot == DaySlot.midday)) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const MushafScreen(initialPage: 293)),
        );
      } else if (isFriday && slot == DaySlot.evening) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const TasbihScreen()),
        );
      } else {
        navigateToDhikrDirectly(context, ref, slot);
      }
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? [
                  color.withValues(alpha: 0.22),
                  const Color(0xFF0F172A).withValues(alpha: 0.95),
                ]
              : [
                  color.withValues(alpha: 0.12),
                  const Color(0xFFFFFDF8),
                ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.40 : 0.28),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: isDark ? 0.16 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Badge & Navigation Arrow
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: isDark ? 0.25 : 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: color.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: color, size: 13),
                        const SizedBox(width: 5),
                        Text(
                          '✨ ذكر وسياق الساعة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: onOpenFull,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'فتح الأذكار',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white70 : AppColors.inkSoft,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 10,
                            color: isDark ? Colors.white70 : AppColors.inkSoft,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Title with Amiri Calligraphy style
              Text(
                activeTitle,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF1E293B),
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                activeSubtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),

              // Bottom Action Row: Quick Interactive Tap Bead Button
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _onQuickTasbihTap(isSleep),
                      borderRadius: BorderRadius.circular(24),
                      splashColor: color.withValues(alpha: 0.3),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              color,
                              color.withValues(alpha: 0.82),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: color.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.touch_app_rounded, color: Colors.white, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              isSleep ? 'الخطوة التالية بلمسة' : 'سبّح الآن بلمسة',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${_arabicNumber(_quickCount)} / ${_arabicNumber(activeTarget)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        rewardLabel,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ],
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/dashboard_prefs.dart';
import '../../core/data/user/hifz_prefs.dart';
import '../../core/data/user/khatma_prefs.dart';
import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/hijri/hijri_occasions.dart';
import '../../core/navigation/bottom_dock_padding_provider.dart';
import '../../core/theme/islamic_pattern.dart';
import '../prayer/prayer_countdown_card.dart';
import '../prayer/prayer_location_controller.dart';
import '../prayer/prayer_times_service.dart';
import '../shell/root_shell.dart';
import 'home_dashboard_data.dart';
import 'home_widget_sync.dart';
import 'widgets/home_azkar_strip.dart';
import 'widgets/home_daily_wisdom_card.dart';
import 'widgets/home_duroos_resume_card.dart';
import 'widgets/home_goals_group.dart';
import 'widgets/home_groups_competition_card.dart';
import 'widgets/home_khatma_card.dart';
import 'widgets/home_misc_cards.dart';
import 'widgets/home_occasion_card.dart';
import 'widgets/home_prayer_leading_cards.dart';
import 'widgets/home_streaks_row.dart';
import 'widgets/home_v2_masthead.dart';


/// الشاشة الرئيسية المحدثة بتصميم هادئ ومريح مستوحى من تطبيقي «منار» و«فذكر».
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(locationVersionProvider);
    ref.watch(excusedModeVersionProvider);
    final locationPrefs = ref.watch(locationPrefsProvider);
    final khatmaPrefs = ref.watch(khatmaPrefsProvider);
    ref.watch(hifzVersionProvider);
    final hifzPrefs = ref.watch(hifzPrefsProvider);
    final dashboardAsync = ref.watch(homeDashboardDataProvider);

    final userPrefs = ref.watch(userPrefsProvider);
    final activeCards = ref.watch(dashboardCardsPrefsProvider);
    final accentId = userPrefs.accentColorId;
    final now = DateTime.now();

    List<PrayerMomentTime>? dayTimes;
    if (locationPrefs.hasLocation) {
      dayTimes = computeDayTimes(
        lat: locationPrefs.lat!,
        lon: locationPrefs.lon!,
        date: now,
        methodKey: locationPrefs.calculationMethod,
      );
    }

    // إرسال البيانات كاملة لودجت الشاشة الرئيسية في أندرويد (لا يُحذف شيء منه)
    if (dashboardAsync.hasValue) {
      dispatchHomeWidgetSync(
        data: dashboardAsync.value!,
        dayTimes: dayTimes,
        accentId: accentId,
        cityName: locationPrefs.cityName,
        userPrefs: userPrefs,
      );
    }

    final bottomPadding = ref.watch(bottomDockPaddingProvider);
    final blessedWindow = detectSmartBlessedDayWindow(
      now: now,
      dayTimes: dayTimes,
      excusedModeEnabled: userPrefs.excusedModeEnabled,
    );

    return Scaffold(
      body: IslamicPatternBackground(
        child: SafeArea(
          top: true,
          bottom: false,
          child: ListView(
            padding: EdgeInsets.only(bottom: bottomPadding),
            children: [
              const HomeV2Masthead(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    if (hijriOccasionFor(now) case final occasion?) ...[
                      StaggeredEntrance(
                        index: 0,
                        child: HomeOccasionCard(occasion: occasion),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (blessedWindow != null) ...[
                      StaggeredEntrance(
                        index: 0,
                        child: SmartBlessedDaysCard(window: blessedWindow),
                      ),
                      const SizedBox(height: 8),
                    ],

                    // ١. بطاقة الصلاة الأفقية المختصرة مع العدّاد الحي
                    if (activeCards.contains('prayer_hero')) ...[
                      StaggeredEntrance(
                        index: 1,
                        child: locationPrefs.hasLocation
                            ? PrayerCountdownCard(
                                lat: locationPrefs.lat!,
                                lon: locationPrefs.lon!,
                                methodKey: locationPrefs.calculationMethod,
                                compactHorizontal: true,
                                onTap: () => ref
                                    .read(rootTabIndexProvider.notifier)
                                    .select(2),
                              )
                            : const NoLocationPrayerCard(),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // ٢. وِرد الختمة المبارك (قائمة منسدلة)
                    if (activeCards.contains('khatma_card')) ...[
                      const StaggeredEntrance(
                        index: 2,
                        child: HomeKhatmaCard(),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // ٢-أ. إبراز مجموعة التنافس والصحبة الصالحة
                    if (activeCards.contains('groups_card')) ...[
                      const StaggeredEntrance(
                        index: 3,
                        child: HomeGroupsCompetitionCard(),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // ٢-ب. بطاقة استئناف الاستماع للمحاضرات
                    if (activeCards.contains('duroos_card')) ...[
                      const StaggeredEntrance(
                        index: 3,
                        child: HomeDuroosResumeCard(),
                      ),
                    ],

                    // ٣. أذكار اللحظة (الشريط السياقي الذكي)
                    if (activeCards.contains('azkar_strip')) ...[
                      const StaggeredEntrance(
                        index: 4,
                        child: HomeAzkarStrip(),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // ٤. أهداف اليوم (بدون تكرار بطاقة الختمة)
                    if (activeCards.contains('hifz_card') ||
                        activeCards.contains('continue_reading'))
                      StaggeredEntrance(
                        index: 5,
                        child: GoalsGroupCard(
                          khatmaPlan: khatmaPrefs.activePlans.isNotEmpty
                              ? khatmaPrefs.activePlans.first
                              : null,
                          hifzPlan: hifzPrefs.plans.isNotEmpty
                              ? hifzPrefs.plans.first
                              : null,
                          continueReadingSurah:
                              dashboardAsync.value?.continueReadingSurah,
                          showKhatmaRow: false,
                          showHifzRow: activeCards.contains('hifz_card'),
                          showContinueReadingRow: activeCards.contains(
                            'continue_reading',
                          ),
                        ),
                      ),

                    // ٤-أ. سلاسل الاستمرار (عند تفعيلها من تخصيص الواجهة)
                    if (activeCards.contains('streaks_section')) ...[
                      const StaggeredEntrance(
                        index: 5,
                        child: StreaksRow(),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // ٥. قبس اليوم
                    if (activeCards.contains('daily_hadith_name'))
                      StaggeredEntrance(
                        index: 6,
                        child: dashboardAsync.when(
                          data: (data) => HomeDailyWisdomCard(data: data),
                          loading: () => const CardSkeleton(height: 80),
                          error: (_, _) => const SizedBox.shrink(),
                        ),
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

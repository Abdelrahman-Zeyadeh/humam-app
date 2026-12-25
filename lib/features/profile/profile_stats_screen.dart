import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/tasbih_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_providers.dart';
import '../../core/data/user/user_repository.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../auth/cloud_sync_service.dart';
import 'widgets/achievement_badges_grid.dart';
import 'widgets/challenges_groups_card.dart';
import 'widgets/cloud_sync_card.dart';
import 'widgets/daily_streak_section.dart';
import 'widgets/edit_profile_dialog.dart';
import 'widgets/profile_header.dart';
import 'widgets/progress_goals_section.dart';
import 'widgets/today_stats_section.dart';

class _ProfileActivity {
  const _ProfileActivity({
    required this.azkarToday,
    required this.pagesToday,
    required this.audioMinutesToday,
    required this.prayersToday,
    required this.pages30Days,
    required this.audioMinutes30Days,
    required this.totalTasbih,
    required this.weekDays,
    required this.morningDone,
    required this.eveningDone,
  });

  final int azkarToday;
  final int pagesToday;
  final int audioMinutesToday;
  final int prayersToday;
  final int pages30Days;
  final int audioMinutes30Days;
  final int totalTasbih;
  final List<bool> weekDays;
  final bool morningDone;
  final bool eveningDone;
}

final _profileActivityProvider = FutureProvider.autoDispose<_ProfileActivity>((
  ref,
) async {
  ref.watch(categoryStreakVersionProvider);
  final prefs = ref.watch(userPrefsProvider);
  final tasbih = ref.watch(tasbihPrefsProvider);

  final todayFuture = prefs.eveningSummaryStatsToday();
  final reading30Future = prefs.getReadingLog(30);
  final audio30Future = prefs.getAudioMinutes(30);
  final weekFuture = prefs.activityWeekCompletion();

  final today = await todayFuture;
  final reading30 = await reading30Future;
  final audio30 = await audio30Future;
  final week = await weekFuture;

  return _ProfileActivity(
    azkarToday: today.azkarCount,
    pagesToday: today.pages,
    audioMinutesToday: today.minutes,
    prayersToday: today.prayersConfirmed,
    pages30Days: reading30.pages,
    audioMinutes30Days: audio30,
    totalTasbih: tasbih.totalCount,
    weekDays: week,
    morningDone: prefs.completedTodayFor(UserCategories.morningAzkar),
    eveningDone: prefs.completedTodayFor(UserCategories.eveningAzkar),
  );
});

class ProfileStatsScreen extends ConsumerStatefulWidget {
  const ProfileStatsScreen({super.key});

  @override
  ConsumerState<ProfileStatsScreen> createState() => _ProfileStatsScreenState();
}

class _ProfileStatsScreenState extends ConsumerState<ProfileStatsScreen> {
  @override
  Widget build(BuildContext context) {
    ref.watch(categoryStreakVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    ref.watch(userNameVersionProvider);
    final syncState = ref.watch(cloudSyncControllerProvider);

    final streakDays = userPrefs.streakDays;
    final displayName = userPrefs.userName.trim().isNotEmpty
        ? userPrefs.userName.trim()
        : (syncState.user?.displayName?.trim().isNotEmpty == true
              ? syncState.user!.displayName!.trim()
              : 'مستخدم هُمَام');
    final avatar = userPrefs.userAvatar.trim();

    // إحصائيات الأنشطة
    final fajrStreak = userPrefs.activeStreakDaysFor(UserCategories.fajr);
    final hifzStreak = userPrefs.activeStreakDaysFor(UserCategories.hifz);
    final bestStreak = ref
        .watch(userRepositoryProvider)
        .bestCurrentStreakDays();
    final activityAsync = ref.watch(_profileActivityProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: GradientAppBar(
        title: 'الملف الشخصي والإحصائيات',
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), AppColors.bgDark]
            : const [AppColors.green, AppColors.greenDeep],
        actions: [
          if (syncState.isSignedIn)
            IconButton(
              icon: syncState.status == CloudSyncStatus.syncing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_sync_outlined),
              tooltip: 'مزامنة الآن',
              onPressed: syncState.status == CloudSyncStatus.syncing
                  ? null
                  : () async {
                      final ok = await ref
                          .read(cloudSyncControllerProvider.notifier)
                          .syncNow();
                      if (!context.mounted) return;
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'تمّت المزامنة السحابية بنجاح'
                                : 'تعذّرت المزامنة السحابية',
                          ),
                        ),
                      );
                    },
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'تحديث',
              onPressed: () {
                ref.invalidate(_profileActivityProvider);
                setState(() {});
              },
            ),
        ],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          ProfileHeader(
            displayName: displayName,
            avatar: avatar,
            onTap: () => showEditProfileDialog(
              context,
              ref,
              displayName,
              avatar,
              onSaved: () => setState(() {}),
            ),
          ),
          const SizedBox(height: 16),
          CloudSyncCard(syncState: syncState),
          const SizedBox(height: 20),
          activityAsync.when(
            data: (activity) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TodayStatsSection(
                  azkarToday: activity.azkarToday,
                  pagesToday: activity.pagesToday,
                  audioMinutesToday: activity.audioMinutesToday,
                  prayersToday: activity.prayersToday,
                ),
                const SizedBox(height: 20),
                DailyStreakSection(
                  streakDays: streakDays,
                  bestStreak: bestStreak,
                  weekDays: activity.weekDays,
                ),
                const SizedBox(height: 20),
                ProgressGoalsSection(
                  morningDone: activity.morningDone,
                  eveningDone: activity.eveningDone,
                  pagesToday: activity.pagesToday,
                  prayersToday: activity.prayersToday,
                  audioMinutesToday: activity.audioMinutesToday,
                  hifzStreak: hifzStreak,
                ),
              ],
            ),
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 44),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Text(
                    'تعذّر تحميل إحصائياتك الآن.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => ref.invalidate(_profileActivityProvider),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const ChallengesGroupsCard(),
          const SizedBox(height: 24),
          if (activityAsync case AsyncData(:final value))
            AchievementBadgesGrid(
              streakDays: streakDays,
              fajrStreak: fajrStreak,
              totalTasbih: value.totalTasbih,
              pages30Days: value.pages30Days,
              audioMinutes30Days: value.audioMinutes30Days,
            ),
        ],
        ),
      ),
    );
  }
}

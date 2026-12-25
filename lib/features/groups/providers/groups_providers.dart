import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/tasbih_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/data/user/user_providers.dart';
import '../../../core/data/user/user_repository.dart';
import '../../azkar/azkar_progress.dart';
import '../../azkar/azkar_repository.dart';
import '../../notifications/adhan_notification_service.dart';
import '../../prayer/prayer_times_service.dart' show prayerLogicalDay;
import '../models/faith_group.dart';
import '../services/groups_service.dart';

/// موفر استماع شامل لجميع تشجيعات المجموعات الواردة
final globalNudgesListenerProvider = Provider<void>((ref) {
  try {
    final groupIdsAsync = ref.watch(myGroupIdsProvider);
    final currentUid = GroupsService.instance.currentUserId;
    if (currentUid == null) return;

    final groupIds = groupIdsAsync.value ?? [];
    for (final gId in groupIds) {
      ref.listen<AsyncValue<List<GroupNudge>>>(
        groupNudgesStreamProvider(gId),
        (prev, next) {
          final list = next.value ?? [];
          if (list.isNotEmpty) {
            final latest = list.first;
            if (latest.toUserId == currentUid &&
                DateTime.now().difference(latest.sentAt).inMinutes < 5) {
              final prevLatestId =
                  prev?.value?.isNotEmpty == true ? prev!.value!.first.id : null;
              if (latest.id != prevLatestId) {
                AdhanNotificationService.instance.showInstantAlert(
                  id: 888000 + latest.id.hashCode.abs() % 1000,
                  title: 'تشجيع من ${latest.fromUserName}',
                  body: latest.message,
                );
              }
            }
          }
        },
      );
    }
  } catch (e) {
    // Firebase may not be initialized in test runner
  }
});

/// قائمة معرفات المجموعات التي ينتمي إليها المستخدم
final myGroupIdsProvider =
    AsyncNotifierProvider<MyGroupIdsNotifier, List<String>>(
  MyGroupIdsNotifier.new,
);

class MyGroupIdsNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() async {
    return GroupsService.instance.getMyGroupIds();
  }

  Future<void> reload() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => GroupsService.instance.getMyGroupIds());
  }

  Future<void> addGroup(String id) async {
    final current = state.value ?? [];
    if (!current.contains(id)) {
      state = AsyncValue.data([...current, id]);
    }
  }

  Future<void> removeGroup(String id) async {
    final current = state.value ?? [];
    state = AsyncValue.data(current.where((i) => i != id).toList());
  }
}

/// موفر تدفق بيانات مجموعة واحدة
final groupStreamProvider =
    StreamProvider.family<FaithGroup?, String>((ref, groupId) {
  return GroupsService.instance.streamGroup(groupId);
});

/// موفر تدفق أعضاء المجموعة وترتيبهم
final groupMembersStreamProvider =
    StreamProvider.family<List<GroupMember>, String>((ref, groupId) {
  return GroupsService.instance.streamMembers(groupId);
});

/// موفر تدفق رسائل التشجيع والتذكيرات
final groupNudgesStreamProvider =
    StreamProvider.family<List<GroupNudge>, String>((ref, groupId) {
  return GroupsService.instance.streamNudges(groupId);
});

/// حساب التقدّم الحالي لأعمال اليوم والليلة للمستخدم من البيانات المحلية
/// بالمعادلة العادلة: مسجد ٨ / جماعة ٧ / منفرد ٥ / قضاء ٢.٥، قرآن ١ لكل صفحة حتى ٢٠،
/// أذكار باحتساب جزئي مباشر، سنن ٣ حتى ٥، وتسبيح لليوم فقط.
final myDailyDeedsProgressProvider = Provider<DailyDeedsProgress>((ref) {
  ref.watch(categoryStreakVersionProvider);
  final repo = ref.watch(userRepositoryProvider);
  final tasbih = ref.watch(tasbihPrefsProvider);
  final sp = ref.watch(sharedPreferencesProvider);
  final loc = ref.watch(locationPrefsProvider);
  final azkarProg = ref.watch(azkarProgressProvider);
  final allAzkar = ref.watch(azkarListProvider).value ?? const <Dhikr>[];

  final logicalDay = prayerLogicalDay(
    lat: loc.lat,
    lon: loc.lon,
    methodKey: loc.calculationMethod,
  );
  final dateKey =
      '${logicalDay.year.toString().padLeft(4, '0')}-${logicalDay.month.toString().padLeft(2, '0')}-${logicalDay.day.toString().padLeft(2, '0')}';

  // الصلوات الخمس المفروضة بنقاط متفاوتة حسب صفة الأداء
  final prayers = [
    ('fajr', UserCategories.fajr),
    ('dhuhr', UserCategories.dhuhr),
    ('asr', UserCategories.asr),
    ('maghrib', UserCategories.maghrib),
    ('isha', UserCategories.isha),
  ];
  var prayersCount = 0;
  var prayerPts = 0.0;
  for (final p in prayers) {
    final status = sp.getString('prayer_perf_${p.$1}_$dateKey');
    final completedFlag = repo.completedTodayFor(p.$2);
    if (status == 'masjid') {
      prayersCount++;
      prayerPts += 8.0;
    } else if (status == 'jamaah') {
      prayersCount++;
      prayerPts += 7.0;
    } else if (status == 'on_time') {
      prayersCount++;
      prayerPts += 5.0;
    } else if (status == 'qadaa') {
      prayersCount++;
      prayerPts += 2.5;
    } else if (status != 'missed' && completedFlag) {
      prayersCount++;
      prayerPts += 5.0;
    }
  }

  // السنن والنوافل (الرواتب، الضحى، قيام الليل)
  var sunnahCount = 0;
  if (repo.completedTodayFor(UserCategories.sunnahDuha)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.sunnahFajrQabliyah)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.sunnahDhuhrQabliyah)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.sunnahDhuhrBadiyah)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.sunnahAsrQabliyah)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.sunnahMaghribQabliyah)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.sunnahMaghribBadiyah)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.sunnahIshaBadiyah)) sunnahCount++;
  if (repo.completedTodayFor(UserCategories.qiyam)) sunnahCount++;

  // الأذكار مع احتساب جزئي فوري أثناء القراءة
  final morningList = allAzkar.where((d) => d.appliesTo(AzkarPeriod.morning)).toList();
  final eveningList = allAzkar.where((d) => d.appliesTo(AzkarPeriod.evening)).toList();
  final morningRead = morningList
      .where((d) => (azkarProg[(AzkarPeriod.morning, d.order)] ?? d.count) <= 0)
      .length;
  final eveningRead = eveningList
      .where((d) => (azkarProg[(AzkarPeriod.evening, d.order)] ?? d.count) <= 0)
      .length;
  final morningDone = repo.completedTodayFor(UserCategories.morningAzkar) ||
      (morningList.isNotEmpty && morningRead >= morningList.length);
  final eveningDone = repo.completedTodayFor(UserCategories.eveningAzkar) ||
      (eveningList.isNotEmpty && eveningRead >= eveningList.length);
  final sleepDone = repo.completedTodayFor(UserCategories.nightAzkar);

  // الورد اليومي (صفحات قراءة القرآن الفعلية المسجلة اليوم فقط)
  final actualPagesToday = repo.todayPagesReadCount;

  return DailyDeedsProgress(
    prayersCompleted: prayersCount,
    prayerPointsOverride: prayerPts,
    sunnahCount: sunnahCount,
    morningAzkar: morningDone,
    eveningAzkar: eveningDone,
    sleepAzkar: sleepDone,
    morningAzkarDone: morningRead,
    morningAzkarTotal: morningList.length,
    eveningAzkarDone: eveningRead,
    eveningAzkarTotal: eveningList.length,
    quranPages: actualPagesToday,
    tasbihCount: tasbih.todayCount,
  );
});

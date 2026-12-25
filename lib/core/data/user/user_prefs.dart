import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup_service.dart';
import 'user_database.dart' show AyahNote;
import 'user_providers.dart';
import 'user_repository.dart';

/// علامات مرجعية وآخر صفحة قراءة وسلسلة الأيام — واجهة رقيقة فوق
/// [UserRepository] (`user.db` بـdrift). كانت تُخزَّن مباشرة بـ
/// `SharedPreferences`؛ الهجرة كاملة الآن (`prefs_migration.dart`)، هذه
/// الفئة أُبقيت بنفس التوقيعات تماماً لتفادي تغيير كل الشاشات المستهلِكة.
class UserPrefs {
  UserPrefs(this._repo);
  final UserRepository _repo;

  Set<int> get bookmarkedAyahIds => _repo.bookmarkedAyahIds;

  Future<void> toggleBookmark(int ayahId) => _repo.toggleBookmark(ayahId);

  bool isBookmarked(int ayahId) => _repo.isBookmarked(ayahId);

  int? get lastReadPage => _repo.lastReadPage;

  Future<void> setLastReadPage(int page) => _repo.setLastReadPage(page);

  int get streakDays => _repo.streakDays;

  String? get streakLastDay => _repo.streakLastDay;

  Future<void> restoreStreakFromCloud({required int days, String? lastDay}) =>
      _repo.restoreStreakFromCloud(days: days, lastDay: lastDay);

  bool get readToday => _repo.readToday;

  int get todayPagesReadCount => _repo.todayPagesReadCount;

  int get activeStreakDays => _repo.activeStreakDays;

  Future<void> bumpStreakIfNewDay() => _repo.bumpStreakIfNewDay();

  // --- سلاسل استمرار مستقلة لكل نشاط (راجع UserCategories) ---

  int streakDaysFor(String category) => _repo.streakDaysFor(category);

  int activeStreakDaysFor(String category) => _repo.activeStreakDaysFor(category);

  int fardPrayersStreakDays({bool activeOnly = true}) =>
      _repo.fardPrayersStreakDays(activeOnly: activeOnly);

  bool completedTodayFor(String category) => _repo.completedTodayFor(category);

  bool completedOnFor(String category, String dateKey) =>
      _repo.completedOnFor(category, dateKey);

  int? daysSinceLastCompletionFor(String category) =>
      _repo.daysSinceLastCompletionFor(category);

  Future<void> bumpCategoryStreakIfNewDay(String category, {DateTime? onDay}) =>
      _repo.bumpCategoryStreakIfNewDay(category, onDay: onDay);

  Future<void> reloadCategoryStreaks() => _repo.reloadCategoryStreaks();

  /// إتمام آخر ٧ أيام (اليوم آخرها) — راجع `UserRepository.weekCompletionFor`.
  Future<List<bool>> weekCompletionFor(String category) =>
      _repo.weekCompletionFor(category);

  /// إتمام الأيام الثابتة من السبت إلى الجمعة للأسبوع الحالي
  Future<List<bool>> fixedWeekCompletionFor(String category) =>
      _repo.fixedWeekCompletionFor(category);

  Future<List<bool>> activityWeekCompletion() => _repo.activityWeekCompletion();

  // --- تذكيرات أنشطة عامة (راجع UserRepository) ---

  bool reminderEnabledFor(String category) =>
      _repo.reminderEnabledFor(category);
  int? reminderHourFor(String category) => _repo.reminderHourFor(category);
  int reminderMinuteFor(String category) => _repo.reminderMinuteFor(category);

  Future<void> setActivityReminder(
    String category, {
    required bool enabled,
    int? hour,
    int? minute,
  }) => _repo.setActivityReminder(
    category,
    enabled: enabled,
    hour: hour,
    minute: minute,
  );

  // --- تذكير قيام الليل ---

  bool get qiyamEnabled => _repo.qiyamEnabled;
  int? get qiyamHour => _repo.qiyamHour;
  int get qiyamMinute => _repo.qiyamMinute;

  Future<void> setQiyamReminder({
    required bool enabled,
    int? hour,
    int? minute,
  }) => _repo.setQiyamReminder(enabled: enabled, hour: hour, minute: minute);

  // --- صوت الأذان (المؤذن) ---

  String get adhanVoiceId => _repo.adhanVoiceId;

  Future<void> setAdhanVoiceId(String id) => _repo.setAdhanVoiceId(id);

  int prayerOffsetFor(String prayerKey) => _repo.prayerOffsetFor(prayerKey);
  Future<void> setPrayerOffsetFor(String prayerKey, int minutes) =>
      _repo.setPrayerOffsetFor(prayerKey, minutes);

  int get preAdhanMinutes => _repo.preAdhanMinutes;
  Future<void> setPreAdhanMinutes(int minutes) =>
      _repo.setPreAdhanMinutes(minutes);

  int preAdhanMinutesFor(String prayerKey) =>
      _repo.preAdhanMinutesFor(prayerKey);
  Future<void> setPreAdhanMinutesFor(String prayerKey, int minutes) =>
      _repo.setPreAdhanMinutesFor(prayerKey, minutes);

  bool iqamahNotificationEnabledFor(String prayerKey) =>
      _repo.iqamahNotificationEnabledFor(prayerKey);
  Future<void> setIqamahNotificationEnabledFor(
    String prayerKey,
    bool enabled,
  ) => _repo.setIqamahNotificationEnabledFor(prayerKey, enabled);

  int iqamahMinutesFor(String prayerKey) => _repo.iqamahMinutesFor(prayerKey);
  Future<void> setIqamahMinutesFor(String prayerKey, int minutes) =>
      _repo.setIqamahMinutesFor(prayerKey, minutes);

  String adhanVoiceFor(String prayerKey) => _repo.adhanVoiceFor(prayerKey);
  Future<void> setAdhanVoiceFor(String prayerKey, String voiceId) =>
      _repo.setAdhanVoiceFor(prayerKey, voiceId);
  Future<void> clearPerPrayerVoices() => _repo.clearPerPrayerVoices();

  String adhanModeFor(String prayerKey) => _repo.adhanModeFor(prayerKey);
  Future<void> setAdhanModeFor(String prayerKey, String mode) =>
      _repo.setAdhanModeFor(prayerKey, mode);

  // --- فواصل المصحف (راجع BookmarkTypes) ---

  int? activityBookmarkAyah(String type) => _repo.activityBookmarkAyah(type);

  Future<void> setActivityBookmark(String type, int ayahId) =>
      _repo.setActivityBookmark(type, ayahId);

  Future<void> clearActivityBookmark(String type) =>
      _repo.clearActivityBookmark(type);

  // --- تصنيف ملوَّن حرّ متعدّد الآيات (راجع AyahColorTags) ---

  Set<int> ayahColorTagsFor(String type) => _repo.ayahColorTagsFor(type);
  Set<String> colorTagsForAyah(int ayahId) => _repo.colorTagsForAyah(ayahId);
  Future<void> toggleAyahColorTag(String type, int ayahId) =>
      _repo.toggleAyahColorTag(type, ayahId);

  // --- أقسام مفضَّلة من مكتبة حصن المسلم ---

  bool isAzkarFavorite(int categoryId) => _repo.isAzkarFavorite(categoryId);

  Set<int> get azkarFavoriteCategoryIds => _repo.azkarFavoriteCategoryIds;

  Future<void> toggleAzkarFavorite(int categoryId) =>
      _repo.toggleAzkarFavorite(categoryId);

  // --- عدد آيات جلسات قيام الليل ---

  Future<int> qiyamAyahCountFor(String dateKey) =>
      _repo.qiyamAyahCountFor(dateKey);

  Future<int> addQiyamAyahCount(String dateKey, int delta) =>
      _repo.addQiyamAyahCount(dateKey, delta);

  // --- نسخ احتياطي محلي (راجع backup_service.dart) ---

  BackupService get backup => _repo.backup;

  // --- إعداد متابعة "هل صليت؟" (التسجيل نفسه عبر CategoryStreaks الموجود) ---

  bool get prayerCheckinEnabled => _repo.prayerCheckinEnabled;
  int get prayerCheckinFirstDelayMinutes =>
      _repo.prayerCheckinFirstDelayMinutes;

  Future<void> setPrayerCheckinSettings({
    required bool enabled,
    int? firstDelayMinutes,
  }) => _repo.setPrayerCheckinSettings(
    enabled: enabled,
    firstDelayMinutes: firstDelayMinutes,
  );
  Future<void> setPrayerCheckinEnabled(bool enabled) =>
      setPrayerCheckinSettings(enabled: enabled);

  // --- تنبيه "أذكار بعد الصلاة" (مستقل عن متابعة "هل صليت؟" أعلاه) ---

  bool get postPrayerAzkarEnabled => _repo.postPrayerAzkarEnabled;
  int get postPrayerAzkarDelayMinutes => _repo.postPrayerAzkarDelayMinutes;

  Future<void> setPostPrayerAzkarSettings({
    required bool enabled,
    int? delayMinutes,
  }) => _repo.setPostPrayerAzkarSettings(
    enabled: enabled,
    delayMinutes: delayMinutes,
  );

  Future<void> setPostPrayerAzkarEnabled(bool enabled) =>
      _repo.setPostPrayerAzkarSettings(enabled: enabled);

  // --- تذكير "السنن الرواتب" (مستقل عن أذكار بعد الصلاة أعلاه) ---

  bool get rawatibEnabled => _repo.rawatibEnabled;
  Future<void> setRawatibEnabled(bool enabled) =>
      _repo.setRawatibEnabled(enabled);

  // --- "تحدي شخصي يومي عشوائي" ---

  bool get dailyChallengeCompletedToday => _repo.dailyChallengeCompletedToday;
  Future<void> markDailyChallengeCompletedToday() =>
      _repo.markDailyChallengeCompletedToday();

  // --- وضع "لا تُزعجني وقت القراءة" (راجع dnd_service.dart) ---

  bool get dndWhileReadingEnabled => _repo.dndWhileReadingEnabled;

  Future<void> setDndWhileReadingEnabled(bool value) =>
      _repo.setDndWhileReadingEnabled(value);

  // --- وضع "الصامت التلقائي وقت الصلاة" ---

  bool get dndDuringPrayerEnabled => _repo.dndDuringPrayerEnabled;

  Future<void> setDndDuringPrayerEnabled(bool value) =>
      _repo.setDndDuringPrayerEnabled(value);

  // --- نسخ احتياطي سحابي دوري تلقائي (راجع CloudSyncController.maybeAutoSync) ---

  bool get autoCloudBackupEnabled => _repo.autoCloudBackupEnabled;

  Future<void> setAutoCloudBackupEnabled(bool value) =>
      _repo.setAutoCloudBackupEnabled(value);

  // --- لوحة ألوان صفحة المصحف ---

  String get mushafPaletteId => _repo.mushafPaletteId;

  Future<void> setMushafPaletteId(String id) => _repo.setMushafPaletteId(id);

  String get mushafNightMode => _repo.mushafNightMode;

  Future<void> setMushafNightMode(String mode) =>
      _repo.setMushafNightMode(mode);

  // --- لون تمييز التطبيق العام ---

  String get accentColorId => _repo.accentColorId;

  Future<void> setAccentColorId(String id) => _repo.setAccentColorId(id);

  // --- اسم المستخدم والملف الشخصي ---
  bool get excusedModeEnabled => _repo.excusedModeEnabled;
  DateTime? get excusedStartedAt => _repo.excusedStartedAt;
  Future<void> setExcusedModeEnabled(bool enabled, {DateTime? now}) =>
      _repo.setExcusedModeEnabled(enabled, now: now);

  String get userName => _repo.userName;
  Future<void> setUserName(String name) => _repo.setUserName(name);

  String get userAvatar => _repo.userAvatar;
  Future<void> setUserAvatar(String avatar) => _repo.setUserAvatar(avatar);

  // --- إعداد أذكار وأدعية كل ساعة ---
  bool get hourlyDhikrEnabled => _repo.hourlyDhikrEnabled;
  int get hourlyDhikrStartHour => _repo.hourlyDhikrStartHour;
  int get hourlyDhikrEndHour => _repo.hourlyDhikrEndHour;
  int get hourlyDhikrIntervalHours => _repo.hourlyDhikrIntervalHours;
  int get hourlyDhikrIntervalMinutes => _repo.hourlyDhikrIntervalMinutes;

  Future<void> setHourlyDhikr({
    required bool enabled,
    int? startHour,
    int? endHour,
    int? intervalMinutes,
    int? intervalHours,
  }) => _repo.setHourlyDhikr(
    enabled: enabled,
    startHour: startHour,
    endHour: endHour,
    intervalMinutes: intervalMinutes,
    intervalHours: intervalHours,
  );

  // --- تكرار عام (بالدقائق) لأي تذكير — راجع `UserRepository` ---
  int? reminderIntervalMinutesFor(String category) =>
      _repo.reminderIntervalMinutesFor(category);

  Future<void> setReminderIntervalMinutes(String category, int? minutes) =>
      _repo.setReminderIntervalMinutes(category, minutes);

  // --- ملاحظات الآيات (راجع AyahNotes/ayah_actions_sheet.dart) ---

  Future<String?> noteForAyah(int ayahId) => _repo.noteForAyah(ayahId);

  Future<void> setNoteForAyah(int ayahId, String text) =>
      _repo.setNoteForAyah(ayahId, text);

  Future<void> clearNoteForAyah(int ayahId) => _repo.clearNoteForAyah(ayahId);

  Future<Set<int>> notedAyahIds() => _repo.notedAyahIds();

  Future<List<AyahNote>> allNotes() => _repo.allNotes();

  // --- سجل القراءة/الاستماع/السبحات التراكمي (راجع UserRepository) ---

  Future<void> logReadingSession({
    required int pagesRead,
    int ayahsRead = 0,
    int minutesSpent = 0,
  }) => _repo.logReadingSession(
    pagesRead: pagesRead,
    ayahsRead: ayahsRead,
    minutesSpent: minutesSpent,
  );

  Future<void> logAudioSeconds(int seconds) => _repo.logAudioSeconds(seconds);

  Future<void> logTasbihCompletion(String azkarKey, int count) =>
      _repo.logTasbihCompletion(azkarKey, count);

  Future<({int pages, int ayahs, int minutes})> getReadingLog(int days) =>
      _repo.getReadingLog(days);

  Future<int> getAudioMinutes(int days) => _repo.getAudioMinutes(days);

  Future<DateTime?> getTasbihLastCompleted(String azkarKey) =>
      _repo.getTasbihLastCompleted(azkarKey);

  Future<({int pages, int minutes, int azkarCount, int prayersConfirmed})>
  eveningSummaryStatsToday() => _repo.eveningSummaryStatsToday();

  // --- استعادة/دمج من مزامنة سحابية اختيارية (راجع UserRepository) ---

  Future<List<String>> getDeletedKhatmaStartDates() =>
      _repo.getDeletedKhatmaStartDates();

  Future<void> applyDeletedKhatmaDatesFromCloud(List<String> dates) =>
      _repo.applyDeletedKhatmaDatesFromCloud(dates);

  Future<List<String>> getDeletedHifzCreatedDates() =>
      _repo.getDeletedHifzCreatedDates();

  Future<void> applyDeletedHifzDatesFromCloud(List<String> dates) =>
      _repo.applyDeletedHifzDatesFromCloud(dates);

  Future<void> mergeKhatmaPlansFromCloud(List<Map<String, dynamic>> plans) =>
      _repo.mergeKhatmaPlansFromCloud(plans);

  Future<void> mergeHifzPlansFromCloud(List<Map<String, dynamic>> plans) =>
      _repo.mergeHifzPlansFromCloud(plans);

  Future<void> mergeBookmarksFromCloud(List<int> ayahIds) =>
      _repo.mergeBookmarksFromCloud(ayahIds);

  Future<void> mergeAzkarFavoritesFromCloud(List<int> categoryIds) =>
      _repo.mergeAzkarFavoritesFromCloud(categoryIds);
}

/// `SharedPreferences` تبقى للإعدادات البسيطة فقط (تصميم-النظام.md
/// القرار المعماري #٦) — علم الهجرة ووضع الثيم، لا بيانات مستخدم حقيقية.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'يُهيَّأ بـ overrideWithValue داخل main() قبل تشغيل التطبيق',
  );
});

final userPrefsProvider = Provider<UserPrefs>((ref) {
  return UserPrefs(ref.watch(userRepositoryProvider));
});

/// إشعار بسيط يُعاد بناؤه عند تبديل علامة — الودجتات يلي بتراقب علامات
/// آية معيّنة تستخدم `bookmarkVersionProvider` لإجبار إعادة القراءة من
/// [UserPrefs] (التخزين نفسه متزامن عبر الذاكرة المؤقتة، لا حاجة لـ Stream).
class BookmarkVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final bookmarkVersionProvider = NotifierProvider<BookmarkVersionNotifier, int>(
  BookmarkVersionNotifier.new,
);

/// نفس نمط `bookmarkVersionProvider` — يجبر إعادة قراءة `noteForAyah` بعد
/// حفظ/حذف ملاحظة (`ayah_actions_sheet.dart`)، بما إنها استعلام مباشر من
/// القرص عند الطلب لا ذاكرة مؤقتة (`FutureProvider.family` بلا هذا لا يعيد
/// الجلب تلقائياً بعد كتابة خارجية).
class AyahNoteVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final ayahNoteVersionProvider = NotifierProvider<AyahNoteVersionNotifier, int>(
  AyahNoteVersionNotifier.new,
);

/// نفس نمط `bookmarkVersionProvider` — إجبار إعادة بناء الودجتات المراقِبة
/// لسلاسل الاستمرار المستقلة (`streakDaysFor`/`completedTodayFor`) أو
/// إعداد قيام الليل بعد أي تغيير، بما إنها كلها بذاكرة مؤقتة متزامنة بلا
/// Stream خاص بها.
class CategoryStreakVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final categoryStreakVersionProvider =
    NotifierProvider<CategoryStreakVersionNotifier, int>(
      CategoryStreakVersionNotifier.new,
    );

/// نفس النمط — إجبار إعادة بناء قائمة مكتبة الأذكار عند تبديل تفضيل.
class AzkarFavoriteVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final azkarFavoriteVersionProvider =
    NotifierProvider<AzkarFavoriteVersionNotifier, int>(
      AzkarFavoriteVersionNotifier.new,
    );

/// نفس النمط — إجبار إعادة بناء منتقي صوت الأذان (`settings_screen.dart`)
/// عند تبديل الصوت المختار.
class AdhanVoiceVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final adhanVoiceVersionProvider =
    NotifierProvider<AdhanVoiceVersionNotifier, int>(
      AdhanVoiceVersionNotifier.new,
    );

/// إشعار إعادة بناء عند تبديل وضع «العذر الشرعي».
class ExcusedModeVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final excusedModeVersionProvider =
    NotifierProvider<ExcusedModeVersionNotifier, int>(
      ExcusedModeVersionNotifier.new,
    );

/// نفس النمط — إجبار إعادة بناء الودجتات المراقِبة لفواصل المصحف
/// (`ActivityBookmarks`) بعد ضبط/حذف أي منها.
class ActivityBookmarkVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final activityBookmarkVersionProvider =
    NotifierProvider<ActivityBookmarkVersionNotifier, int>(
      ActivityBookmarkVersionNotifier.new,
    );

/// نفس النمط — إجبار إعادة بناء الودجتات المراقِبة للتصنيف الملوَّن الحرّ
/// (`AyahColorTags`) بعد تبديل أي تصنيف على أي آية.
class AyahColorTagVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final ayahColorTagVersionProvider =
    NotifierProvider<AyahColorTagVersionNotifier, int>(
      AyahColorTagVersionNotifier.new,
    );

/// نفس النمط — إجبار إعادة بناء صفحة المصحف عند تبديل لوحة الألوان
/// (`settings_screen.dart` → `mushaf_screen.dart`/`mushaf_page_widget.dart`).
class MushafPaletteVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final mushafPaletteVersionProvider =
    NotifierProvider<MushafPaletteVersionNotifier, int>(
      MushafPaletteVersionNotifier.new,
    );

/// نفس النمط — إجبار إعادة بناء `MaterialApp` (`main.dart`) عند تبديل لون
/// تمييز التطبيق (`settings_screen.dart`).
class AccentColorVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final accentColorVersionProvider =
    NotifierProvider<AccentColorVersionNotifier, int>(
      AccentColorVersionNotifier.new,
    );

class UserNameVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final userNameVersionProvider = NotifierProvider<UserNameVersionNotifier, int>(
  UserNameVersionNotifier.new,
);

class HourlyDhikrVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final hourlyDhikrVersionProvider =
    NotifierProvider<HourlyDhikrVersionNotifier, int>(
      HourlyDhikrVersionNotifier.new,
    );

class ActivityReminderVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final activityReminderVersionProvider =
    NotifierProvider<ActivityReminderVersionNotifier, int>(
      ActivityReminderVersionNotifier.new,
    );

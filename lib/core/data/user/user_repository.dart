import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_accent_colors.dart' show kAppAccentColors;
import 'backup_service.dart';
// إخفاء أسماء DataClass المولّدة من drift لأنها تتطابق مع نماذج النطاق
// (HifzPlan/KhatmaPlan/CustomHabit) — في الملف الأصلي كانت النماذج معرّفة
// محلياً فتتظلّل الأسماء المستوردة تلقائياً؛ بعد نقلها لملف مستقل لزم
// الإخفاء الصريح كي يبقى المعنى نفسه (نماذج النطاق هي المستخدمة هون،
// مو صفوف الجداول المولّدة).
import 'user_database.dart' hide CustomHabit, HifzPlan, KhatmaPlan;
import 'user_repository_models.dart';

// نماذج البيانات (KhatmaPlan/HifzPlan/UserCategories/CustomHabit/
// BookmarkTypes) مفكّكة بملف مستقل لتقليل حجم هذا الملف — إعادة
// تصديرها من هنا حتى لا ينكسر أي مستهلك قديم يستوردها من user_repository.
export 'user_repository_models.dart';

/// واجهة واحدة فوق `user.db` تحلّ محل خمس فئات `*_prefs.dart` كانت تغلّف
/// `SharedPreferences` مباشرة. تحتفظ بنسخة كاملة بالذاكرة (`_bookmarks`،
/// `_lastPage`...) تُحمَّل مرة واحدة بـ [preload] عند إقلاع التطبيق —
/// نفس نمط `await SharedPreferences.getInstance()` قبل `runApp` — حتى
/// تبقى القراءات **متزامنة** لكل الشاشات المستهلِكة (`user_prefs.dart`
/// وأخواتها) بلا إعادة كتابتها كلها بـ `FutureProvider`/`AsyncValue`. كل
/// كتابة تُحدِّث الذاكرة فوراً ثم تُخزَّن بـdrift بالخلفية.
class UserRepository {
  static UserRepository? currentInstance;

  UserRepository(this._db) {
    currentInstance = this;
  }
  final UserDatabase _db;

  Set<int> _bookmarks = {};
  int? _lastPage;
  int _streakDays = 0;
  String? _streakLastDay;
  List<KhatmaPlan> _khatmaPlans = [];
  int _historicalCompletedKhatmas = 0;
  // سجل قراءة الختمة الفعلي — مجموعة صفحات فريدة لكل خطة (كل الأيام) وأخرى
  // لليوم الحالي. تُحمَّل من `KhatmaReadingLog` بـ[preload] وتُحدَّث مع كل
  // تسجيل، فتصبح `readToday` و`pagesRead` حقيقيين لا مشتقّين من الجدول.
  final Map<int, Set<int>> _khatmaReadPages = {};
  final Map<int, Set<int>> _khatmaTodayPages = {};
  String _khatmaTodayKey = _isoDateKey(DateTime.now());
  int _todayReadingLogPages = 0;
  String _todayReadingLogKey = _isoDateKey(DateTime.now());
  String _reciterId = 'husary';
  double _speed = 1.0;
  bool _liveListenEnabled = false;
  // وضع "استماع فقط" — تشغيل صوتي متسلسل للسور بلا تفاعل لمسي، ينتقل
  // تلقائياً للسورة التالية عند انتهاء كل سورة (راجع `QuranAudioController`).
  // SharedPreferences مباشرة (لا جدول `AudioSettings` الـDrift كـ
  // `liveListenEnabled` — تفادياً لهجرة مخطط جديدة لإعداد بسيط).
  bool _listenOnlyModeEnabled = false;
  // وضع "لا تُزعجني وقت القراءة" — راجع `lib/core/platform/dnd_service.dart`.
  // معطَّل افتراضياً عمداً (خلافاً لبقية إعدادات هالملف) — كتم كل إشعارات
  // الجهاز تأثير نظام واسع يستحق موافقة صريحة أولى لا تفعيلاً ضمنياً.
  bool _dndWhileReadingEnabled = false;
  // وضع "الصامت التلقائي وقت الصلاة" — كتم إشعارات وصوت الجهاز وقت الصلاة
  bool _dndDuringPrayerEnabled = false;
  bool _excusedModeEnabled = false;
  DateTime? _excusedCurrentStart;
  List<({DateTime start, DateTime end})> _excusedPeriods = [];
  bool _autoCloudBackupEnabled = true;
  double? _lat;
  double? _lon;
  String? _cityName;
  String _calcMethod = 'ummAlQura';
  int _tasbihCount = 0;
  final Map<String, int> _categoryStreakDays = {};
  final Map<String, String?> _categoryStreakLastDay = {};
  bool _qiyamEnabled = false;
  int? _qiyamHour;
  int _qiyamMinute = 0;
  final Map<String, ({bool enabled, int? hour, int minute})>
  _activityReminders = {};
  Set<int> _azkarFavoriteCategoryIds = {};
  List<HifzPlan> _hifzPlans = [];
  int _historicalCompletedHifzPlans = 0;
  bool _hifzEnabled = false;
  int? _hifzHour;
  int _hifzMinute = 0;
  String _adhanVoiceId = 'adhan_ibrahim_madani';
  final Map<String, int> _activityBookmarks = {};
  // نوع → مجموعة معرّفات آيات مصنَّفة بهذا اللون — راجع توثيق
  // `AyahColorTags` بـ`user_tables.dart` لسبب وجود هذا بجانب
  // `_activityBookmarks`/`_bookmarks` أعلاه بدل توحيدهم.
  final Map<String, Set<int>> _ayahColorTags = {};
  final Map<String, bool> _adhanNotifEnabled = {};
  String _mushafPaletteId = 'default';
  String _mushafNightMode = 'auto';
  String _accentColorId = 'emerald';
  bool _prayerCheckinEnabled = false;
  int _prayerCheckinFirstDelayMinutes = 15;
  // تنبيه "أذكار بعد الصلاة" — إعداد مستقل تماماً عن متابعة "هل صليت؟"
  // وعن تنبيه الأذان نفسه (بطلب صريح بالتودو)، بطلق إشعاراً واحداً لكل
  // صلاة بعد دخول وقتها بمدة [_postPrayerAzkarDelayMinutes] القابلة
  // للتخصيص، بغضّ النظر عن تفعيل متابعة "هل صليت؟" من عدمه.
  bool _postPrayerAzkarEnabled = false;
  int _postPrayerAzkarDelayMinutes = 5;
  // تذكير "السنن الرواتب" — إعداد مستقل عن أذكار بعد الصلاة أعلاه، معطَّل
  // افتراضياً (خلافاً لأذكار بعد الصلاة) لأنه إضافة جديدة لم يخترها المستخدم
  // بعد، بخلاف "أذكار بعد الصلاة" الموجودة أصلاً بالتطبيق ومفعَّلة افتراضياً.
  bool _rawatibEnabled = false;
  // "تحدي شخصي يومي عشوائي" — راجع `daily_challenge.dart` بمجلد `home/`
  // لمنطق اختيار نص التحدي نفسه (دالة نقية بلا تخزين). هون فقط علم "أُنجز
  // اليوم؟" بنفس نمط `readToday` أعلاه (مقارنة تاريخ اليوم بآخر تاريخ إنجاز
  // مخزَّن) — لا حاجة لتخزين نص التحدي نفسه، يُعاد اشتقاقه من التاريخ حتماً.
  String? _dailyChallengeCompletedDateKey;
  List<CustomHabit> _customHabits = [];
  String _userName = '';
  String _userAvatar = '';
  bool _hourlyDhikrEnabled = false;
  int _hourlyDhikrStartHour = 9;
  int _hourlyDhikrEndHour = 21;
  // كل كم ساعة يتكرر إشعار الذكر/الدعاء ضمن الفترة أعلاه — بطلب صاحب
  // المشروع "خلي المستخدم يقرر... كل كم يبعث ذكر او اشعار" (كان ثابتاً
  // كل ساعة بلا أي تحكّم).
  int _hourlyDhikrIntervalHours = 1;
  int _hourlyDhikrIntervalMinutes = 60;

  /// تكرار كل تذكير عام (بالدقائق) — `null` يعني "مرة واحدة باليوم/الأسبوع"
  /// (السلوك الافتراضي القديم). مفتاح الخريطة هو نفس مفتاح الفئة المستخدَم
  /// بـ[ActivityReminders] أو مفتاح مخصَّص للسنن (`sunnah_kahf` مثلاً) —
  /// **مخزَّنة كخريطة JSON واحدة بـSharedPreferences** لا عمود drift جديد
  /// (تُستخدَم بمفاتيح ديناميكية غير معروفة سلفاً)، بطلب صاحب المشروع
  /// "بقدر اضيف التكرارات على كل التذكيرات... الصلاة على النبي وغيرها".
  Map<String, int> _reminderIntervalMinutes = {};

  int _preAdhanMinutes = 0;
  final Map<String, int> _iqamahMinutes = {
    'fajr': 20,
    'dhuhr': 15,
    'asr': 15,
    'maghrib': 10,
    'isha': 15,
  };
  final Map<String, bool> _iqamahNotifEnabled = {};
  final Map<String, int> _perPrayerPreAdhan = {};
  final Map<String, String> _perPrayerVoices = {};
  final Map<String, String> _perPrayerModes = {};
  final Map<String, int> _prayerOffsets = {};

  bool _preloaded = false;
  Object? _preloadError;

  /// يرجع الخطأ الذي حدث أثناء [preload] لو فشل، أو `null` لو نجح التحميل.
  Object? get preloadError => _preloadError;

  /// هل اكتمل التحميل المسبق بنجاح.
  bool get isPreloaded => _preloaded;

  /// النسخ الاحتياطي المحلي (`backup_service.dart`) يحتاج وصولاً مباشراً
  /// لاتصال drift الحقيقي — لا نسخة منفصلة عبر `userDatabaseProvider`
  /// (غير مستخدَم فعلياً بالتشغيل، راجع توثيقه بـ`user_providers.dart`؛
  /// `main()` يبني `_db` يدوياً ويمرّره هون مباشرة).
  BackupService get backup => BackupService(_db);

  /// يُستدعى مرة واحدة بـ`main()` بعد الهجرة (`prefs_migration.dart`)
  /// وقبل `runApp` — يملأ كل الحقول أعلاه من `user.db` دفعة واحدة.
  Future<void> preload() async {
    if (_preloaded) return;

    try {
      try {
        final sp = await SharedPreferences.getInstance();
        _userName = sp.getString('user_display_name') ?? '';
        _userAvatar = sp.getString('user_profile_avatar') ?? '';
        _hourlyDhikrEnabled = sp.getBool('hourly_dhikr_enabled') ?? false;
        _hourlyDhikrStartHour = sp.getInt('hourly_dhikr_start_hour') ?? 9;
        _hourlyDhikrEndHour = sp.getInt('hourly_dhikr_end_hour') ?? 21;
        _hourlyDhikrIntervalMinutes =
            sp.getInt('hourly_dhikr_interval_minutes') ??
            ((sp.getInt('hourly_dhikr_interval_hours') ?? 1) * 60);
        _hourlyDhikrIntervalHours = (_hourlyDhikrIntervalMinutes / 60)
            .clamp(1, 24)
            .toInt();
        final rawIntervals = sp.getString('reminder_interval_minutes_map');
        if (rawIntervals != null) {
          final decoded = jsonDecode(rawIntervals) as Map<String, dynamic>;
          _reminderIntervalMinutes = decoded.map(
            (k, v) => MapEntry(k, v as int),
          );
        }
      } catch (_) {}

      // كل استعلام هون مستقل عن البقية — نبدأها كلها دفعة وحدة (بلا `await`
      // فوري) بدل انتظار كل وحدة الثانية اللي قبلها بالتسلسل. اتصال drift
      // (`NativeDatabase.createInBackground`) بيصف تنفيذها على عزل الخلفية
      // بالتتالي برضو، بس بلا فجوة رحلة-ذهاب-وإياب لكل استعلام (العزل
      // الرئيسي ما بينتظر رد كل استعلام قبل ما يرسل التالي) — فرق حقيقي على
      // وقت الإقلاع مع تراكم عدد الجداول. الاستهلاك (await) تحت بنفس ترتيب
      // الكود الأصلي تماماً حتى تبقى منطقياً مطابقة.
      final bookmarksF = _db.select(_db.bookmarks).get();
      final progressF = (_db.select(
        _db.readingProgress,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final khatmaF = _db.select(_db.khatmaPlans).get();
      final khatmaLogF = _db.select(_db.khatmaReadingLog).get();
      final todayIso = _isoDateKey(DateTime.now());
      final todayReadingF = (_db.select(
        _db.readingLog,
      )..where((t) => t.dateDay.equals(todayIso))).get();
      final audioF = (_db.select(
        _db.audioSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final locationF = (_db.select(
        _db.locationSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final tasbihF = (_db.select(
        _db.tasbihCounter,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final streaksF = _db.select(_db.categoryStreaks).get();
      final qiyamF = (_db.select(
        _db.qiyamSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final azkarFavF = _db.select(_db.azkarFavorites).get();
      final hifzPlansF = (_db.select(
        _db.hifzPlans,
      )..where((t) => t.active.equals(true))).get();
      final completedHifzF = (_db.select(
        _db.hifzPlans,
      )..where((t) => t.currentAyahId.isBiggerOrEqual(t.toAyahId))).get();
      final hifzSettingsF = (_db.select(
        _db.hifzSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final remindersF = _db.select(_db.activityReminders).get();
      final adhanSettingsF = (_db.select(
        _db.adhanSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final activityBookmarksF = _db.select(_db.activityBookmarks).get();
      final ayahColorTagsF = _db.select(_db.ayahColorTags).get();
      final adhanNotifF = _db.select(_db.adhanNotificationSettings).get();
      final mushafColorF = (_db.select(
        _db.mushafColorSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final appThemeF = (_db.select(
        _db.appThemeSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final checkinF = (_db.select(
        _db.prayerCheckinSettings,
      )..where((t) => t.id.equals(1))).getSingleOrNull();
      final customHabitsF = (_db.select(
        _db.customHabits,
      )..where((t) => t.active.equals(true))).get();

      final bookmarkRows = await bookmarksF;
      _bookmarks = bookmarkRows.map((r) => r.ayahId).toSet();

      final progress = await progressF;
      _lastPage = progress?.lastPage;
      _streakDays = progress?.streakDays ?? 0;
      _streakLastDay = progress?.streakLastDay;

      final khatmaRows = await khatmaF;
      final khatmaLogRows = await khatmaLogF;
      final allKhatmaIds = {for (final r in khatmaRows) r.id};
      _khatmaReadPages.clear();
      _khatmaTodayPages.clear();
      _khatmaTodayKey = _isoDateKey(DateTime.now());
      for (final row in khatmaLogRows) {
        if (!allKhatmaIds.contains(row.planId)) continue;
        (_khatmaReadPages[row.planId] ??= <int>{}).add(row.page);
        if (row.dateDay == _khatmaTodayKey) {
          (_khatmaTodayPages[row.planId] ??= <int>{}).add(row.page);
        }
      }
      final allKhatmaPlans = [
        for (final r in khatmaRows)
          _withKhatmaCounts(
            KhatmaPlan(
              id: r.id,
              startDate: r.startDate,
              targetDays: r.targetDays,
              startPage: r.startPage,
              currentPage: r.currentPage,
              lastPositionPage: r.lastPositionPage,
              baselinePage: r.baselinePage,
              compensationPagesPerDay: r.compensationPagesPerDay,
              compensationStartDate: r.compensationStartDate,
            ),
          ),
      ];
      _khatmaPlans = [
        for (final r in khatmaRows)
          if (r.active)
            allKhatmaPlans.firstWhere((p) => p.id == r.id),
      ]..sort((a, b) => b.startDate.compareTo(a.startDate));
      _historicalCompletedKhatmas = allKhatmaPlans
          .where((p) => p.isCompleted)
          .length;
      final todayReadingRows = await todayReadingF;
      _todayReadingLogKey = todayIso;
      _todayReadingLogPages = todayReadingRows.fold<int>(
        0,
        (sum, r) => sum + r.pagesRead,
      );

      final audio = await audioF;
      _reciterId = audio?.reciterId ?? 'husary';
      _speed = audio?.speed ?? 1.0;
      _liveListenEnabled = audio?.liveListenEnabled ?? false;

      final location = await locationF;
      _lat = location?.lat;
      _lon = location?.lon;
      _cityName = location?.cityName;
      _calcMethod = location?.calcMethod ?? 'ummAlQura';

      final tasbih = await tasbihF;
      _tasbihCount = tasbih?.count ?? 0;

      final streakRows = await streaksF;
      for (final row in streakRows) {
        _categoryStreakDays[row.category] = row.streakDays;
        _categoryStreakLastDay[row.category] = row.streakLastDay;
      }

      final qiyam = await qiyamF;
      _qiyamEnabled = qiyam?.enabled ?? false;
      _qiyamHour = qiyam?.reminderHour;
      _qiyamMinute = qiyam?.reminderMinute ?? 0;

      final favoriteRows = await azkarFavF;
      _azkarFavoriteCategoryIds = favoriteRows.map((r) => r.categoryId).toSet();

      final hifzRows = await hifzPlansF;
      _hifzPlans = [
        for (final r in hifzRows)
          HifzPlan(
            id: r.id,
            fromAyahId: r.fromAyahId,
            toAyahId: r.toAyahId,
            currentAyahId: r.currentAyahId,
            createdAt: r.createdAt,
          ),
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final completedHifzRows = await completedHifzF;
      _historicalCompletedHifzPlans = completedHifzRows.length;

      final hifzSettings = await hifzSettingsF;
      _hifzEnabled = hifzSettings?.enabled ?? false;
      _hifzHour = hifzSettings?.reminderHour;
      _hifzMinute = hifzSettings?.reminderMinute ?? 0;

      // بذر مراجعة SRS **رجعي** لخطط حفظ موجودة من قبل إضافة هذه الميزة —
      // `startHifzPlan`/`updateHifzCurrentAyah` وحدهما لا يكفيان لأي خطة
      // أُنشئت قبلهما (لا صف واحد بـ`HifzAyahReviews`، فيبقى زر "مراجعة
      // اليوم" مخفياً للأبد رغم أن الخطة فيها تقدّم حقيقي بالفعل). تحقّق
      // بلا صفوف إطلاقاً لهذه الخطة تحديداً (استعلام واحد رخيص) قبل بذر
      // نطاقها كاملاً (`fromAyahId..currentAyahId`) — مرّة واحدة فقط لكل
      // خطة قديمة، الإطلاقات التالية تجد صفوفاً موجودة فتتخطّى هذا كلياً.
      // خطط مختلفة مستقلة عن بعضها — تُفحص/تُبذَر بالتوازي فيما بينها.
      //
      // **`try/catch` إلزامي هون — باج حقيقي حصل فعلياً على جهاز حقيقي**:
      // `preload()` يُنتظَر بـ`main()` **قبل** `runApp` (راجع `main.dart:42`)،
      // فأي استثناء غير مُمسَك هون يقتل `main()` كاملاً قبل ما يصل `runApp`
      // إطلاقاً — يعني التطبيق ما يرسم ولا فريم واحد أبداً (لا كراش واضح
      // بسجلّ Android العادي، فقط شاشة إقلاع أصلية عالقة للأبد لأن Flutter
      // نفسه ما بدأ). حصل هذا حرفياً: `SqliteException: no such table:
      // hifz_ayah_reviews` بعد هجرة جزئية/مقاطَعة (`force-stop` أثناء جلسة
      // تجربة سابقة على الأغلب) — فشل جدول SRS مؤقتاً يجب ألا يمنع فتح
      // التطبيق كلياً أبداً.
      await Future.wait(
        _hifzPlans.map((plan) async {
          try {
            final anyReview = await (_db.select(
              _db.hifzAyahReviews,
            )..where((t) => t.planId.equals(plan.id))).get();
            if (anyReview.isEmpty) {
              await _seedHifzReviewRange(
                plan.id,
                plan.fromAyahId,
                plan.currentAyahId,
              );
            }
          } catch (e) {
            debugPrint('تعذّر تحميل/بذر مراجعة SRS لخطة الحفظ ${plan.id}: $e');
          }
        }),
      );

      final reminderRows = await remindersF;
      for (final row in reminderRows) {
        _activityReminders[row.category] = (
          enabled: row.enabled,
          hour: row.reminderHour,
          minute: row.reminderMinute,
        );
      }

      final adhanSettings = await adhanSettingsF;
      _adhanVoiceId = adhanSettings?.voiceId ?? 'adhan_ibrahim_madani';

      final activityBookmarkRows = await activityBookmarksF;
      for (final row in activityBookmarkRows) {
        _activityBookmarks[row.type] = row.ayahId;
      }

      final ayahColorTagRows = await ayahColorTagsF;
      for (final row in ayahColorTagRows) {
        _ayahColorTags.putIfAbsent(row.type, () => {}).add(row.ayahId);
      }

      final adhanNotifRows = await adhanNotifF;
      for (final row in adhanNotifRows) {
        _adhanNotifEnabled[row.prayer] = row.enabled;
      }

      final mushafColor = await mushafColorF;
      _mushafPaletteId = mushafColor?.paletteId ?? 'default';
      _mushafNightMode = mushafColor?.nightMode ?? 'auto';

      final appTheme = await appThemeF;
      final savedAccent = appTheme?.accentColorId;
      if (savedAccent == null ||
          savedAccent == 'gold' ||
          !kAppAccentColors.any((c) => c.id == savedAccent)) {
        _accentColorId = 'emerald';
      } else {
        _accentColorId = savedAccent;
      }

      final checkinSettings = await checkinF;
      _prayerCheckinEnabled = checkinSettings?.enabled ?? false;
      _prayerCheckinFirstDelayMinutes =
          checkinSettings?.firstDelayMinutes ?? 15;

      final customHabitRows = await customHabitsF;
      _customHabits = [
        for (final r in customHabitRows)
          CustomHabit(
            id: r.id,
            title: r.title,
            targetDaily: r.targetDaily,
            reminderHour: r.reminderHour,
            reminderMinute: r.reminderMinute,
            remindersEnabled: r.remindersEnabled,
            createdAt: r.createdAt,
          ),
      ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      try {
        final sp = await SharedPreferences.getInstance();
        _preAdhanMinutes = sp.getInt('pre_adhan_minutes') ?? 0;
        _postPrayerAzkarEnabled =
            sp.getBool('post_prayer_azkar_enabled') ?? false;
        _postPrayerAzkarDelayMinutes =
            sp.getInt('post_prayer_azkar_delay_minutes') ?? 5;
        _rawatibEnabled = sp.getBool('rawatib_reminder_enabled') ?? false;
        _dailyChallengeCompletedDateKey = sp.getString(
          'daily_challenge_completed_date',
        );
        _listenOnlyModeEnabled =
            sp.getBool('listen_only_mode_enabled') ?? false;
        _dndWhileReadingEnabled =
            sp.getBool('dnd_while_reading_enabled') ?? false;
        _dndDuringPrayerEnabled =
            sp.getBool('dnd_during_prayer_enabled') ?? false;
        _autoCloudBackupEnabled =
            sp.getBool('auto_cloud_backup_enabled') ?? true;
        _excusedModeEnabled = sp.getBool('excused_mode_enabled') ?? false;
        final rawExStart = sp.getString('excused_current_start');
        _excusedCurrentStart = rawExStart != null
            ? DateTime.tryParse(rawExStart)
            : null;
        final rawPeriods = sp.getString('excused_periods_v1');
        if (rawPeriods != null && rawPeriods.isNotEmpty) {
          try {
            final decoded = jsonDecode(rawPeriods) as List<dynamic>;
            _excusedPeriods = [
              for (final item in decoded)
                if (item is Map &&
                    item['start'] is String &&
                    item['end'] is String)
                  if (DateTime.tryParse(item['start'] as String) != null &&
                      DateTime.tryParse(item['end'] as String) != null)
                    (
                      start: _dateOnly(DateTime.parse(item['start'] as String)),
                      end: _dateOnly(DateTime.parse(item['end'] as String)),
                    ),
            ];
          } catch (_) {}
        }
        for (final m in ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']) {
          final iq = sp.getInt('iqamah_minutes_$m');
          if (iq != null) _iqamahMinutes[m] = iq;
          final iqEn = sp.getBool('iqamah_enabled_$m');
          if (iqEn != null) _iqamahNotifEnabled[m] = iqEn;
          final pre = sp.getInt('pre_adhan_$m');
          if (pre != null) _perPrayerPreAdhan[m] = pre;
          final v = sp.getString('voice_id_$m');
          if (v != null) _perPrayerVoices[m] = v;
          final mode = sp.getString('mode_$m');
          if (mode != null) _perPrayerModes[m] = mode;
          final off = sp.getInt('offset_$m');
          if (off != null) _prayerOffsets[m] = off;
        }
      } catch (_) {}

      _preloaded = true;
      _preloadError = null;
    } catch (e) {
      _preloadError = e;
      rethrow;
    }
  }

  // --- إعدادات الإقامة والتذكير المبكر والأصوات لكل صلاة ---

  int prayerOffsetFor(String prayerKey) => _prayerOffsets[prayerKey] ?? 0;

  Future<void> setPrayerOffsetFor(String prayerKey, int minutes) async {
    _prayerOffsets[prayerKey] = minutes;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setInt('offset_$prayerKey', minutes);
    } catch (_) {}
  }

  int get preAdhanMinutes => _preAdhanMinutes;
  Future<void> setPreAdhanMinutes(int minutes) async {
    _preAdhanMinutes = minutes;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setInt('pre_adhan_minutes', minutes);
    } catch (_) {}
  }

  int preAdhanMinutesFor(String prayerKey) =>
      _perPrayerPreAdhan[prayerKey] ?? _preAdhanMinutes;

  Future<void> setPreAdhanMinutesFor(String prayerKey, int minutes) async {
    _perPrayerPreAdhan[prayerKey] = minutes;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setInt('pre_adhan_$prayerKey', minutes);
    } catch (_) {}
  }

  bool iqamahNotificationEnabledFor(String prayerKey) =>
      _iqamahNotifEnabled[prayerKey] ?? false;

  Future<void> setIqamahNotificationEnabledFor(
    String prayerKey,
    bool enabled,
  ) async {
    _iqamahNotifEnabled[prayerKey] = enabled;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('iqamah_enabled_$prayerKey', enabled);
    } catch (_) {}
  }

  int iqamahMinutesFor(String prayerKey) =>
      _iqamahMinutes[prayerKey] ??
      (prayerKey == 'fajr' ? 20 : (prayerKey == 'maghrib' ? 10 : 15));

  Future<void> setIqamahMinutesFor(String prayerKey, int minutes) async {
    _iqamahMinutes[prayerKey] = minutes;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setInt('iqamah_minutes_$prayerKey', minutes);
    } catch (_) {}
  }

  String adhanVoiceFor(String prayerKey) =>
      _perPrayerVoices[prayerKey] ?? _adhanVoiceId;

  Future<void> setAdhanVoiceFor(String prayerKey, String voiceId) async {
    _perPrayerVoices[prayerKey] = voiceId;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('voice_id_$prayerKey', voiceId);
    } catch (_) {}
  }

  /// يمسح تخصيصات المؤذن الفردية لكل صلاة ليُطبَّق المؤذن العام الجديد على الجميع.
  Future<void> clearPerPrayerVoices() async {
    _perPrayerVoices.clear();
    try {
      final sp = await SharedPreferences.getInstance();
      for (final m in ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']) {
        await sp.remove('voice_id_$m');
      }
    } catch (_) {}
  }

  String adhanModeFor(String prayerKey) =>
      _perPrayerModes[prayerKey] ?? 'adhan';

  Future<void> setAdhanModeFor(String prayerKey, String mode) async {
    _perPrayerModes[prayerKey] = mode;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('mode_$prayerKey', mode);
    } catch (_) {}
  }

  // --- علامات مرجعية وآخر صفحة وسلسلة الأيام ---

  Set<int> get bookmarkedAyahIds => _bookmarks;

  bool isBookmarked(int ayahId) => _bookmarks.contains(ayahId);

  Future<void> toggleBookmark(int ayahId) async {
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.bookmarks,
      )..where((t) => t.ayahId.equals(ayahId))).getSingleOrNull();
      if (existing != null) {
        await (_db.delete(
          _db.bookmarks,
        )..where((t) => t.ayahId.equals(ayahId))).go();
        _bookmarks = {..._bookmarks}..remove(ayahId);
      } else {
        await _db
            .into(_db.bookmarks)
            .insert(
              BookmarksCompanion.insert(
                ayahId: ayahId,
                createdAt: DateTime.now(),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        _bookmarks = {..._bookmarks, ayahId};
      }
    });
  }

  /// إدراج صريح للعلامة المرجعية فقط إن لم تكن موجودة مسبقاً (INSERT OR IGNORE)
  /// لضمان أمان الهجرات والعمليات المكرّرة (Idempotent).
  Future<void> addBookmarkIfAbsent(int ayahId, {DateTime? createdAt}) async {
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.bookmarks,
      )..where((t) => t.ayahId.equals(ayahId))).getSingleOrNull();
      if (existing == null) {
        await _db
            .into(_db.bookmarks)
            .insert(
              BookmarksCompanion.insert(
                ayahId: ayahId,
                createdAt: createdAt ?? DateTime.now(),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        _bookmarks = {..._bookmarks, ayahId};
      }
    });
  }

  int? get lastReadPage => _lastPage;

  Future<void> setLastReadPage(int page) async {
    _lastPage = page;
    await _db
        .into(_db.readingProgress)
        .insertOnConflictUpdate(
          ReadingProgressCompanion(id: const Value(1), lastPage: Value(page)),
        );
  }

  int get streakDays => _streakDays;

  /// هل وضع «العذر الشرعي» (الحائض) مفعّل حالياً؟
  bool get excusedModeEnabled => _excusedModeEnabled;

  DateTime? get excusedStartedAt => _excusedCurrentStart;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool _isDateExcused(DateTime day, {DateTime? now}) {
    final target = _dateOnly(day);
    if (_excusedModeEnabled) {
      final start = _dateOnly(_excusedCurrentStart ?? (now ?? DateTime.now()));
      final today = _dateOnly(now ?? DateTime.now());
      if (!target.isBefore(start) && !target.isAfter(today)) {
        return true;
      }
    }
    for (final p in _excusedPeriods) {
      if (!target.isBefore(p.start) && !target.isAfter(p.end)) {
        return true;
      }
    }
    return false;
  }

  /// عدد الأيام غير المعذورة الفاصلة تماماً بين [lastDate] و[targetDate].
  /// إن كان `0` فهذا يعني أنه لم ينقطع يوم كامل دون عذر شرعي فتبقى السلسلة متصلة.
  int _nonExcusedIntermediateDays(
    DateTime lastDate,
    DateTime targetDate, {
    DateTime? now,
  }) {
    final last = _dateOnly(lastDate);
    final target = _dateOnly(targetDate);
    final diff = target.difference(last).inDays;
    if (diff <= 1) return 0;
    if (diff > 3650) return 1;
    var missed = 0;
    for (var d = 1; d < diff; d++) {
      final day = DateTime(last.year, last.month, last.day + d);
      if (!_isDateExcused(day, now: now)) {
        missed++;
        if (missed >= 1) return missed;
      }
    }
    return missed;
  }

  /// تفعيل أو إيقاف وضع «العذر الشرعي» (الحائض) مع حفظ فترات الإعذار لحماية
  /// سلاسل الالتزام (Streaks) دون انقطاع طوال مدة التفعيل وعند العودة بعدها.
  Future<void> setExcusedModeEnabled(bool enabled, {DateTime? now}) async {
    final current = now ?? DateTime.now();
    final today = _dateOnly(current);
    if (enabled == _excusedModeEnabled) return;

    if (enabled) {
      _excusedModeEnabled = true;
      _excusedCurrentStart = today;
    } else {
      final start = _dateOnly(_excusedCurrentStart ?? today);
      if (!today.isBefore(start)) {
        _excusedPeriods = [..._excusedPeriods, (start: start, end: today)];
        if (_excusedPeriods.length > 24) {
          _excusedPeriods = _excusedPeriods.sublist(_excusedPeriods.length - 24);
        }
      }
      _excusedModeEnabled = false;
      _excusedCurrentStart = null;
    }

    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('excused_mode_enabled', _excusedModeEnabled);
      if (_excusedCurrentStart != null) {
        await sp.setString(
          'excused_current_start',
          _isoDateKey(_excusedCurrentStart!),
        );
      } else {
        await sp.remove('excused_current_start');
      }
      await sp.setString(
        'excused_periods_v1',
        jsonEncode([
          for (final p in _excusedPeriods)
            {
              'start': _isoDateKey(p.start),
              'end': _isoDateKey(p.end),
            },
        ]),
      );
    } catch (_) {}
  }

  /// عدد أيام الاستمرار الفعّالة للورد اليومي (تُرجع 0 إذا انقطعت السلسلة ولم تُنجَز اليوم ولا أمس دون عذر شرعي)
  int get activeStreakDays {
    if (_streakLastDay == null) return 0;
    final parts = _streakLastDay!.split('-').map(int.parse).toList();
    if (parts.length < 3) return 0;
    final last = DateTime(parts[0], parts[1], parts[2]);
    final today = DateTime.now();
    final todayMidnight = DateTime(today.year, today.month, today.day);
    if (_nonExcusedIntermediateDays(last, todayMidnight, now: today) > 0) {
      return 0;
    }
    return _streakDays;
  }

  /// آخر يوم تقويمي محلي سُجّلت فيه قراءة (`yyyy-M-d` أو `null`).
  String? get streakLastDay => _streakLastDay;

  /// **استعادة سلسلة القراءة من السحابة** (تغيير جهاز): يكتب العدّاد وآخر
  /// يوم **معاً** حتى لا يفقد `readToday`/منطق الاستمرار مرجعيته. لا يُنقص
  /// القيمة المحلية أبداً (`days <= _streakDays` ⇐ تجاهُل) تفادياً لرجوع
  /// بيانات قديمة فوق تقدّم أحدث على هذا الجهاز (نفس فلسفة "الدمج الاتحادي"
  /// بباقي حقول المزامنة).
  Future<void> restoreStreakFromCloud({
    required int days,
    String? lastDay,
  }) async {
    if (days <= _streakDays) return;
    _streakDays = days;
    if (lastDay != null && lastDay.isNotEmpty) {
      _streakLastDay = lastDay;
    }
    await _db
        .into(_db.readingProgress)
        .insertOnConflictUpdate(
          ReadingProgressCompanion(
            id: const Value(1),
            streakDays: Value(_streakDays),
            streakLastDay: _streakLastDay == null
                ? const Value.absent()
                : Value(_streakLastDay),
          ),
        );
  }

  /// هل تمّت قراءة المصحف اليوم فعلاً؟ (الورد اليومي) — نفس منطق
  /// [completedTodayFor] لكن على `ReadingProgress.streakLastDay` القديم
  /// عمداً لا `CategoryStreaks` (راجع تعليق `UserCategories.dailyWird`).
  bool get readToday => _streakLastDay == _dateKey(DateTime.now());

  /// يُستدعى عند كل تغيير صفحة بالمصحف — يزيد السلسلة يوماً واحداً بأول
  /// زيارة كل يوم تقويمي، ويصفّرها لو انقطع يوم كامل أو أكثر بين آخر
  /// زيارة واليوم — لا حساب دقيق بالساعات، فقط تاريخ التقويم المحلي.
  Future<void> bumpStreakIfNewDay({DateTime? onDay}) async {
    final now = onDay ?? DateTime.now();
    final today = _dateKey(now);
    if (_streakLastDay == today) return;

    bool continued = false;
    if (_streakLastDay != null) {
      final parts = _streakLastDay!.split('-').map(int.parse).toList();
      if (parts.length >= 3) {
        final last = DateTime(parts[0], parts[1], parts[2]);
        continued = _nonExcusedIntermediateDays(last, now, now: now) == 0 &&
            !_dateOnly(now).isBefore(last);
      }
    }
    final newCount = continued ? _streakDays + 1 : 1;

    _streakDays = newCount;
    _streakLastDay = today;
    await _db
        .into(_db.readingProgress)
        .insertOnConflictUpdate(
          ReadingProgressCompanion(
            id: const Value(1),
            streakDays: Value(newCount),
            streakLastDay: Value(today),
          ),
        );
  }

  static String _dateKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// **مختلفة عمداً عن [_dateKey]** — مبطَّنة بالأصفار (`yyyy-MM-dd`) فتصحّ
  /// للمقارنة/الترتيب النصي المباشر (`dueDate <= اليوم`)، لا للمساواة فقط.
  /// راجع توثيق [HifzAyahReviews] بـ`user_tables.dart` لسبب الحاجة لصيغة
  /// منفصلة. **لا تستخدمها لأي شيء غير `HifzAyahReviews.dueDate`** — بقية
  /// الجدول بالمشروع تستخدم [_dateKey] القديمة، وخلط الصيغتين لنفس الغرض
  /// يكسر المقارنة بالتساوي مع بيانات موجودة فعلاً.
  static String _isoDateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// نفس [_dateKey] لكن عام — تحتاجه الودجتات أحياناً (مثلاً `qiyam_screen.dart`
  /// لقراءة عدّاد آيات اليوم) بدل تكرار تنسيق التاريخ يدوياً بمكان آخر.
  static String dateKeyFor(DateTime d) => _dateKey(d);

  // --- سلاسل استمرار مستقلة لكل نشاط (راجع [UserCategories]) ---

  int streakDaysFor(String category) => _categoryStreakDays[category] ?? 0;

  /// عدد أيام الاستمرار الفعّالة لليوم (تُرجع 0 إذا انقطعت السلسلة ولم تُنجَز اليوم ولا أمس دون عذر شرعي)
  int activeStreakDaysFor(String category, {DateTime? now}) {
    final lastDay = _categoryStreakLastDay[category];
    if (lastDay == null) return 0;
    final parts = lastDay.split('-').map(int.parse).toList();
    if (parts.length < 3) return 0;
    final last = DateTime(parts[0], parts[1], parts[2]);
    final current = now ?? DateTime.now();
    if (_nonExcusedIntermediateDays(last, current, now: current) > 0) {
      return 0;
    }
    return _categoryStreakDays[category] ?? 0;
  }

  /// سلسلة الصلوات الخمس المكتوبة معاً — تحسب أدنى سلسلة بين الصلوات الخمس المفروضة
  int fardPrayersStreakDays({bool activeOnly = true}) {
    const prayers = [
      UserCategories.fajr,
      UserCategories.dhuhr,
      UserCategories.asr,
      UserCategories.maghrib,
      UserCategories.isha,
    ];
    int? minStreak;
    for (final p in prayers) {
      final s = activeOnly ? activeStreakDaysFor(p) : streakDaysFor(p);
      if (minStreak == null || s < minStreak) {
        minStreak = s;
      }
    }
    return minStreak ?? 0;
  }

  /// **أفضل سلسلة نشاط حالية** عبر كل الفئات — لا يوجد بالتطبيق مفهوم
  /// "سلسلة واحدة موحَّدة" (كل نشاط له سلسلته المستقلة عمداً، راجع تعليق
  /// [UserCategories])، فأي مكان يحتاج **رقماً واحداً يمثّل** مدى التزام
  /// المستخدم (مثلاً عرضه لأعضاء مجموعة صحبة بـ`GroupsService`) ياخد أقوى
  /// سلسلة نشطة حالياً بدل اختيار فئة واحدة عشوائياً (قد تكون صفراً لمستخدم
  /// ملتزم بنشاط آخر تماماً). يشمل نفس المجموعة المعروضة بالداشبورد
  /// (`kAvailableDashboardStreaks`) + [activeStreakDays] (سلسلة القراءة القديمة،
  /// مخزَّنة بعمود مستقل خارج [_categoryStreakDays] — راجع تعليق
  /// [UserCategories]).
  int bestCurrentStreakDays() {
    var best = activeStreakDays;
    for (final cat in _categoryStreakDays.keys) {
      final days = activeStreakDaysFor(cat);
      if (days > best) best = days;
    }
    return best;
  }

  /// هل سُجِّل هذا النشاط اليوم فعلاً؟ (مفيد لتعطيل زر "سجّل اليوم" بعد
  /// أول تسجيل — قيام الليل مثلاً لا يُعاد تسجيله مرتين بنفس اليوم).
  bool completedTodayFor(String category) =>
      _categoryStreakLastDay[category] == _dateKey(DateTime.now());

  /// نفس [completedTodayFor] لكن بـ**يوم منطقي مخصّص** (`yyyy-M-d`) —
  /// تحتاجه شاشات قيام الليل: التسجيل بعد منتصف الليل وقبل الفجر يخصّ
  /// ليلة أمس المنطقية (راجع `qiyamLogicalDay` بـ`prayer_times_service`).
  bool completedOnFor(String category, String dateKey) =>
      _categoryStreakLastDay[category] == dateKey;

  /// عدد الأيام الكاملة منذ آخر مرّة أُنجز فيها هذا النشاط — `null` لو لم
  /// يُنجَز إطلاقاً بعد (لا نعتبره "فائتاً" حينها، مجرد لم يبدأ). يعتمد على
  /// نفس `_categoryStreakLastDay` المستخدَم أصلاً بـ[completedTodayFor]/
  /// [bumpCategoryStreakIfNewDay] — بلا أي تخزين إضافي. راجع
  /// `smart_reminder_sync.dart.syncMissedActivityReminders` لاستخدامه
  /// باقتراح تخفيف خطة بدل تكرار نفس التذكير عند تفويت يومين متتاليين.
  int? daysSinceLastCompletionFor(String category) {
    final lastDay = _categoryStreakLastDay[category];
    if (lastDay == null) return null;
    final parts = lastDay.split('-').map(int.parse).toList();
    final last = DateTime(parts[0], parts[1], parts[2]);
    final today = DateTime.now();
    final todayMidnight = DateTime(today.year, today.month, today.day);
    return todayMidnight.difference(last).inDays;
  }

  /// نفس منطق [bumpStreakIfNewDay] بالضبط لكن معمَّم لأي فئة — يُستدعى
  /// عند اكتمال نشاط اليوم (كل أذكار الصباح مثلاً) أو تسجيل يدوي (قيام
  /// الليل). لا شيء لو استُدعي مرتين بنفس اليوم.
  ///
  /// [onDay]: يوم منطقي مخصّص بدل `DateTime.now()` — يُستخدم لقيام الليل
  /// حيث التسجيل بعد منتصف الليل وقبل الفجر يخصّ ليلة أمس (بند ٥-٤)،
  /// فتُبنى مقارنة "أمس" للاستمرارية نسبةً لهذا اليوم لا لليوم التقويمي.
  Future<void> bumpCategoryStreakIfNewDay(
    String category, {
    DateTime? onDay,
  }) async {
    final day = onDay ?? DateTime.now();
    final today = _dateKey(day);
    final lastDay = _categoryStreakLastDay[category];
    if (lastDay == today) return;

    bool continued = false;
    if (lastDay != null) {
      final parts = lastDay.split('-').map(int.parse).toList();
      if (parts.length >= 3) {
        final last = DateTime(parts[0], parts[1], parts[2]);
        continued = _nonExcusedIntermediateDays(last, day, now: day) == 0 &&
            !_dateOnly(day).isBefore(last);
      }
    }
    final newCount = continued ? streakDaysFor(category) + 1 : 1;

    _categoryStreakDays[category] = newCount;
    _categoryStreakLastDay[category] = today;
    await _db
        .into(_db.categoryStreaks)
        .insertOnConflictUpdate(
          CategoryStreaksCompanion(
            category: Value(category),
            streakDays: Value(newCount),
            streakLastDay: Value(today),
          ),
        );
    await _db
        .into(_db.categoryDailyLog)
        .insertOnConflictUpdate(
          CategoryDailyLogCompanion(
            category: Value(category),
            dateKey: Value(today),
          ),
        );
  }

  /// إعادة مزامنة الذاكرة المؤقتة لسلاسل الاستمرار من قاعدة البيانات
  Future<void> reloadCategoryStreaks() async {
    final rows = await _db.select(_db.categoryStreaks).get();
    _categoryStreakDays.clear();
    _categoryStreakLastDay.clear();
    for (final row in rows) {
      _categoryStreakDays[row.category] = row.streakDays;
      _categoryStreakLastDay[row.category] = row.streakLastDay;
    }
  }

  /// تصدير جميع سلاسل الفئات (الصباح، المساء، القيام، الضحى، السنن، الصلوات، إلخ) للمزامنة السحابية.
  Future<Map<String, Map<String, dynamic>>> exportCategoryStreaksForCloud() async {
    final rows = await _db.select(_db.categoryStreaks).get();
    return {
      for (final r in rows)
        r.category: {
          'days': r.streakDays,
          if (r.streakLastDay != null) 'lastDay': r.streakLastDay,
        },
    };
  }

  /// دمج سلاسل الفئات القادمة من السحابة بأمان (تحتفظ دائماً بالأعلى/الأحدث ولا تمحو تقدماً محلياً).
  Future<void> mergeCategoryStreaksFromCloud(Map<String, dynamic> raw) async {
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final cloudDays = (value['days'] as num?)?.toInt() ?? 0;
      final cloudLastDay = value['lastDay'] as String?;
      if (cloudDays <= 0) continue;

      final localDays = _categoryStreakDays[entry.key] ?? 0;
      final localLastDay = _categoryStreakLastDay[entry.key];

      final cloudIsNewer = localLastDay == null ||
          (cloudLastDay != null && cloudLastDay.compareTo(localLastDay) > 0);
      final shouldReplace = cloudIsNewer ||
          (cloudLastDay == localLastDay && cloudDays > localDays) ||
          (localDays == 0);

      if (shouldReplace) {
        final mergedDays = cloudLastDay == localLastDay
            ? (cloudDays > localDays ? cloudDays : localDays)
            : cloudDays;
        _categoryStreakDays[entry.key] = mergedDays;
        _categoryStreakLastDay[entry.key] = cloudLastDay ?? localLastDay;
        await _db
            .into(_db.categoryStreaks)
            .insertOnConflictUpdate(
              CategoryStreaksCompanion(
                category: Value(entry.key),
                streakDays: Value(mergedDays),
                streakLastDay: Value(cloudLastDay ?? localLastDay),
              ),
            );
      }
    }
  }

  /// تصدير سجل إتمام الفئات اليومي (آخر [maxDays] يوماً) كـ `category|dateKey`.
  Future<List<String>> exportCategoryDailyLogsForCloud({int maxDays = 120}) async {
    final cutoff = _dateKey(DateTime.now().subtract(Duration(days: maxDays)));
    final rows = await (_db.select(_db.categoryDailyLog)
          ..where((t) => t.dateKey.isBiggerOrEqualValue(cutoff)))
        .get();
    return [for (final r in rows) '${r.category}|${r.dateKey}'];
  }

  /// دمج سجل إتمام الفئات اليومي من السحابة اتحادياً (بلا حذف لأي سجل محلي).
  Future<void> mergeCategoryDailyLogsFromCloud(List<String> entries) async {
    if (entries.isEmpty) return;
    await _db.batch((batch) {
      for (final item in entries) {
        final idx = item.indexOf('|');
        if (idx <= 0 || idx >= item.length - 1) continue;
        final cat = item.substring(0, idx);
        final dateKey = item.substring(idx + 1);
        batch.insert(
          _db.categoryDailyLog,
          CategoryDailyLogCompanion(
            category: Value(cat),
            dateKey: Value(dateKey),
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  /// تصدير العادات الشخصية وسجلاتها (آخر ٩٠ يوماً) للمزامنة السحابية.
  Future<List<Map<String, dynamic>>> exportCustomHabitsForCloud({
    int maxDays = 90,
  }) async {
    final habits = await _db.select(_db.customHabits).get();
    final cutoff = _dateKey(DateTime.now().subtract(Duration(days: maxDays)));
    final logs = await (_db.select(_db.customHabitLogs)
          ..where((t) => t.dateKey.isBiggerOrEqualValue(cutoff)))
        .get();
    final logsByHabit = <int, Map<String, int>>{};
    for (final l in logs) {
      (logsByHabit[l.habitId] ??= {})[l.dateKey] = l.count;
    }
    return [
      for (final h in habits)
        {
          'title': h.title,
          'targetDaily': h.targetDaily,
          'active': h.active,
          'reminderHour': h.reminderHour,
          'reminderMinute': h.reminderMinute,
          'remindersEnabled': h.remindersEnabled,
          'createdAt': h.createdAt.toIso8601String(),
          'logs': logsByHabit[h.id] ?? const <String, int>{},
        },
    ];
  }

  /// دمج العادات الشخصية القادمة من السحابة بأمان (بالمعرّف المنطقي: العنوان + تاريخ الإنشاء).
  Future<void> mergeCustomHabitsFromCloud(
    List<Map<String, dynamic>> raw,
  ) async {
    if (raw.isEmpty) return;
    final existing = await _db.select(_db.customHabits).get();
    final byTitle = <String, int>{
      for (final h in existing) h.title.trim(): h.id,
    };

    for (final item in raw) {
      final title = (item['title'] as String?)?.trim() ?? '';
      if (title.isEmpty) continue;
      final targetDaily = (item['targetDaily'] as num?)?.toInt() ?? 1;
      final active = (item['active'] as bool?) ?? true;
      final reminderHour = (item['reminderHour'] as num?)?.toInt();
      final reminderMinute = (item['reminderMinute'] as num?)?.toInt() ?? 0;
      final remindersEnabled = (item['remindersEnabled'] as bool?) ?? false;
      final createdAt =
          DateTime.tryParse(item['createdAt'] as String? ?? '') ??
              DateTime.now();

      final existingId = byTitle[title];
      final int habitId;
      if (existingId != null) {
        habitId = existingId;
      } else {
        habitId = await _db.into(_db.customHabits).insert(
              CustomHabitsCompanion.insert(
                title: title,
                targetDaily: Value(targetDaily),
                active: Value(active),
                reminderHour: Value(reminderHour),
                reminderMinute: Value(reminderMinute),
                remindersEnabled: Value(remindersEnabled),
                createdAt: createdAt,
              ),
            );
      }

      final logsRaw = item['logs'];
      if (logsRaw is Map) {
        for (final entry in logsRaw.entries) {
          final dateKey = entry.key;
          final cloudCount = (entry.value as num?)?.toInt() ?? 0;
          if (dateKey is! String || cloudCount <= 0) continue;
          final cur = await (_db.select(_db.customHabitLogs)
                ..where(
                  (t) => t.habitId.equals(habitId) & t.dateKey.equals(dateKey),
                ))
              .getSingleOrNull();
          if (cur == null || cloudCount > cur.count) {
            await _db
                .into(_db.customHabitLogs)
                .insertOnConflictUpdate(
                  CustomHabitLogsCompanion(
                    habitId: Value(habitId),
                    dateKey: Value(dateKey),
                    count: Value(cloudCount),
                  ),
                );
          }
        }
      }
    }
  }

  /// إتمام آخر ٧ أيام تقويمية (اليوم آخر عنصر) لفئة معيّنة — لعرض صف "أيام
  /// الأسبوع" (`قيام الليل` مثلاً). استعلام مباشر لا تحميل بالذاكرة عمداً:
  /// [CategoryDailyLog] يكبر بلا حدّ مع الوقت خلافاً لبقية حقول هذا الكلاس
  /// المحمَّلة أصلاً بـ[preload] (راجع تعليق الجدول بـ`user_tables.dart`).
  Future<List<bool>> weekCompletionFor(String category) async {
    final keys = List.generate(
      7,
      (i) => _dateKey(DateTime.now().subtract(Duration(days: 6 - i))),
    );
    final rows = await (_db.select(
      _db.categoryDailyLog,
    )..where((t) => t.category.equals(category) & t.dateKey.isIn(keys))).get();
    final done = rows.map((r) => r.dateKey).toSet();
    return [for (final k in keys) done.contains(k)];
  }

  /// إتمام أيام الأسبوع الثابتة السبعة (من السبت إلى الجمعة) للأسبوع الحالي
  Future<List<bool>> fixedWeekCompletionFor(String category) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final daysSinceSaturday = (today.weekday % 7 + 1) % 7;
    final saturday = today.subtract(Duration(days: daysSinceSaturday));

    final keys = List.generate(
      7,
      (i) => _dateKey(saturday.add(Duration(days: i))),
    );
    final rows = await (_db.select(
      _db.categoryDailyLog,
    )..where((t) => t.category.equals(category) & t.dateKey.isIn(keys))).get();
    final done = rows.map((r) => r.dateKey).toSet();
    return [for (final k in keys) done.contains(k)];
  }

  Future<List<bool>> activityWeekCompletion() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final daysSinceSaturday = (today.weekday % 7 + 1) % 7;
    final saturday = today.subtract(Duration(days: daysSinceSaturday));
    final days = List.generate(7, (i) => saturday.add(Duration(days: i)));
    final categoryKeys = [for (final d in days) _dateKey(d)];
    final isoKeys = [for (final d in days) _isoDateKey(d)];
    final done = <String>{};

    try {
      final categoryRows = await (_db.select(
        _db.categoryDailyLog,
      )..where((t) => t.dateKey.isIn(categoryKeys))).get();
      done.addAll(categoryRows.map((r) => r.dateKey));

      final readingRows = await (_db.select(
        _db.readingLog,
      )..where((t) => t.dateDay.isIn(isoKeys))).get();
      for (final row in readingRows) {
        if (row.pagesRead > 0 || row.ayahsRead > 0 || row.minutesSpent > 0) {
          done.add(row.dateDay);
        }
      }

      final audioRows = await (_db.select(
        _db.audioLog,
      )..where((t) => t.dateDay.isIn(isoKeys))).get();
      for (final row in audioRows) {
        if (row.seconds > 0) done.add(row.dateDay);
      }

      final tasbihRows = await (_db.select(
        _db.tasbihLog,
      )..where((t) => t.dateDay.isIn(isoKeys))).get();
      for (final row in tasbihRows) {
        if (row.count > 0) done.add(row.dateDay);
      }
    } catch (e) {
      debugPrint('تعذّر جلب أيام نشاط الأسبوع: $e');
    }

    return [
      for (var i = 0; i < days.length; i++)
        done.contains(categoryKeys[i]) || done.contains(isoKeys[i]),
    ];
  }

  // --- تذكير قيام الليل ---

  bool get qiyamEnabled => _qiyamEnabled;
  int? get qiyamHour => _qiyamHour;
  int get qiyamMinute => _qiyamMinute;

  Future<void> setQiyamReminder({
    required bool enabled,
    int? hour,
    int? minute,
  }) async {
    _qiyamEnabled = enabled;
    if (hour != null) _qiyamHour = hour;
    if (minute != null) _qiyamMinute = minute;
    await _db
        .into(_db.qiyamSettings)
        .insertOnConflictUpdate(
          QiyamSettingsCompanion(
            id: const Value(1),
            enabled: Value(enabled),
            reminderHour: _qiyamHour == null
                ? const Value.absent()
                : Value(_qiyamHour),
            reminderMinute: Value(_qiyamMinute),
          ),
        );
  }

  // --- أقسام مفضَّلة من مكتبة حصن المسلم ---

  Set<int> get azkarFavoriteCategoryIds => _azkarFavoriteCategoryIds;

  bool isAzkarFavorite(int categoryId) =>
      _azkarFavoriteCategoryIds.contains(categoryId);

  Future<void> toggleAzkarFavorite(int categoryId) async {
    if (_azkarFavoriteCategoryIds.contains(categoryId)) {
      await (_db.delete(
        _db.azkarFavorites,
      )..where((t) => t.categoryId.equals(categoryId))).go();
      _azkarFavoriteCategoryIds = {..._azkarFavoriteCategoryIds}
        ..remove(categoryId);
    } else {
      await _db
          .into(_db.azkarFavorites)
          .insert(
            AzkarFavoritesCompanion.insert(
              categoryId: categoryId,
              createdAt: DateTime.now(),
            ),
          );
      _azkarFavoriteCategoryIds = {..._azkarFavoriteCategoryIds, categoryId};
    }
  }

  // --- خطط الختمة (أكثر من خطة بنفس الوقت، راجع توثيق [KhatmaPlan]) ---

  /// يضمن أن مفاتيح «اليوم» تطابق تاريخ اليوم المحلي — لو بقي التطبيق
  /// مفتوحاً عبر منتصف الليل، يبدأ عدّ اليوم من صفر فوراً بدل أن يظل
  /// محتفظاً بأرقام الأمس.
  void _ensureKhatmaTodayKey() {
    final key = _isoDateKey(DateTime.now());
    if (key == _khatmaTodayKey) return;
    _khatmaTodayKey = key;
    _khatmaTodayPages.clear();
    if (_khatmaPlans.isNotEmpty) {
      _khatmaPlans = [
        for (final p in _khatmaPlans) p.copyWith(todayPagesRead: 0),
      ];
    }
  }

  /// يعيد بناء عدّادات الخطة من مجموعات السجل الفعلي (بلا أي اشتقاق من
  /// الجدول/التاريخ). `pagesReadCount` يحسب فقط ما بعد [KhatmaPlan.
  /// baselinePage] كي لا يُحتسب الأساس القديم مرّتين.
  KhatmaPlan _withKhatmaCounts(KhatmaPlan plan) {
    final readPages = _khatmaReadPages[plan.id] ?? const <int>{};
    final todayPages = _khatmaTodayPages[plan.id] ?? const <int>{};
    return plan.copyWith(
      pagesReadCount: readPages.where((p) => p > plan.baselinePage).length,
      todayPagesRead: todayPages.length,
    );
  }

  int _khatmaPlanIndex(int planId) =>
      _khatmaPlans.indexWhere((p) => p.id == planId);

  Future<void> _persistKhatmaPlan(KhatmaPlan plan) =>
      (_db.update(_db.khatmaPlans)..where((t) => t.id.equals(plan.id))).write(
        KhatmaPlansCompanion(
          currentPage: Value(plan.currentPage),
          lastPositionPage: Value(plan.lastPositionPage),
          baselinePage: Value(plan.baselinePage),
          compensationPagesPerDay: Value(plan.compensationPagesPerDay),
          compensationStartDate: Value(plan.compensationStartDate),
        ),
      );

  List<KhatmaPlan> get khatmaPlans {
    _ensureKhatmaTodayKey();
    return List.unmodifiable(_khatmaPlans);
  }

  /// إجمالي الختمات المكتملة تاريخياً — لا ينقص بحذف أو إلغاء خطة مكتملة.
  int get totalCompletedKhatmasCount {
    final activeCount = _khatmaPlans.where((p) => p.isCompleted).length;
    return _historicalCompletedKhatmas > activeCount
        ? _historicalCompletedKhatmas
        : activeCount;
  }

  /// **لا تلمس أي خطة سابقة** — نفس مبدأ `startHifzPlan` بالضبط، بطلب
  /// صاحب المشروع توحيد سلوك الختمة مع الحفظ: بدء خطة جديدة لا يلغي
  /// خططاً قائمة.
  Future<KhatmaPlan> startKhatma(
    int targetDays, {
    required int startPage,
  }) async {
    _ensureKhatmaTodayKey();
    final now = DateTime.now();
    final baseline = (startPage - 1).clamp(0, 604);
    final id = await _db
        .into(_db.khatmaPlans)
        .insert(
          KhatmaPlansCompanion.insert(
            startDate: now,
            targetDays: targetDays,
            startPage: Value(startPage),
            currentPage: Value(baseline),
            lastPositionPage: Value(baseline),
            baselinePage: Value(baseline),
          ),
        );
    final plan = KhatmaPlan(
      id: id,
      startDate: now,
      targetDays: targetDays,
      startPage: startPage,
      currentPage: baseline,
      lastPositionPage: baseline,
      baselinePage: baseline,
    );
    _khatmaPlans = [plan, ..._khatmaPlans];
    return plan;
  }

  static const String _kDeletedKhatmaDatesKey = 'deleted_khatma_start_dates';

  Future<List<String>> getDeletedKhatmaStartDates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return List<String>.from(
        prefs.getStringList(_kDeletedKhatmaDatesKey) ?? const <String>[],
      );
    } catch (_) {
      return const <String>[];
    }
  }

  Future<void> _recordDeletedKhatmaStartDate(DateTime startDate) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final iso = startDate.toIso8601String();
      final list = List<String>.from(
        prefs.getStringList(_kDeletedKhatmaDatesKey) ?? const <String>[],
      );
      if (!list.contains(iso)) {
        list.add(iso);
        if (list.length > 100) {
          list.removeRange(0, list.length - 100);
        }
        await prefs.setStringList(_kDeletedKhatmaDatesKey, list);
      }
    } catch (_) {}
  }

  /// يطبّق قائمة تواريخ الخطط المحذوفة سحابياً — يمنع عودة أي خطة محذوفة
  /// عند إعادة فتح التطبيق أو المزامنة عبر الأجهزة.
  Future<void> applyDeletedKhatmaDatesFromCloud(List<String> dates) async {
    if (dates.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final merged = {
        ...(prefs.getStringList(_kDeletedKhatmaDatesKey) ?? const <String>[]),
        ...dates,
      }.toList();
      if (merged.length > 100) {
        merged.removeRange(0, merged.length - 100);
      }
      await prefs.setStringList(_kDeletedKhatmaDatesKey, merged);
      final deletedSet = merged.toSet();
      final toDelete = _khatmaPlans
          .where((p) => deletedSet.contains(p.startDate.toIso8601String()))
          .map((p) => p.id)
          .toList();
      for (final id in toDelete) {
        await cancelKhatmaPlan(id);
      }
    } catch (_) {}
  }

  /// حذف خطة واحدة بعينها (`planId`) وحذف سجلاتها نهائياً من قاعدة البيانات
  Future<void> cancelKhatmaPlan(int planId) async {
    final index = _khatmaPlans.indexWhere((p) => p.id == planId);
    if (index != -1) {
      await _recordDeletedKhatmaStartDate(_khatmaPlans[index].startDate);
      if (_khatmaPlans[index].isCompleted) {
        if (_historicalCompletedKhatmas < totalCompletedKhatmasCount) {
          _historicalCompletedKhatmas = totalCompletedKhatmasCount;
        }
      }
    }
    _khatmaPlans = _khatmaPlans.where((p) => p.id != planId).toList();
    _khatmaReadPages.remove(planId);
    _khatmaTodayPages.remove(planId);
    await (_db.delete(_db.khatmaReadingLog)..where((t) => t.planId.equals(planId))).go();
    await (_db.delete(_db.khatmaPlans)..where((t) => t.id.equals(planId))).go();
  }

  /// تحديث **موضع** الخطة فقط (آخر صفحة فُتحت) — لا يسجّل قراءة ولا يزيد
  /// «قرأت اليوم» ولا يحرّك `currentPage` (أبعد صفحة **مقروءة**). يُستدعى
  /// عند فتح المصحف/الرجوع للخلف/اختيار «انتقال فقط» في حوار القفز.
  Future<int?> recordKhatmaPosition(int planId, int page) async {
    final index = _khatmaPlanIndex(planId);
    if (index == -1) return null;
    _ensureKhatmaTodayKey();
    final plan = _khatmaPlans[index];
    final clamped = page.clamp(1, 604);
    final updated = plan.copyWith(lastPositionPage: clamped);
    _khatmaPlans = [..._khatmaPlans]..[index] = updated;
    await _persistKhatmaPlan(updated);
    return clamped;
  }

  /// يسجّل صفحات مقروءة فعلاً في نطاق `[fromPage, toPage]` — صف واحد لكل
  /// صفحة فريدة باليوم (المفتاح المركّب يمنع التكرار)، ويحدّث الموضع.
  /// يُرجع عدد الصفحات **الجديدة** المسجَّلة فعلاً (قد يكون ٠ لو الكل
  /// مسجَّل مسبقاً اليوم).
  Future<int> recordKhatmaPagesRead(
    int planId,
    int fromPage,
    int toPage, {
    int? positionPage,
    String source = 'mushaf',
  }) async {
    final index = _khatmaPlanIndex(planId);
    if (index == -1) return 0;
    _ensureKhatmaTodayKey();
    final plan = _khatmaPlans[index];
    final start = fromPage < plan.startPage ? plan.startPage : fromPage;
    final end = toPage.clamp(1, 604);
    if (end < start) {
      if (positionPage != null) {
        await recordKhatmaPosition(planId, positionPage);
      }
      return 0;
    }
    final todaySet = _khatmaTodayPages.putIfAbsent(planId, () => <int>{});
    final allSet = _khatmaReadPages.putIfAbsent(planId, () => <int>{});
    final newPages = <int>[
      for (var page = start; page <= end; page++)
        if (!todaySet.contains(page)) page,
    ];
    if (newPages.isNotEmpty) {
      final now = DateTime.now();
      try {
        await _db.batch((batch) {
          batch.insertAll(
            _db.khatmaReadingLog,
            [
              for (final page in newPages)
                KhatmaReadingLogCompanion.insert(
                  planId: planId,
                  dateDay: _khatmaTodayKey,
                  page: page,
                  source: Value(source),
                  readAt: now,
                ),
            ],
            mode: InsertMode.insertOrIgnore,
          );
        });
      } catch (e) {
        debugPrint('تعذّر تسجيل صفحات الختمة: $e');
        return 0;
      }
      todaySet.addAll(newPages);
      allSet.addAll(newPages);
    }
    final newCurrent = end > plan.currentPage ? end : plan.currentPage;
    final position = (positionPage ?? end).clamp(1, 604);
    final updated = _withKhatmaCounts(
      plan.copyWith(currentPage: newCurrent, lastPositionPage: position),
    );
    final wasCompleted = plan.isCompleted;
    _khatmaPlans = [..._khatmaPlans]..[index] = updated;
    if (!wasCompleted && updated.isCompleted) _historicalCompletedKhatmas++;
    await _persistKhatmaPlan(updated);
    return newPages.length;
  }

  /// يسجّل ورداً يدوياً («تمت القراءة» من مصحف آخر): يبدأ من [fromPage]
  /// ويسجّل [pagesToRead] صفحة **جديدة** فقط، متخطّياً ما سُجّل اليوم
  /// مسبقاً — بلا قفزة إلى `expectedPageByNow` وبلا احتساب مئات الصفحات.
  Future<int> markKhatmaPortionRead(
    int planId, {
    required int fromPage,
    required int pagesToRead,
    String source = 'manual',
  }) async {
    final index = _khatmaPlanIndex(planId);
    if (index == -1 || pagesToRead <= 0) return 0;
    _ensureKhatmaTodayKey();
    final plan = _khatmaPlans[index];
    final todaySet = _khatmaTodayPages.putIfAbsent(planId, () => <int>{});
    final pages = <int>[];
    var page = fromPage.clamp(plan.startPage, 604);
    while (page <= 604 && pages.length < pagesToRead) {
      if (!todaySet.contains(page)) pages.add(page);
      page++;
    }
    if (pages.isEmpty) return 0;
    return recordKhatmaPagesRead(
      planId,
      pages.first,
      pages.last,
      positionPage: pages.last,
      source: source,
    );
  }

  /// يفعّل خطة تعويض بوتيرة [pagesPerDay] (٢/٤/٦ عادةً) بدءاً من اليوم —
  /// الوتيرة تصبح ورد اليوم، وتاريخ الانتهاء يُحسب من المتبقّي الفعلي.
  Future<KhatmaPlan?> startKhatmaCompensation(
    int planId,
    int pagesPerDay,
  ) async {
    final index = _khatmaPlanIndex(planId);
    if (index == -1) return null;
    _ensureKhatmaTodayKey();
    final perDay = pagesPerDay.clamp(1, 604);
    final plan = _khatmaPlans[index];
    final updated = _withKhatmaCounts(
      plan.copyWith(
        compensationPagesPerDay: perDay,
        compensationStartDate: DateTime.now(),
      ),
    );
    _khatmaPlans = [..._khatmaPlans]..[index] = updated;
    await _persistKhatmaPlan(updated);
    return updated;
  }

  /// يلغي خطة التعويض ويعود لتوزيع [KhatmaPlan.targetDays] الأصلي.
  Future<KhatmaPlan?> cancelKhatmaCompensation(int planId) async {
    final index = _khatmaPlanIndex(planId);
    if (index == -1) return null;
    _ensureKhatmaTodayKey();
    final plan = _khatmaPlans[index];
    final updated = _withKhatmaCounts(plan.copyWith(clearCompensation: true));
    _khatmaPlans = [..._khatmaPlans]..[index] = updated;
    await _persistKhatmaPlan(updated);
    return updated;
  }

  /// تسجيل متعمَّد لتقدّم الختمة بقفزة للأمام (تعديل يدوي/استعادة سحابية) —
  /// يثبّت [KhatmaPlan.baselinePage] على الصفحة الجديدة كي لا تُحتسب
  /// الصفحات القديمة مرّتين، ولا يزيد «قرأت اليوم».
  Future<int?> markKhatmaProgress(int planId, int page) async {
    final index = _khatmaPlanIndex(planId);
    if (index == -1) return null;
    _ensureKhatmaTodayKey();
    final plan = _khatmaPlans[index];
    final clamped = page.clamp(1, 604);
    final effective = clamped > plan.currentPage ? clamped : plan.currentPage;
    final updated = _withKhatmaCounts(
      plan.copyWith(
        currentPage: effective,
        lastPositionPage: clamped,
        baselinePage: effective > plan.baselinePage
            ? effective
            : plan.baselinePage,
      ),
    );
    final wasCompleted = plan.isCompleted;
    _khatmaPlans = [..._khatmaPlans]..[index] = updated;
    if (!wasCompleted && updated.isCompleted) _historicalCompletedKhatmas++;
    await _persistKhatmaPlan(updated);
    return effective;
  }

  /// توافق خلفي مع الاسم القديم: تحديث الموضع فقط، لا احتساب قراءة.
  /// المسارات الجديدة تستخدم [recordKhatmaPosition]/[recordKhatmaPagesRead].
  Future<int?> updateKhatmaCurrentPage(int planId, int page) =>
      recordKhatmaPosition(planId, page);

  // --- خطط الحفظ (أكثر من خطة بنفس الوقت، راجع توثيق [HifzPlan]) ---

  List<HifzPlan> get hifzPlans => List.unmodifiable(_hifzPlans);

  /// إجمالي خطط الحفظ المكتملة تاريخياً — لا ينقص بحذف أو إلغاء خطة مكتملة.
  int get totalCompletedHifzPlansCount {
    final activeCount = _hifzPlans.where((p) => p.isCompleted).length;
    return _historicalCompletedHifzPlans > activeCount
        ? _historicalCompletedHifzPlans
        : activeCount;
  }

  /// **لا تلمس أي خطة سابقة** — بخلاف `startKhatma` (يفرض صفاً نشطاً
  /// واحداً)، هون كل استدعاء يضيف خطة مستقلة جديدة فوق القائمة، بطلب
  /// صاحب المشروع الصريح: "خليه بقدر اعمل من غير ما احذف القديمة واحفظ
  /// القديمة ومعلوماتها والتاريخ تبعها".
  Future<HifzPlan> startHifzPlan({
    required int fromAyahId,
    required int toAyahId,
  }) async {
    final now = DateTime.now();
    final id = await _db
        .into(_db.hifzPlans)
        .insert(
          HifzPlansCompanion.insert(
            fromAyahId: fromAyahId,
            toAyahId: toAyahId,
            currentAyahId: fromAyahId,
            createdAt: now,
          ),
        );
    final plan = HifzPlan(
      id: id,
      fromAyahId: fromAyahId,
      toAyahId: toAyahId,
      currentAyahId: fromAyahId,
      createdAt: now,
    );
    _hifzPlans = [plan, ..._hifzPlans];
    // بذر مراجعة الآية الأولى فوراً — [updateHifzCurrentAyah] وحدها لا تبذر
    // إلا عند **تقدّم** فعلي بعد `fromAyahId`، فلولا هذا كانت أول آية بأي
    // خطة لا تحصل على صفّ مراجعة أبداً لو بقي المستخدم بنفس الصفحة الأولى.
    await _seedHifzReviewRange(id, fromAyahId, fromAyahId);
    return plan;
  }

  static const String _kDeletedHifzDatesKey = 'deleted_hifz_created_dates';

  Future<List<String>> getDeletedHifzCreatedDates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return List<String>.from(
        prefs.getStringList(_kDeletedHifzDatesKey) ?? const <String>[],
      );
    } catch (_) {
      return const <String>[];
    }
  }

  static String _hifzSecKey(DateTime dt, [int? fromAyahId, int? toAyahId]) {
    final sec = dt.millisecondsSinceEpoch ~/ 1000;
    if (fromAyahId != null && toAyahId != null) {
      return 'sec:$sec|$fromAyahId|$toAyahId';
    }
    return 'sec:$sec';
  }

  Future<void> _recordDeletedHifzCreatedAt(
    DateTime createdAt, {
    int? fromAyahId,
    int? toAyahId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tokens = <String>[
        createdAt.toIso8601String(),
        '${createdAt.millisecondsSinceEpoch}',
        _hifzSecKey(createdAt),
        if (fromAyahId != null && toAyahId != null) ...[
          '${createdAt.millisecondsSinceEpoch}|$fromAyahId|$toAyahId',
          _hifzSecKey(createdAt, fromAyahId, toAyahId),
        ],
      ];
      final list = List<String>.from(
        prefs.getStringList(_kDeletedHifzDatesKey) ?? const <String>[],
      );
      var changed = false;
      for (final token in tokens) {
        if (!list.contains(token)) {
          list.add(token);
          changed = true;
        }
      }
      if (list.length > 200) {
        list.removeRange(0, list.length - 200);
        changed = true;
      }
      if (changed) {
        await prefs.setStringList(_kDeletedHifzDatesKey, list);
      }
    } catch (_) {}
  }

  /// يطبّق قائمة تواريخ خطط الحفظ المحذوفة سحابياً — يمنع عودة أي خطة محذوفة
  /// عند إعادة فتح التطبيق أو المزامنة عبر الأجهزة.
  Future<void> applyDeletedHifzDatesFromCloud(List<String> dates) async {
    if (dates.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final merged = {
        ...(prefs.getStringList(_kDeletedHifzDatesKey) ?? const <String>[]),
        ...dates,
      }.toList();
      if (merged.length > 200) {
        merged.removeRange(0, merged.length - 200);
      }
      await prefs.setStringList(_kDeletedHifzDatesKey, merged);
      final deletedSet = merged.toSet();
      final toDelete = _hifzPlans
          .where(
            (p) =>
                deletedSet.contains(p.createdAt.toIso8601String()) ||
                deletedSet.contains('${p.createdAt.millisecondsSinceEpoch}') ||
                deletedSet.contains(_hifzSecKey(p.createdAt)) ||
                deletedSet.contains(
                  _hifzSecKey(p.createdAt, p.fromAyahId, p.toAyahId),
                ) ||
                deletedSet.contains(
                  '${p.createdAt.millisecondsSinceEpoch}|${p.fromAyahId}|${p.toAyahId}',
                ),
          )
          .map((p) => p.id)
          .toList();
      for (final id in toDelete) {
        await cancelHifzPlan(id);
      }
    } catch (_) {}
  }

  /// حذف خطة واحدة بعينها (`planId`) — الخطط الأخرى تبقى بلا تغيير. حذف
  /// حقيقي (`active = false`، لا تُقرأ ثانية بـ[preload]) مع حفظ بصمة
  /// الحذف لمنع عودتها عند المزامنة السحابية أو إعادة فتح التطبيق.
  Future<void> cancelHifzPlan(int planId) async {
    final index = _hifzPlans.indexWhere((p) => p.id == planId);
    if (index != -1) {
      final plan = _hifzPlans[index];
      await _recordDeletedHifzCreatedAt(
        plan.createdAt,
        fromAyahId: plan.fromAyahId,
        toAyahId: plan.toAyahId,
      );
    } else {
      final row = await (_db.select(_db.hifzPlans)
            ..where((t) => t.id.equals(planId)))
          .getSingleOrNull();
      if (row != null) {
        await _recordDeletedHifzCreatedAt(
          row.createdAt,
          fromAyahId: row.fromAyahId,
          toAyahId: row.toAyahId,
        );
      }
    }
    _hifzPlans = _hifzPlans.where((p) => p.id != planId).toList();
    await (_db.update(_db.hifzPlans)..where((t) => t.id.equals(planId))).write(
      const HifzPlansCompanion(active: Value(false)),
    );
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove('hifz_plan_meta_$planId');
    } catch (_) {}
  }

  /// يُستدعى **فقط** أثناء "تابع الحفظ" (`hifzPracticeMode` بـ
  /// `mushaf_screen.dart`) — لا علاقة له بـ`setLastReadPage`/`bumpStreakIfNewDay`
  /// العاديين، هذا صلب فصل تقدّم الحفظ عن تقدّم القراءة. `planId` يحدّد
  /// أي خطة (من عدّة خطط ممكنة الآن) يخصّها هذا التقدّم. لا شيء لو الخطة
  /// غير موجودة (حُذفت مثلاً بتبويب آخر أثناء الممارسة).
  Future<void> updateHifzCurrentAyah(int planId, int ayahId) async {
    final index = _hifzPlans.indexWhere((p) => p.id == planId);
    if (index == -1) return;
    final plan = _hifzPlans[index];
    final clamped = ayahId.clamp(plan.fromAyahId, plan.toAyahId);
    if (clamped >= plan.toAyahId && plan.currentAyahId < plan.toAyahId) {
      _historicalCompletedHifzPlans++;
    }
    final updated = HifzPlan(
      id: plan.id,
      fromAyahId: plan.fromAyahId,
      toAyahId: plan.toAyahId,
      currentAyahId: clamped,
      createdAt: plan.createdAt,
    );
    _hifzPlans = [..._hifzPlans]..[index] = updated;
    await (_db.update(_db.hifzPlans)..where((t) => t.id.equals(planId))).write(
      HifzPlansCompanion(currentAyahId: Value(clamped)),
    );
    // بذر صفوف مراجعة SM-2 (راجع [HifzAyahReviews]) لكل آية وصل لها التقدّم
    // **لأول مرة** — فقط عند تقدّم فعلي للأمام (لا رجوع لصفحة سابقة)، ولكل
    // آية بالنطاق المقطوع بين الموضع القديم والجديد (صفحة واحدة قد تحوي
    // عدة آيات، لا الآية الأولى فقط).
    if (clamped > plan.currentAyahId) {
      await _seedHifzReviewRange(planId, plan.currentAyahId + 1, clamped);
    }
  }

  /// `INSERT OR IGNORE` لكل آية بالنطاق `[fromAyahId, toAyahId]` — لا يمسّ
  /// صفاً موجوداً مسبقاً (لو رجع المستخدم لنفس النطاق مرة أخرى). `dueDate`
  /// الابتدائي = اليوم (متاحة للمراجعة فوراً)، لا تأخير أول.
  ///
  /// **`batch()` إلزامي هون لا حلقة `insert` مفردة بـ`await` لكل صفّ** —
  /// باج أداء حقيقي مُكتشَف على جهاز فعلي: `preload()` (يستدعي هذا عبر
  /// البذر الرجعي لخطط قديمة) يُنتظَر **قبل** `runApp` بـ`main.dart`، فحلقة
  /// مئات/آلاف عمليات `await` متسلسلة (نطاق خطة حفظ كبير موجودة فعلاً)
  /// كانت تُجمِّد إقلاع التطبيق كاملاً بلا أي شاشة تظهر ("بطل يفتح" —
  /// بلاغ صاحب المشروع الحقيقي). دفعة واحدة (`batch`) تُنفَّذ بمعاملة
  /// SQLite واحدة بغض النظر عن عدد الصفوف.
  Future<void> _seedHifzReviewRange(
    int planId,
    int fromAyahId,
    int toAyahId,
  ) async {
    if (toAyahId < fromAyahId) return;
    final today = _isoDateKey(DateTime.now());
    try {
      await _db.batch((batch) {
        batch.insertAll(_db.hifzAyahReviews, [
          for (var id = fromAyahId; id <= toAyahId; id++)
            HifzAyahReviewsCompanion.insert(
              planId: planId,
              ayahId: id,
              dueDate: today,
            ),
        ], mode: InsertMode.insertOrIgnore);
      });
    } catch (e) {
      debugPrint('تعذّر بذر مراجعة الحفظ للنطاق $fromAyahId..$toAyahId: $e');
    }
  }

  /// آيات خطة `planId` المستحقّة للمراجعة اليوم (`dueDate <= اليوم`)، مرتّبة
  /// بترتيب الآيات. راجع "مراجعة ذكية (SRS)" بخطة الميزة.
  Future<List<int>> dueHifzAyahIdsForPlan(int planId) async {
    try {
      final today = _isoDateKey(DateTime.now());
      final rows =
          await (_db.select(_db.hifzAyahReviews)
                ..where(
                  (t) =>
                      t.planId.equals(planId) &
                      t.dueDate.isSmallerOrEqualValue(today),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.ayahId)]))
              .get();
      return rows.map((r) => r.ayahId).toList();
    } catch (e) {
      debugPrint('تعذّر جلب آيات المراجعة المستحقة: $e');
      return const [];
    }
  }

  /// عدد آيات خطة `planId` المستحقّة اليوم — لشارة "N آية للمراجعة" بـ
  /// `HifzScreen` بلا جلب القائمة كاملة.
  Future<int> dueHifzAyahCountForPlan(int planId) async {
    try {
      final today = _isoDateKey(DateTime.now());
      final rows =
          await (_db.select(_db.hifzAyahReviews)..where(
                (t) =>
                    t.planId.equals(planId) &
                    t.dueDate.isSmallerOrEqualValue(today),
              ))
              .get();
      return rows.length;
    } catch (e) {
      debugPrint('تعذّر حساب عدد آيات المراجعة المستحقة: $e');
      return 0;
    }
  }

  /// خوارزمية SM-2 مبسّطة بـ٤ درجات تقييم (نمط Anki الشائع، لا مقياس ٠-٥
  /// الأصلي كاملاً): `0`=لم أتذكر، `1`=بصعوبة، `2`=جيد، `3`=سهل. دالة نقيّة
  /// (بلا آثار جانبية) لسهولة الاختبار المستقل عن قاعدة البيانات.
  static ({double ease, int intervalDays, int repetitions}) applySm2({
    required double ease,
    required int intervalDays,
    required int repetitions,
    required int quality,
  }) {
    if (quality <= 0) {
      return (ease: ease, intervalDays: 1, repetitions: 0);
    }
    final newRepetitions = repetitions + 1;
    final int newInterval;
    if (newRepetitions == 1) {
      newInterval = 1;
    } else if (newRepetitions == 2) {
      newInterval = 6;
    } else {
      newInterval = (intervalDays * ease).round();
    }
    final gap = 3 - quality;
    final newEase = (ease + (0.1 - gap * (0.08 + gap * 0.02))).clamp(1.3, 2.8);
    return (
      ease: newEase,
      intervalDays: newInterval < 1 ? 1 : newInterval,
      repetitions: newRepetitions,
    );
  }

  /// يقيّم آية واحدة بخطة `planId` بدرجة `quality` (راجع [applySm2]) ويحدّث
  /// جدولتها. لو لا صف سابق لها (لم تُبذَر بعد — مثلاً استُدعيت بلا مرور
  /// بـ[updateHifzCurrentAyah] أولاً) يبدأ بالقيم الافتراضية (`ease=2.5`).
  Future<void> gradeHifzAyahReview(int planId, int ayahId, int quality) async {
    try {
      final existing =
          await (_db.select(_db.hifzAyahReviews)..where(
                (t) => t.planId.equals(planId) & t.ayahId.equals(ayahId),
              ))
              .getSingleOrNull();

      final result = applySm2(
        ease: existing?.easeFactor ?? 2.5,
        intervalDays: existing?.intervalDays ?? 0,
        repetitions: existing?.repetitions ?? 0,
        quality: quality,
      );
      final dueDate = _isoDateKey(
        DateTime.now().add(Duration(days: result.intervalDays)),
      );

      await _db
          .into(_db.hifzAyahReviews)
          .insertOnConflictUpdate(
            HifzAyahReviewsCompanion.insert(
              planId: planId,
              ayahId: ayahId,
              easeFactor: Value(result.ease),
              intervalDays: Value(result.intervalDays),
              repetitions: Value(result.repetitions),
              dueDate: dueDate,
              lastReviewedAt: Value(DateTime.now()),
            ),
          );
    } catch (e) {
      debugPrint('تعذّر تسجيل تقييم مراجعة الحفظ: $e');
    }
  }

  // --- تذكير يومي للحفظ ---

  /// هل راجع المستخدم آية حفظ واحدة على الأقل اليوم (أي صف `lastReviewedAt`
  /// بحدود اليوم التقويمي الحالي)؟ يُستخدَم لجعل تذكير الحفظ واعياً بالإنجاز
  /// الفعلي بنفس فكرة `readToday`/`syncDailyWirdReminder` — لا حاجة لعمود
  /// "سلسلة" مخصَّص، صف واحد اليوم يكفي دليلاً.
  Future<bool> hifzReviewedToday() async {
    try {
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final row =
          await (_db.select(_db.hifzAyahReviews)
                ..where(
                  (t) => t.lastReviewedAt.isBiggerOrEqualValue(startOfDay),
                )
                ..limit(1))
              .getSingleOrNull();
      return row != null;
    } catch (e) {
      debugPrint('تعذّر التحقق من مراجعة الحفظ اليوم: $e');
      return false;
    }
  }

  /// خريطة حالة إتقان حفظ الآيات (متقن: 'mastered' 🟩، يحتاج تعاهد/مراجعة: 'needsReview' 🟨)
  Future<Map<int, String>> allHifzMasteryMap() async {
    try {
      final today = _isoDateKey(DateTime.now());
      final allRows = await _db.select(_db.hifzAyahReviews).get();
      final map = <int, String>{};

      for (final r in allRows) {
        if (r.dueDate.compareTo(today) > 0 || r.repetitions >= 2) {
          map[r.ayahId] = 'mastered';
        } else {
          map[r.ayahId] = 'needsReview';
        }
      }

      for (final plan in _hifzPlans) {
        for (var id = plan.fromAyahId; id <= plan.currentAyahId; id++) {
          map.putIfAbsent(id, () => 'needsReview');
        }
      }

      final hifzBookmarks = await (_db.select(
        _db.bookmarks,
      )..where((t) => t.label.equals('hifz'))).get();
      for (final b in hifzBookmarks) {
        map.putIfAbsent(b.ayahId, () => 'mastered');
      }

      return map;
    } catch (e) {
      debugPrint('تعذّر جلب خريطة إتقان الحفظ: $e');
      return const {};
    }
  }

  /// تعيين حالة إتقان آية محددة يدوياً
  Future<void> setAyahMasteryStatus(int ayahId, String status) async {
    final today = _isoDateKey(DateTime.now());
    final futureDate = _isoDateKey(
      DateTime.now().add(const Duration(days: 30)),
    );
    final planId = _hifzPlans.isNotEmpty ? _hifzPlans.first.id : 1;

    try {
      if (status == 'unmemorized') {
        await (_db.delete(
          _db.hifzAyahReviews,
        )..where((t) => t.ayahId.equals(ayahId))).go();
      } else if (status == 'mastered') {
        await _db
            .into(_db.hifzAyahReviews)
            .insertOnConflictUpdate(
              HifzAyahReviewsCompanion.insert(
                planId: planId,
                ayahId: ayahId,
                dueDate: futureDate,
                repetitions: const Value(3),
                easeFactor: const Value(2.5),
                lastReviewedAt: Value(DateTime.now()),
              ),
            );
      } else if (status == 'needsReview') {
        await _db
            .into(_db.hifzAyahReviews)
            .insertOnConflictUpdate(
              HifzAyahReviewsCompanion.insert(
                planId: planId,
                ayahId: ayahId,
                dueDate: today,
                repetitions: const Value(1),
                easeFactor: const Value(2.1),
                lastReviewedAt: Value(
                  DateTime.now().subtract(const Duration(days: 2)),
                ),
              ),
            );
      }
    } catch (e) {
      debugPrint('تعذّر تحديث حالة حفظ الآية: $e');
    }
  }

  /// تعيين حالة إتقان مجموعة آيات دفعة واحدة (لسورة كاملة أو صفحة أو نطاق)
  Future<void> setMultipleAyahsMasteryStatus(
    List<int> ayahIds,
    String status,
  ) async {
    if (ayahIds.isEmpty) return;
    final today = _isoDateKey(DateTime.now());
    final futureDate = _isoDateKey(
      DateTime.now().add(const Duration(days: 30)),
    );
    final planId = _hifzPlans.isNotEmpty ? _hifzPlans.first.id : 1;

    try {
      if (status == 'unmemorized') {
        await (_db.delete(
          _db.hifzAyahReviews,
        )..where((t) => t.ayahId.isIn(ayahIds))).go();
      } else {
        final isMastered = status == 'mastered';
        await _db.batch((batch) {
          batch.insertAllOnConflictUpdate(
            _db.hifzAyahReviews,
            ayahIds
                .map(
                  (id) => HifzAyahReviewsCompanion.insert(
                    planId: planId,
                    ayahId: id,
                    dueDate: isMastered ? futureDate : today,
                    repetitions: Value(isMastered ? 3 : 1),
                    easeFactor: Value(isMastered ? 2.5 : 2.1),
                    lastReviewedAt: Value(
                      isMastered
                          ? DateTime.now()
                          : DateTime.now().subtract(const Duration(days: 2)),
                    ),
                  ),
                )
                .toList(),
          );
        });
      }
    } catch (e) {
      debugPrint('تعذّر تحديث دفعة آيات الحفظ: $e');
    }
  }

  bool get hifzEnabled => _hifzEnabled;
  int? get hifzHour => _hifzHour;
  int get hifzMinute => _hifzMinute;

  Future<void> setHifzReminder({
    required bool enabled,
    int? hour,
    int? minute,
  }) async {
    _hifzEnabled = enabled;
    if (hour != null) _hifzHour = hour;
    if (minute != null) _hifzMinute = minute;
    await _db
        .into(_db.hifzSettings)
        .insertOnConflictUpdate(
          HifzSettingsCompanion(
            id: const Value(1),
            enabled: Value(enabled),
            reminderHour: _hifzHour == null
                ? const Value.absent()
                : Value(_hifzHour),
            reminderMinute: Value(_hifzMinute),
          ),
        );
  }

  // --- تذكيرات أنشطة عامة (أذكار الصباح/المساء، الورد اليومي...) ---
  // بمفتاح `category` — راجع توثيق [ActivityReminders] بـ`user_tables.dart`.

  bool reminderEnabledFor(String category) =>
      _activityReminders[category]?.enabled ?? false;
  int? reminderHourFor(String category) => _activityReminders[category]?.hour;
  int reminderMinuteFor(String category) =>
      _activityReminders[category]?.minute ?? 0;

  Future<void> setActivityReminder(
    String category, {
    required bool enabled,
    int? hour,
    int? minute,
  }) async {
    final current = _activityReminders[category];
    final newHour = hour ?? current?.hour;
    final newMinute = minute ?? current?.minute ?? 0;
    _activityReminders[category] = (
      enabled: enabled,
      hour: newHour,
      minute: newMinute,
    );
    await _db
        .into(_db.activityReminders)
        .insertOnConflictUpdate(
          ActivityRemindersCompanion(
            category: Value(category),
            enabled: Value(enabled),
            reminderHour: newHour == null
                ? const Value.absent()
                : Value(newHour),
            reminderMinute: Value(newMinute),
          ),
        );
  }

  // --- إعدادات الصوت ---

  String get reciterId => _reciterId;

  Future<void> setReciterId(String id) async {
    _reciterId = id;
    await _db
        .into(_db.audioSettings)
        .insertOnConflictUpdate(
          AudioSettingsCompanion(id: const Value(1), reciterId: Value(id)),
        );
  }

  double get speed => _speed;

  Future<void> setSpeed(double speed) async {
    _speed = speed;
    await _db
        .into(_db.audioSettings)
        .insertOnConflictUpdate(
          AudioSettingsCompanion(id: const Value(1), speed: Value(speed)),
        );
  }

  /// وضع "سماع مباشر" — راجع توثيق `AudioSettings.liveListenEnabled`.
  bool get liveListenEnabled => _liveListenEnabled;

  Future<void> setLiveListenEnabled(bool value) async {
    _liveListenEnabled = value;
    await _db
        .into(_db.audioSettings)
        .insertOnConflictUpdate(
          AudioSettingsCompanion(
            id: const Value(1),
            liveListenEnabled: Value(value),
          ),
        );
  }

  /// وضع "استماع فقط" — تشغيل صوتي متسلسل للسور بلا تفاعل لمسي (راجع
  /// `QuranAudioController._advanceToNextSurahIfListenOnly`).
  bool get listenOnlyModeEnabled => _listenOnlyModeEnabled;

  Future<void> setListenOnlyModeEnabled(bool value) async {
    _listenOnlyModeEnabled = value;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('listen_only_mode_enabled', value);
    } catch (_) {}
  }

  /// وضع "لا تُزعجني وقت القراءة" — راجع `lib/core/platform/dnd_service.dart`.
  bool get dndWhileReadingEnabled => _dndWhileReadingEnabled;

  Future<void> setDndWhileReadingEnabled(bool value) async {
    _dndWhileReadingEnabled = value;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('dnd_while_reading_enabled', value);
    } catch (_) {}
  }

  /// وضع "الصامت التلقائي وقت الصلاة"
  bool get dndDuringPrayerEnabled => _dndDuringPrayerEnabled;

  Future<void> setDndDuringPrayerEnabled(bool value) async {
    _dndDuringPrayerEnabled = value;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('dnd_during_prayer_enabled', value);
    } catch (_) {}
  }

  /// نسخ احتياطي سحابي دوري تلقائي — راجع
  /// `CloudSyncController.maybeAutoSync` (يعمل فقط لمستخدم مسجَّل دخول
  /// فعلياً، بلا أي أثر إن لم يكن كذلك). مفعَّل افتراضياً خلافاً لـ
  /// `dndWhileReadingEnabled` لأنه بلا أي تأثير جانبي محسوس على المستخدم
  /// (مجرد رفع/سحب صامت لبيانات هو أصلاً وافق على مزامنتها بتسجيل الدخول).
  bool get autoCloudBackupEnabled => _autoCloudBackupEnabled;

  Future<void> setAutoCloudBackupEnabled(bool value) async {
    _autoCloudBackupEnabled = value;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('auto_cloud_backup_enabled', value);
    } catch (_) {}
  }

  // --- اسم المستخدم والملف الشخصي ---
  String get userName => _userName;

  Future<void> setUserName(String name) async {
    _userName = name.trim();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('user_display_name', _userName);
    } catch (_) {}
  }

  String get userAvatar => _userAvatar;

  Future<void> setUserAvatar(String avatar) async {
    _userAvatar = avatar.trim();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('user_profile_avatar', _userAvatar);
    } catch (_) {}
  }

  // --- صوت الأذان (المؤذن) — راجع adhan_voices.dart ---

  String get adhanVoiceId => _adhanVoiceId;

  Future<void> setAdhanVoiceId(String id) async {
    _adhanVoiceId = id;
    await _db
        .into(_db.adhanSettings)
        .insertOnConflictUpdate(
          AdhanSettingsCompanion(id: const Value(1), voiceId: Value(id)),
        );
  }

  // --- فواصل المصحف (راجع BookmarkTypes) ---

  int? activityBookmarkAyah(String type) => _activityBookmarks[type];

  /// يضبط فاصلة `type` على `ayahId` — يستبدل أي فاصلة سابقة لنفس النوع
  /// (مخزن أحادي، لا قائمة). راجع توثيق `ActivityBookmarks`.
  Future<void> setActivityBookmark(String type, int ayahId) async {
    _activityBookmarks[type] = ayahId;
    await _db
        .into(_db.activityBookmarks)
        .insertOnConflictUpdate(
          ActivityBookmarksCompanion.insert(
            type: type,
            ayahId: ayahId,
            setAt: DateTime.now(),
          ),
        );
  }

  Future<void> clearActivityBookmark(String type) async {
    _activityBookmarks.remove(type);
    await (_db.delete(
      _db.activityBookmarks,
    )..where((t) => t.type.equals(type))).go();
  }

  // --- تصنيف ملوَّن حرّ متعدّد الآيات (راجع AyahColorTags) ---

  /// كل معرّفات الآيات المصنَّفة بنوع [type] — عدد غير محدود، بخلاف
  /// [activityBookmarkAyah] (آية واحدة فقط).
  Set<int> ayahColorTagsFor(String type) => _ayahColorTags[type] ?? const {};

  /// كل أنواع التصنيف المطبَّقة على آية واحدة (قد تكون أكثر من نوع معاً —
  /// مثلاً "حفظ" و"تدبر" لنفس الآية).
  Set<String> colorTagsForAyah(int ayahId) => {
    for (final type in BookmarkTypes.all)
      if (_ayahColorTags[type]?.contains(ayahId) ?? false) type,
  };

  /// يبدّل تصنيف [type] على [ayahId]: يضيفه لو غائب، يزيله لو موجود —
  /// بخلاف [setActivityBookmark] (يستبدل دائماً، لا تبديل).
  Future<void> toggleAyahColorTag(String type, int ayahId) async {
    final current = _ayahColorTags.putIfAbsent(type, () => {});
    if (current.contains(ayahId)) {
      current.remove(ayahId);
      await (_db.delete(
        _db.ayahColorTags,
      )..where((t) => t.type.equals(type) & t.ayahId.equals(ayahId))).go();
    } else {
      current.add(ayahId);
      await _db
          .into(_db.ayahColorTags)
          .insertOnConflictUpdate(
            AyahColorTagsCompanion.insert(
              type: type,
              ayahId: ayahId,
              taggedAt: DateTime.now(),
            ),
          );
    }
  }

  // --- تفعيل إشعارات الأذان — بمفتاح `prayer` ('master' + خمس صلوات) ---
  // راجع توثيق [AdhanNotificationSettings] بـ`user_tables.dart` وغلاف
  // `AdhanNotificationPrefs` بـ`adhan_notification_prefs.dart`.

  /// كل الإشعارات `false` افتراضياً (بما فيها الأذان والسنن) — لا يُرسَل أي
  /// إشعار تلقائي حتى يفعّل المستخدم بنفسه ما يحتاجه فقط.
  bool adhanNotifEnabled(String prayerKey) {
    final saved = _adhanNotifEnabled[prayerKey];
    if (saved != null) return saved;
    return false;
  }

  Future<void> setAdhanNotifEnabled(String prayerKey, bool value) async {
    _adhanNotifEnabled[prayerKey] = value;
    await _db
        .into(_db.adhanNotificationSettings)
        .insertOnConflictUpdate(
          AdhanNotificationSettingsCompanion(
            prayer: Value(prayerKey),
            enabled: Value(value),
          ),
        );
  }

  // --- عدد آيات جلسات قيام الليل (راجع QiyamAyahLog) ---
  // استعلام مباشر لا تحميل بالذاكرة — نفس منطق [weekCompletionFor].

  Future<int> qiyamAyahCountFor(String dateKey) async {
    final row = await (_db.select(
      _db.qiyamAyahLog,
    )..where((t) => t.dateKey.equals(dateKey))).getSingleOrNull();
    return row?.ayahCount ?? 0;
  }

  /// يضيف `delta` لعدّاد آيات اليوم (لا يستبدله) في معاملة ذرّية — جلسات متعدّدة بنفس
  /// الليلة تتراكم بأمان بلا سباق قراءة-تعديل-كتابة.
  Future<int> addQiyamAyahCount(String dateKey, int delta) async {
    return await _db.transaction(() async {
      final row = await (_db.select(
        _db.qiyamAyahLog,
      )..where((t) => t.dateKey.equals(dateKey))).getSingleOrNull();
      final current = row?.ayahCount ?? 0;
      final next = current + delta;
      await _db
          .into(_db.qiyamAyahLog)
          .insertOnConflictUpdate(
            QiyamAyahLogCompanion.insert(
              dateKey: dateKey,
              ayahCount: Value(next),
            ),
          );
      return next;
    });
  }

  // --- إحصاء استخدام أدوات شاشة "أدواتي" (راجع ToolUsageStats) ---
  // استعلام مباشر لا تحميل بالذاكرة — نفس منطق [qiyamAyahCountFor].

  /// يسجّل ضغطة على أداة `toolId` (يزيد العدّاد بمعاملة ذرّية، نفس مبدأ
  /// [addQiyamAyahCount]) — يغذّي صف "الأكثر استخدامًا" بشاشة "أدواتي".
  Future<void> recordToolTap(String toolId) async {
    await _db.transaction(() async {
      final row = await (_db.select(
        _db.toolUsageStats,
      )..where((t) => t.toolId.equals(toolId))).getSingleOrNull();
      final next = (row?.tapCount ?? 0) + 1;
      await _db
          .into(_db.toolUsageStats)
          .insertOnConflictUpdate(
            ToolUsageStatsCompanion.insert(
              toolId: toolId,
              tapCount: Value(next),
              lastUsedAt: Value(DateTime.now()),
            ),
          );
    });
  }

  /// أعلى [limit] أدوات استخداماً (الأكثر ضغطاً أولاً، وعند التساوي
  /// الأحدث استخداماً) — لصف "الأكثر استخدامًا" المثبَّت بشاشة "أدواتي".
  /// فارغة قبل أول ضغطة على أي أداة؛ الشاشة تتعامل مع هذا كحالة ابتدائية.
  Future<List<String>> mostUsedToolIds({int limit = 4}) async {
    final rows =
        await (_db.select(_db.toolUsageStats)
              ..orderBy([
                (t) => OrderingTerm.desc(t.tapCount),
                (t) => OrderingTerm.desc(t.lastUsedAt),
              ])
              ..limit(limit))
            .get();
    return rows.map((r) => r.toolId).toList();
  }

  // --- لوحة ألوان صفحة المصحف (راجع MushafColorSettings/mushaf_palettes.dart) ---

  String get mushafPaletteId => _mushafPaletteId;

  Future<void> setMushafPaletteId(String id) async {
    _mushafPaletteId = id;
    await _db
        .into(_db.mushafColorSettings)
        .insertOnConflictUpdate(
          MushafColorSettingsCompanion(
            id: const Value(1),
            paletteId: Value(id),
          ),
        );
  }

  /// وضع "المصحف الليلي" — `off`/`on`/`auto` (راجع توثيق `MushafColorSettings.nightMode`).
  String get mushafNightMode => _mushafNightMode;

  Future<void> setMushafNightMode(String mode) async {
    _mushafNightMode = mode;
    await _db
        .into(_db.mushafColorSettings)
        .insertOnConflictUpdate(
          MushafColorSettingsCompanion(
            id: const Value(1),
            nightMode: Value(mode),
          ),
        );
  }

  // --- لون تمييز التطبيق العام (راجع AppThemeSettings/app_accent_colors.dart) ---

  String get accentColorId => _accentColorId;

  Future<void> setAccentColorId(String id) async {
    _accentColorId = id;
    await _db
        .into(_db.appThemeSettings)
        .insertOnConflictUpdate(
          AppThemeSettingsCompanion(
            id: const Value(1),
            accentColorId: Value(id),
          ),
        );
  }

  // --- إعداد أذكار وأدعية كل ساعة ---

  bool get hourlyDhikrEnabled => _hourlyDhikrEnabled;
  int get hourlyDhikrStartHour => _hourlyDhikrStartHour;
  int get hourlyDhikrEndHour => _hourlyDhikrEndHour;
  int get hourlyDhikrIntervalHours => _hourlyDhikrIntervalHours;
  int get hourlyDhikrIntervalMinutes => _hourlyDhikrIntervalMinutes;

  Future<void> setHourlyDhikr({
    required bool enabled,
    int? startHour,
    int? endHour,
    int? intervalMinutes,
    int? intervalHours,
  }) async {
    _hourlyDhikrEnabled = enabled;
    if (startHour != null) _hourlyDhikrStartHour = startHour;
    if (endHour != null) _hourlyDhikrEndHour = endHour;
    if (intervalMinutes != null) {
      _hourlyDhikrIntervalMinutes = intervalMinutes;
      _hourlyDhikrIntervalHours = (intervalMinutes / 60).clamp(1, 24).toInt();
    } else if (intervalHours != null) {
      _hourlyDhikrIntervalHours = intervalHours;
      _hourlyDhikrIntervalMinutes = intervalHours * 60;
    }
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('hourly_dhikr_enabled', _hourlyDhikrEnabled);
      await sp.setInt('hourly_dhikr_start_hour', _hourlyDhikrStartHour);
      await sp.setInt('hourly_dhikr_end_hour', _hourlyDhikrEndHour);
      await sp.setInt(
        'hourly_dhikr_interval_minutes',
        _hourlyDhikrIntervalMinutes,
      );
      await sp.setInt('hourly_dhikr_interval_hours', _hourlyDhikrIntervalHours);
    } catch (_) {}
  }

  // --- تكرار عام (بالدقائق) لأي تذكير — راجع توثيق [_reminderIntervalMinutes] ---

  /// `null` = مرة واحدة (السلوك الافتراضي، بلا تكرار).
  int? reminderIntervalMinutesFor(String category) =>
      _reminderIntervalMinutes[category];

  Future<void> setReminderIntervalMinutes(String category, int? minutes) async {
    if (minutes == null) {
      _reminderIntervalMinutes.remove(category);
    } else {
      _reminderIntervalMinutes[category] = minutes;
    }
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        'reminder_interval_minutes_map',
        jsonEncode(_reminderIntervalMinutes),
      );
    } catch (_) {}
  }

  // --- إعداد متابعة "هل صليت؟" (راجع PrayerCheckinSettings) ---

  bool get prayerCheckinEnabled => _prayerCheckinEnabled;
  int get prayerCheckinFirstDelayMinutes => _prayerCheckinFirstDelayMinutes;

  Future<void> setPrayerCheckinSettings({
    required bool enabled,
    int? firstDelayMinutes,
  }) async {
    _prayerCheckinEnabled = enabled;
    if (firstDelayMinutes != null) {
      _prayerCheckinFirstDelayMinutes = firstDelayMinutes;
    }
    await _db
        .into(_db.prayerCheckinSettings)
        .insertOnConflictUpdate(
          PrayerCheckinSettingsCompanion(
            id: const Value(1),
            enabled: Value(_prayerCheckinEnabled),
            firstDelayMinutes: Value(_prayerCheckinFirstDelayMinutes),
          ),
        );
  }

  // --- تنبيه "أذكار بعد الصلاة" (مستقل عن متابعة "هل صليت؟" أعلاه) ---

  bool get postPrayerAzkarEnabled => _postPrayerAzkarEnabled;
  int get postPrayerAzkarDelayMinutes => _postPrayerAzkarDelayMinutes;

  Future<void> setPostPrayerAzkarSettings({
    required bool enabled,
    int? delayMinutes,
  }) async {
    _postPrayerAzkarEnabled = enabled;
    if (delayMinutes != null) _postPrayerAzkarDelayMinutes = delayMinutes;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('post_prayer_azkar_enabled', _postPrayerAzkarEnabled);
      await sp.setInt(
        'post_prayer_azkar_delay_minutes',
        _postPrayerAzkarDelayMinutes,
      );
    } catch (_) {}
  }

  // --- تذكير "السنن الرواتب" (مستقل عن أذكار بعد الصلاة أعلاه) ---

  bool get rawatibEnabled => _rawatibEnabled;

  Future<void> setRawatibEnabled(bool enabled) async {
    _rawatibEnabled = enabled;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool('rawatib_reminder_enabled', _rawatibEnabled);
    } catch (_) {}
  }

  // --- "تحدي شخصي يومي عشوائي" (راجع `home/daily_challenge.dart`) ---

  bool get dailyChallengeCompletedToday =>
      _dailyChallengeCompletedDateKey == _dateKey(DateTime.now());

  Future<void> markDailyChallengeCompletedToday() async {
    _dailyChallengeCompletedDateKey = _dateKey(DateTime.now());
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        'daily_challenge_completed_date',
        _dailyChallengeCompletedDateKey!,
      );
    } catch (_) {}
  }

  // --- الموقع لمواقيت الصلاة/القبلة ---

  double? get lat => _lat;
  double? get lon => _lon;
  String? get cityName => _cityName;
  bool get hasLocation => _lat != null && _lon != null;

  Future<void> setLocation({
    required double lat,
    required double lon,
    required String cityName,
  }) async {
    _lat = lat;
    _lon = lon;
    _cityName = cityName;
    await _db
        .into(_db.locationSettings)
        .insertOnConflictUpdate(
          LocationSettingsCompanion(
            id: const Value(1),
            lat: Value(lat),
            lon: Value(lon),
            cityName: Value(cityName),
          ),
        );
  }

  String get calculationMethod => _calcMethod;

  Future<void> setCalculationMethod(String key) async {
    _calcMethod = key;
    await _db
        .into(_db.locationSettings)
        .insertOnConflictUpdate(
          LocationSettingsCompanion(id: const Value(1), calcMethod: Value(key)),
        );
  }

  // --- المسبحة ---

  int get tasbihCount => _tasbihCount;

  Future<void> setTasbihCount(int value) async {
    _tasbihCount = value;
    await _db
        .into(_db.tasbihCounter)
        .insertOnConflictUpdate(
          TasbihCounterCompanion(id: const Value(1), count: Value(value)),
        );
  }

  // --- هجرة لمرة واحدة من SharedPreferences (راجع prefs_migration.dart) ---

  /// يكتب قيماً خاماً مباشرة إلى drift بلا لمس الذاكرة المؤقتة (تُحمَّل
  /// أصلاً بـ[preload] بعد الهجرة مباشرة) وبلا منطق الأعمال المعتاد
  /// (مثلاً بتاريخ بدء ختمة أصلي محفوظ لا `DateTime.now()`). يُستخدم
  /// **فقط** أثناء الهجرة لمرة واحدة.
  Future<void> restoreMigratedData({
    int? lastPage,
    int? streakDays,
    String? streakLastDay,
    DateTime? khatmaStartDate,
    int? khatmaTargetDays,
    int? khatmaCurrentPage,
  }) async {
    await _db.transaction(() async {
      if (lastPage != null || streakDays != null || streakLastDay != null) {
        await _db
            .into(_db.readingProgress)
            .insertOnConflictUpdate(
              ReadingProgressCompanion(
                id: const Value(1),
                lastPage: lastPage == null
                    ? const Value.absent()
                    : Value(lastPage),
                streakDays: streakDays == null
                    ? const Value.absent()
                    : Value(streakDays),
                streakLastDay: streakLastDay == null
                    ? const Value.absent()
                    : Value(streakLastDay),
              ),
            );
      }
      if (khatmaStartDate != null && khatmaTargetDays != null) {
        final existingKhatma = await (_db.select(
          _db.khatmaPlans,
        )..where((t) => t.startDate.equals(khatmaStartDate))).get();
        if (existingKhatma.isEmpty) {
          await _db
              .into(_db.khatmaPlans)
              .insert(
                KhatmaPlansCompanion.insert(
                  startDate: khatmaStartDate,
                  targetDays: khatmaTargetDays,
                  startPage: const Value(1),
                  // **بند ٥-٣**: الخطة القديمة كانت تقدّمها يُحسَب من
                  // `last_read_page` العام (بلا عمود تقدّم خاص)، فترحيلها
                  // بـ`currentPage: 0` كان يُصفّر تقدّمها المرئي فجأة.
                  // نطابقها مع الصفحة المقروءة المهاجَرة — نفس منطق هجرة
                  // drift القديمة (راجع `user_database.dart`, `from < 12`).
                  // `baselinePage`/`lastPositionPage` تُملآن أيضاً كي يبقى
                  // التقدّم المحسوب (`pagesRead`) صحيحاً بعد انتقال الحساب
                  // إلى سجل `KhatmaReadingLog`.
                  currentPage: Value(
                    khatmaCurrentPage == null
                        ? 0
                        : khatmaCurrentPage.clamp(0, 604),
                  ),
                  baselinePage: Value(
                    khatmaCurrentPage == null
                        ? 0
                        : khatmaCurrentPage.clamp(0, 604),
                  ),
                  lastPositionPage: Value(
                    khatmaCurrentPage?.clamp(1, 604),
                  ),
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }
      }
    });
  }

  // --- ملاحظات الآيات (راجع AyahNotes/ayah_actions_sheet.dart) ---
  // استعلام مباشر عند الطلب لا تحميل بالذاكرة — ملاحظات نادرة العدد مقارنة
  // بالفواصل، لا حاجة preload بالإقلاع.

  Future<String?> noteForAyah(int ayahId) async {
    final row = await (_db.select(
      _db.ayahNotes,
    )..where((t) => t.ayahId.equals(ayahId))).getSingleOrNull();
    return row?.noteText;
  }

  Future<void> setNoteForAyah(int ayahId, String text) async {
    await _db
        .into(_db.ayahNotes)
        .insertOnConflictUpdate(
          AyahNotesCompanion.insert(
            ayahId: Value(ayahId),
            noteText: text,
            updatedAt: DateTime.now(),
          ),
        );
  }

  Future<void> clearNoteForAyah(int ayahId) async {
    await (_db.delete(
      _db.ayahNotes,
    )..where((t) => t.ayahId.equals(ayahId))).go();
  }

  /// كل معرّفات الآيات التي عليها ملاحظة — لعلامة صغيرة على الآية بصفحة
  /// المصحف نفسها (بلا تحميل نص الملاحظات، فقط المعرّفات). راجع
  /// `mushaf_page_widget.dart` (`_notedAyahIdsProvider`).
  Future<Set<int>> notedAyahIds() async {
    final rows = await _db.select(_db.ayahNotes).get();
    return rows.map((r) => r.ayahId).toSet();
  }

  /// كل الملاحظات، الأحدث تعديلاً أولاً — لشاشة "ملاحظاتي" (`notes_screen.dart`).
  Future<List<AyahNote>> allNotes() async {
    return (_db.select(
      _db.ayahNotes,
    )..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])).get();
  }

  // --- عادات مخصّصة (راجع توثيق [CustomHabit]/[CustomHabits]) ---

  List<CustomHabit> get customHabits => List.unmodifiable(_customHabits);

  Future<CustomHabit> createCustomHabit({
    required String title,
    int targetDaily = 1,
    int? reminderHour,
    int reminderMinute = 0,
  }) async {
    final now = DateTime.now();
    final id = await _db
        .into(_db.customHabits)
        .insert(
          CustomHabitsCompanion.insert(
            title: title,
            targetDaily: Value(targetDaily),
            reminderHour: Value(reminderHour),
            reminderMinute: Value(reminderMinute),
            remindersEnabled: Value(reminderHour != null),
            createdAt: now,
          ),
        );
    final habit = CustomHabit(
      id: id,
      title: title,
      targetDaily: targetDaily,
      reminderHour: reminderHour,
      reminderMinute: reminderMinute,
      remindersEnabled: reminderHour != null,
      createdAt: now,
    );
    _customHabits = [..._customHabits, habit];
    return habit;
  }

  /// حذف حقيقي (`active = false`، لا تُقرأ ثانية بـ[preload]) — نفس
  /// `cancelHifzPlan`. سجلّات `CustomHabitLogs` القديمة تبقى بقاعدة البيانات
  /// (لا فائدة حذفها، ولا تُقرأ ثانية لعادة غير نشطة).
  Future<void> deleteCustomHabit(int habitId) async {
    _customHabits = _customHabits.where((h) => h.id != habitId).toList();
    await (_db.update(_db.customHabits)..where((t) => t.id.equals(habitId)))
        .write(const CustomHabitsCompanion(active: Value(false)));
  }

  Future<void> setCustomHabitReminder(
    int habitId, {
    required bool enabled,
    int? hour,
    int? minute,
  }) async {
    final index = _customHabits.indexWhere((h) => h.id == habitId);
    if (index == -1) return;
    final habit = _customHabits[index];
    final newHour = hour ?? habit.reminderHour;
    final newMinute = minute ?? habit.reminderMinute;
    final updated = CustomHabit(
      id: habit.id,
      title: habit.title,
      targetDaily: habit.targetDaily,
      reminderHour: newHour,
      reminderMinute: newMinute,
      remindersEnabled: enabled,
      createdAt: habit.createdAt,
    );
    _customHabits = [..._customHabits]..[index] = updated;
    await (_db.update(
      _db.customHabits,
    )..where((t) => t.id.equals(habitId))).write(
      CustomHabitsCompanion(
        remindersEnabled: Value(enabled),
        reminderHour: newHour == null ? const Value.absent() : Value(newHour),
        reminderMinute: Value(newMinute),
      ),
    );
  }

  Future<int> customHabitProgressFor(int habitId, String dateKey) async {
    final row =
        await (_db.select(_db.customHabitLogs)..where(
              (t) => t.habitId.equals(habitId) & t.dateKey.equals(dateKey),
            ))
            .getSingleOrNull();
    return row?.count ?? 0;
  }

  Future<int> customHabitProgressToday(int habitId) =>
      customHabitProgressFor(habitId, _dateKey(DateTime.now()));

  /// يضيف `delta` لتقدّم اليوم (لا يستبدله) في معاملة ذرّية — نفس مبدأ [addQiyamAyahCount].
  /// لو وصل التقدّم الجديد لهدف العادة اليومي، يبمب سلسلة الاستمرار
  /// المجمَّعة [UserCategories.customHabitsAny] (راجع توثيقها) — دفاعي
  /// بلا شرط "أول مرة اليوم" هون تحديداً، [bumpCategoryStreakIfNewDay]
  /// نفسها لا تفعل شيئاً لو نُودِيت مرتين بنفس اليوم.
  Future<int> addCustomHabitProgress(int habitId, {int delta = 1}) async {
    final today = _dateKey(DateTime.now());
    final next = await _db.transaction(() async {
      final row =
          await (_db.select(_db.customHabitLogs)..where(
                (t) => t.habitId.equals(habitId) & t.dateKey.equals(today),
              ))
              .getSingleOrNull();
      final current = row?.count ?? 0;
      final calculated = (current + delta).clamp(0, 1 << 30);
      await _db
          .into(_db.customHabitLogs)
          .insertOnConflictUpdate(
            CustomHabitLogsCompanion.insert(
              habitId: habitId,
              dateKey: today,
              count: Value(calculated),
            ),
          );
      return calculated;
    });

    final habitIndex = _customHabits.indexWhere((h) => h.id == habitId);
    final habit = habitIndex == -1 ? null : _customHabits[habitIndex];
    if (habit != null && next >= habit.targetDaily) {
      await bumpCategoryStreakIfNewDay(UserCategories.customHabitsAny);
    }
    return next;
  }

  /// سلسلة الاستمرار **تُحسَب مباشرة من `CustomHabitLogs`** (لا كاش منفصل
  /// كـ[CategoryStreaks]) — عدد صحيح متوقَّع لعدد عادات صغير، راجع توثيق
  /// الجدول بـ`user_tables.dart`. يومٌ "تمّ" فيه = وصل تقدّمه لهدفه اليومي
  /// (`targetDaily`) أو أكثر. يتوقّف عند أول يوم مقطوع بالرجوع للخلف من
  /// اليوم (أو من أمس لو اليوم لسا ناقص، حتى لا تُصفَّر السلسلة بمجرّد عدم
  /// إتمام هدف اليوم بعد قبل انتهائه).
  Future<int> customHabitStreakDays(int habitId, int targetDaily) async {
    final rows = await (_db.select(
      _db.customHabitLogs,
    )..where((t) => t.habitId.equals(habitId))).get();
    final doneByDate = {
      for (final r in rows) r.dateKey: r.count >= targetDaily,
    };
    var cursor = DateTime.now();
    if (doneByDate[_dateKey(cursor)] != true) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (doneByDate[_dateKey(cursor)] == true) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  // --- سجل القراءة/الاستماع/السبحات التراكمي (راجع ReadingLog/AudioLog/
  // TasbihLog بـ`user_tables.dart`) — دفاتر تراكمية (صف لكل جلسة/دفعة، لا
  // صف محدَّث لكل يوم كـ[CategoryDailyLog])، تُجمَّع بالاستعلام عند الطلب.
  // نتائج التجميع (لا الصفوف الخام) تُخزَّن بذاكرة مؤقتة قصيرة العمر
  // (دقيقة واحدة) بمفتاح المدى المطلوب — أكثر من مستهلك (بطاقة "ورد
  // اليوم"، التقرير الأسبوعي، الرئيسية) يطلب نفس المدى تقريباً بنفس اللحظة.

  final Map<int, ({int pages, int ayahs, int minutes, DateTime cachedAt})>
  _readingLogCache = {};
  final Map<int, ({int minutes, DateTime cachedAt})> _audioLogCache = {};
  final Map<String, DateTime?> _tasbihLastCompletedCache = {};

  static const _logCacheTtl = Duration(minutes: 1);

  /// يسجّل جلسة قراءة واحدة (فرق صفحات موجب عادةً) — لا شيء لو كل القيم
  /// صفر (تجنّباً لصفوف فارغة عديمة الفائدة عند كل زيارة صفحة بلا تقدّم فعلي).
  Future<void> logReadingSession({
    required int pagesRead,
    int ayahsRead = 0,
    int minutesSpent = 0,
  }) async {
    if (pagesRead <= 0 && ayahsRead <= 0 && minutesSpent <= 0) return;
    try {
      final todayIso = _isoDateKey(DateTime.now());
      if (_todayReadingLogKey != todayIso) {
        _todayReadingLogKey = todayIso;
        _todayReadingLogPages = 0;
      }
      await _db
          .into(_db.readingLog)
          .insert(
            ReadingLogCompanion.insert(
              dateDay: todayIso,
              pagesRead: Value(pagesRead),
              ayahsRead: Value(ayahsRead),
              minutesSpent: Value(minutesSpent),
            ),
          );
      _todayReadingLogPages += pagesRead;
      _readingLogCache.clear();
    } catch (e) {
      debugPrint('تعذّر تسجيل جلسة قراءة: $e');
    }
  }

  /// يسجّل دفعة ثوانٍ استماع فعلي (كل ٣٠ ثانية تشغيل أو عند الإيقاف، راجع
  /// `quran_audio_controller.dart`).
  Future<void> logAudioSeconds(int seconds) async {
    if (seconds <= 0) return;
    try {
      await _db
          .into(_db.audioLog)
          .insert(
            AudioLogCompanion.insert(
              dateDay: _isoDateKey(DateTime.now()),
              seconds: Value(seconds),
            ),
          );
      _audioLogCache.clear();
    } catch (e) {
      debugPrint('تعذّر تسجيل ثواني استماع: $e');
    }
  }

  /// يسجّل إتمام سبحة/ذكر بعدد مستهدف (`azkarKey` يطابق مفتاح السبحة
  /// الثابت بمكتبة `tasbih_screen.dart`).
  Future<void> logTasbihCompletion(String azkarKey, int count) async {
    try {
      await _db
          .into(_db.tasbihLog)
          .insert(
            TasbihLogCompanion.insert(
              dateDay: _isoDateKey(DateTime.now()),
              azkarKey: azkarKey,
              count: Value(count),
              completedAt: DateTime.now(),
            ),
          );
      _tasbihLastCompletedCache.remove(azkarKey);
    } catch (e) {
      debugPrint('تعذّر تسجيل إتمام سبحة "$azkarKey": $e');
    }
  }

  /// عدد الصفحات المقروءة فعلياً اليوم (أعلى قيمة بين جلسات القراءة بالمصحف
  /// وصفحات الختمة المسجّلة اليوم) — يمنع احتساب صفحات وهمية قبل القراءة.
  int get todayPagesReadCount {
    _ensureKhatmaTodayKey();
    final todayIso = _isoDateKey(DateTime.now());
    final sessionPages = _todayReadingLogKey == todayIso
        ? _todayReadingLogPages
        : 0;
    final khatmaPages = <int>{
      for (final s in _khatmaTodayPages.values) ...s,
    }.length;
    return sessionPages > khatmaPages ? sessionPages : khatmaPages;
  }

  /// إجمالي الصفحات/الآيات/الدقائق المقروءة خلال آخر [days] يوماً تقويمياً
  /// (اليوم ضمنها).
  Future<({int pages, int ayahs, int minutes})> getReadingLog(int days) async {
    final cached = _readingLogCache[days];
    if (cached != null &&
        DateTime.now().difference(cached.cachedAt) < _logCacheTtl) {
      return (
        pages: cached.pages,
        ayahs: cached.ayahs,
        minutes: cached.minutes,
      );
    }
    try {
      final keys = {
        for (var i = 0; i < days; i++)
          _isoDateKey(DateTime.now().subtract(Duration(days: i))),
      };
      final rows = await (_db.select(
        _db.readingLog,
      )..where((t) => t.dateDay.isIn(keys))).get();
      var pages = 0, ayahs = 0, minutes = 0;
      for (final r in rows) {
        pages += r.pagesRead;
        ayahs += r.ayahsRead;
        minutes += r.minutesSpent;
      }
      _readingLogCache[days] = (
        pages: pages,
        ayahs: ayahs,
        minutes: minutes,
        cachedAt: DateTime.now(),
      );
      return (pages: pages, ayahs: ayahs, minutes: minutes);
    } catch (e) {
      debugPrint('تعذّر جلب سجل القراءة لآخر $days يوم: $e');
      return (pages: 0, ayahs: 0, minutes: 0);
    }
  }

  /// إجمالي دقائق الاستماع للتلاوة خلال آخر [days] يوماً تقويمياً (اليوم ضمنها).
  Future<int> getAudioMinutes(int days) async {
    final cached = _audioLogCache[days];
    if (cached != null &&
        DateTime.now().difference(cached.cachedAt) < _logCacheTtl) {
      return cached.minutes;
    }
    try {
      final keys = {
        for (var i = 0; i < days; i++)
          _isoDateKey(DateTime.now().subtract(Duration(days: i))),
      };
      final rows = await (_db.select(
        _db.audioLog,
      )..where((t) => t.dateDay.isIn(keys))).get();
      final totalSeconds = rows.fold<int>(0, (sum, r) => sum + r.seconds);
      final minutes = totalSeconds ~/ 60;
      _audioLogCache[days] = (minutes: minutes, cachedAt: DateTime.now());
      return minutes;
    } catch (e) {
      debugPrint('تعذّر جلب دقائق الاستماع لآخر $days يوم: $e');
      return 0;
    }
  }

  // --- استعادة/دمج من مزامنة سحابية اختيارية (راجع cloud_sync_service.dart) ---
  // بلا حلّ تعارض عام على مستوى كل حقل — راجع توثيق `CloudSyncController.
  // syncNow` لسبب هذا التبسيط المتعمَّد. القوائم/المجموعات (بحكم طبيعتها
  // المستقلة عن بعضها) تُدمَج اتحادياً بأمان (لا فقدان بيانات محلية).
  //
  // **بند ٥-٦ (١-١٤)**: خطط الختمة/الحفظ كانت تُرفَع كنسخة كاملة (LWW على
  // المصفوفة كلها) وتُستعاد **فقط لو الجهاز بلا أي خطة** — فجهاز ثانٍ عنده
  // خطة محلية كان يرفع ويمسح خطة الجهاز الأول من السحابة، وما يستقبل خطط
  // غيره أبداً (لا تقارب بين الأجهزة). الآن الدمج **اتحادي بالهوية**:
  // الخطة نفسها (نفس تاريخ البدء/الإنشاء) تُطابق ولا تُكرَّر، والخطط
  // الأخرى تُضاف، والتقدّم يأخذ الأعلى (تقدّم الختمة/الحفظ أحاديّ
  // الاتجاه عملياً — نأخذ الأبعد بلا رجوع).

  Future<void> mergeKhatmaPlansFromCloud(
    List<Map<String, dynamic>> plans,
  ) async {
    if (plans.isEmpty) return;
    try {
      final deletedSet = (await getDeletedKhatmaStartDates()).toSet();
      final toInsert = <KhatmaPlansCompanion>[];
      for (final p in plans) {
        final startDateRaw = p['startDate'];
        final targetDays = (p['targetDays'] as num?)?.toInt();
        if (startDateRaw is! String || targetDays == null || targetDays <= 0) {
          continue; // صفّ سحابي فاسد — نتخطّاه بلا كسر باقي الدمج
        }
        if (deletedSet.contains(startDateRaw)) continue;
        final startDate = DateTime.tryParse(startDateRaw);
        if (startDate == null) continue;
        if (deletedSet.contains(startDate.toIso8601String())) continue;
        final startPage = ((p['startPage'] as num?)?.toInt() ?? 1).clamp(
          1,
          604,
        );
        final cloudPage = ((p['currentPage'] as num?)?.toInt() ?? 0).clamp(
          0,
          604,
        );
        // أساس التقدّم وموضع «متابعة» — حقول جديدة؛ لو غابت (بيانات سحابية
        // قديمة) نستخدم `currentPage` كأساس كي لا يظهر التقدّم صفراً.
        final cloudBaseline =
            ((p['baselinePage'] as num?)?.toInt() ?? cloudPage).clamp(0, 604);
        final cloudPosition =
            ((p['lastPositionPage'] as num?)?.toInt() ?? cloudPage).clamp(
              0,
              604,
            );
        final cloudCompPerDay = (p['compensationPagesPerDay'] as num?)
            ?.toInt()
            .clamp(1, 604);
        final cloudCompStartRaw = p['compensationStartDate'];
        final cloudCompStart = cloudCompStartRaw is String
            ? DateTime.tryParse(cloudCompStartRaw)
            : null;

        final existingIndex = _khatmaPlans.indexWhere(
          (x) => x.startDate == startDate,
        );
        if (existingIndex == -1) {
          toInsert.add(
            KhatmaPlansCompanion.insert(
              startDate: startDate,
              targetDays: targetDays,
              startPage: Value(startPage),
              currentPage: Value(cloudPage),
              lastPositionPage: Value(cloudPosition),
              baselinePage: Value(cloudBaseline),
              compensationPagesPerDay: cloudCompPerDay == null
                  ? const Value.absent()
                  : Value(cloudCompPerDay),
              compensationStartDate: cloudCompStart == null
                  ? const Value.absent()
                  : Value(cloudCompStart),
            ),
          );
        } else {
          final localPlan = _khatmaPlans[existingIndex];
          if (cloudPage > localPlan.currentPage) {
            // تقدّم السحابة أبعد — قفزة متعمَّدة مسموحة
            // (`markKhatmaProgress`) لا التتابعي، ولو كان أقل نبقي تقدّم
            // الجهاز هذا (لا رجوع).
            await markKhatmaProgress(localPlan.id, cloudPage);
          }
          if (cloudCompPerDay != null &&
              localPlan.compensationPagesPerDay == null) {
            await startKhatmaCompensation(localPlan.id, cloudCompPerDay);
          }
        }
      }
      if (toInsert.isNotEmpty) {
        await _db.batch((batch) {
          batch.insertAll(_db.khatmaPlans, toInsert);
        });
        final rows = await (_db.select(
          _db.khatmaPlans,
        )..where((t) => t.active.equals(true))).get();
        _khatmaPlans = [
          for (final r in rows)
            _withKhatmaCounts(
              KhatmaPlan(
                id: r.id,
                startDate: r.startDate,
                targetDays: r.targetDays,
                startPage: r.startPage,
                currentPage: r.currentPage,
                lastPositionPage: r.lastPositionPage,
                baselinePage: r.baselinePage,
                compensationPagesPerDay: r.compensationPagesPerDay,
                compensationStartDate: r.compensationStartDate,
              ),
            ),
        ]..sort((a, b) => b.startDate.compareTo(a.startDate));
      }
    } catch (e) {
      debugPrint('تعذّر دمج خطط الختمة من السحابة: $e');
    }
  }

  Future<void> mergeHifzPlansFromCloud(List<Map<String, dynamic>> plans) async {
    if (plans.isEmpty) return;
    try {
      final deletedSet = (await getDeletedHifzCreatedDates()).toSet();
      final inactiveRows = await (_db.select(_db.hifzPlans)
            ..where((t) => t.active.equals(false)))
          .get();
      for (final row in inactiveRows) {
        deletedSet.add(row.createdAt.toIso8601String());
        deletedSet.add('${row.createdAt.millisecondsSinceEpoch}');
        deletedSet.add(_hifzSecKey(row.createdAt));
        deletedSet.add(
          _hifzSecKey(row.createdAt, row.fromAyahId, row.toAyahId),
        );
        deletedSet.add(
          '${row.createdAt.millisecondsSinceEpoch}|${row.fromAyahId}|${row.toAyahId}',
        );
      }

      final toInsert = <HifzPlansCompanion>[];
      for (final p in plans) {
        final fromAyahId = (p['fromAyahId'] as num?)?.toInt();
        final toAyahId = (p['toAyahId'] as num?)?.toInt();
        final createdAtRaw = p['createdAt'];
        if (fromAyahId == null ||
            toAyahId == null ||
            toAyahId < fromAyahId ||
            createdAtRaw is! String) {
          continue;
        }
        if (deletedSet.contains(createdAtRaw)) continue;
        final createdAt = DateTime.tryParse(createdAtRaw);
        if (createdAt == null) continue;
        if (deletedSet.contains(createdAt.toIso8601String()) ||
            deletedSet.contains('${createdAt.millisecondsSinceEpoch}') ||
            deletedSet.contains(_hifzSecKey(createdAt)) ||
            deletedSet.contains(_hifzSecKey(createdAt, fromAyahId, toAyahId)) ||
            deletedSet.contains(
              '${createdAt.millisecondsSinceEpoch}|$fromAyahId|$toAyahId',
            )) {
          continue;
        }
        final cloudAyah = ((p['currentAyahId'] as num?)?.toInt() ?? fromAyahId)
            .clamp(fromAyahId, toAyahId);

        final existing = _hifzPlans
            .where(
              (x) =>
                  x.createdAt == createdAt ||
                  _hifzSecKey(x.createdAt, x.fromAyahId, x.toAyahId) ==
                      _hifzSecKey(createdAt, fromAyahId, toAyahId),
            )
            .firstOrNull;
        if (existing == null) {
          toInsert.add(
            HifzPlansCompanion.insert(
              fromAyahId: fromAyahId,
              toAyahId: toAyahId,
              currentAyahId: cloudAyah,
              createdAt: createdAt,
            ),
          );
        } else if (cloudAyah > existing.currentAyahId) {
          // نفس الخطة على جهازين — نأخذ الأبعد فقط (لا رجوع بمؤشّر قديم).
          await updateHifzCurrentAyah(existing.id, cloudAyah);
        }
      }
      if (toInsert.isNotEmpty) {
        await _db.batch((batch) {
          batch.insertAll(_db.hifzPlans, toInsert);
        });
        final rows = await (_db.select(
          _db.hifzPlans,
        )..where((t) => t.active.equals(true))).get();
        _hifzPlans = [
          for (final r in rows)
            HifzPlan(
              id: r.id,
              fromAyahId: r.fromAyahId,
              toAyahId: r.toAyahId,
              currentAyahId: r.currentAyahId,
              createdAt: r.createdAt,
            ),
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        for (final plan in _hifzPlans) {
          await _seedHifzReviewRange(
            plan.id,
            plan.fromAyahId,
            plan.currentAyahId,
          );
        }
      }
    } catch (e) {
      debugPrint('تعذّر دمج خطط الحفظ من السحابة: $e');
    }
  }

  /// دمج اتحادي آمن — يضيف فقط علامات غير موجودة محلياً، لا يحذف شيئاً.
  Future<void> mergeBookmarksFromCloud(List<int> ayahIds) async {
    for (final id in ayahIds) {
      await addBookmarkIfAbsent(id);
    }
  }

  /// نفس مبدأ [mergeBookmarksFromCloud] لكن للأقسام المفضَّلة بمكتبة الأذكار.
  Future<void> mergeAzkarFavoritesFromCloud(List<int> categoryIds) async {
    for (final id in categoryIds) {
      if (!_azkarFavoriteCategoryIds.contains(id)) {
        await toggleAzkarFavorite(id);
      }
    }
  }

  /// إحصاءات اليوم الحالي للملخّص المسائي (راجع `evening_summary_text.dart`)
  /// — تجميعة خفيفة من مصادر موجودة أصلاً (سجلّات القراءة/الاستماع/السبحات
  /// + سلاسل الاستمرار اليومية للصلوات/الأذكار)، بلا جدول مخصَّص جديد.
  Future<({int pages, int minutes, int azkarCount, int prayersConfirmed})>
  eveningSummaryStatsToday() async {
    try {
      final reading = await getReadingLog(1);
      final minutes = await getAudioMinutes(1);

      final today = _isoDateKey(DateTime.now());
      final tasbihRows = await (_db.select(
        _db.tasbihLog,
      )..where((t) => t.dateDay.equals(today))).get();

      const azkarCategories = [
        UserCategories.morningAzkar,
        UserCategories.eveningAzkar,
        UserCategories.nightAzkar,
      ];
      final azkarCount =
          tasbihRows.length + azkarCategories.where(completedTodayFor).length;

      const prayerCategories = [
        UserCategories.fajr,
        UserCategories.dhuhr,
        UserCategories.asr,
        UserCategories.maghrib,
        UserCategories.isha,
      ];
      final prayersConfirmed = prayerCategories.where(completedTodayFor).length;

      return (
        pages: reading.pages,
        minutes: minutes,
        azkarCount: azkarCount,
        prayersConfirmed: prayersConfirmed,
      );
    } catch (e) {
      debugPrint('تعذّر حساب إحصاءات الملخّص المسائي: $e');
      return (pages: 0, minutes: 0, azkarCount: 0, prayersConfirmed: 0);
    }
  }

  /// آخر وقت اكتملت فيه سبحة `azkarKey` (`null` لو لم تكتمل قط).
  Future<DateTime?> getTasbihLastCompleted(String azkarKey) async {
    if (_tasbihLastCompletedCache.containsKey(azkarKey)) {
      return _tasbihLastCompletedCache[azkarKey];
    }
    try {
      final row =
          await (_db.select(_db.tasbihLog)
                ..where((t) => t.azkarKey.equals(azkarKey))
                ..orderBy([(t) => OrderingTerm.desc(t.completedAt)])
                ..limit(1))
              .getSingleOrNull();
      final result = row?.completedAt;
      _tasbihLastCompletedCache[azkarKey] = result;
      return result;
    } catch (e) {
      debugPrint('تعذّر جلب آخر إتمام لسبحة "$azkarKey": $e');
      return null;
    }
  }

  /// تفريغ شامل لكافة جداول وبيانات المستخدم عند تسجيل الخروج لمنع تلوث الحسابات
  Future<void> clearAllUserDataOnSignOut() async {
    try {
      // 1. تفريغ جداول الخطط والسجلات والفواصل والملاحظات
      await _db.delete(_db.khatmaPlans).go();
      await _db.delete(_db.khatmaReadingLog).go();
      await _db.delete(_db.hifzPlans).go();
      await _db.delete(_db.hifzAyahReviews).go();
      await _db.delete(_db.hifzSettings).go();
      await _db.delete(_db.bookmarks).go();
      await _db.delete(_db.readingLog).go();
      await _db.delete(_db.readingProgress).go();
      await _db.delete(_db.ayahNotes).go();
      await _db.delete(_db.ayahColorTags).go();
      await _db.delete(_db.customHabits).go();
      await _db.delete(_db.customHabitLogs).go();
      await _db.delete(_db.categoryDailyLog).go();
      await _db.delete(_db.categoryStreaks).go();
      await _db.delete(_db.qiyamAyahLog).go();
      await _db.delete(_db.azkarFavorites).go();
      await _db.delete(_db.activityBookmarks).go();
      await _db.delete(_db.tasbihLog).go();
      await _db.delete(_db.audioLog).go();
    } catch (e) {
      debugPrint('clearAllUserDataOnSignOut: database wipe error: $e');
    }

    // 2. تصفير الكاش الداخلي في الذاكرة
    _bookmarks.clear();
    _lastPage = null;
    _streakDays = 0;
    _streakLastDay = null;
    _khatmaPlans = [];
    _historicalCompletedKhatmas = 0;
    _khatmaReadPages.clear();
    _khatmaTodayPages.clear();
    _categoryStreakDays.clear();
    _categoryStreakLastDay.clear();
    _azkarFavoriteCategoryIds.clear();
    _hifzPlans = [];
    _historicalCompletedHifzPlans = 0;
    _activityBookmarks.clear();
    _ayahColorTags.clear();
    _customHabits = [];
    _userName = '';
    _userAvatar = '';
    _dailyChallengeCompletedDateKey = null;
    _tasbihCount = 0;
    _tasbihLastCompletedCache.clear();

    // 3. مسح المفاتيح الشخصية في SharedPreferences
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove('user_display_name');
      await sp.remove('user_profile_avatar');
      await sp.remove('cloud_sync_last_epoch_v1');
      await sp.remove('cloud_sync_known_hash_v1');
    } catch (e) {
      debugPrint('clearAllUserDataOnSignOut: prefs clear error: $e');
    }
  }
}

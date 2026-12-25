import 'package:flutter/foundation.dart' show VoidCallback, debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/services/reverse_geocode_service.dart';
import '../fasting/data/fasting_prefs.dart';
import '../notifications/adhan_notification_prefs.dart';
import '../notifications/adhan_notification_service.dart';
import 'manual_cities.dart';

const String kPrayerLocationManualOverrideKey =
    'prayer_location_manual_override';
const double kAutoLocationMinDistanceMeters = 3000.0;

DateTime? _lastAutoLocationCheckAt;
bool _autoLocationRefreshRunning = false;

/// نصوص GPS الثابتة القديمة — أي موقع محفوظ بأحد هذه الأسماء حرفياً معناه
/// لم يُحلَّل باسم منطقة حقيقي بعد (إما اتحدَّد **قبل** إضافة الـReverse
/// Geocoding، أو كتبه رادار المساجد بنص ثابت — راجع
/// `mosque_radar_screen.dart`)، فيحتاج تحديثاً تلقائياً.
const _kLegacyCityNamePlaceholders = {'الموقع الحالي (GPS)', 'الموقع الحالي'};

/// يحلّل اسم المنطقة تلقائياً **بلا أي ضغطة من المستخدم** — بطلب صاحب
/// المشروع "خليه بالعربي من غير ما اضغط زر التحديث": لو الموقع محفوظ
/// مسبقاً بأحد الأسماء الثابتة القديمة [_kLegacyCityNamePlaceholders]،
/// يعيد تحليله بنفس الإحداثيات المحفوظة فعلياً — بلا طلب موقع GPS جديد،
/// فقط استدعاء شبكة صغير. يُشاهَد (`ref.watch`) من شاشة الصلاة فيعمل
/// مرّة تلقائياً عند فتحها، ولا يعيد نفسه بعد النجاح (`cityName` يصير
/// غير الاسم الثابت فتتوقف الحاجة له).
final cityNameBackfillProvider = FutureProvider<void>((ref) async {
  final loc = ref.watch(locationPrefsProvider);
  if (!loc.hasLocation) return;
  if (!_kLegacyCityNamePlaceholders.contains(loc.cityName)) return;
  final resolved = await reverseGeocodeCityName(loc.lat!, loc.lon!);
  if (resolved == null) return;
  await loc.setLocation(lat: loc.lat!, lon: loc.lon!, cityName: resolved);
  ref.read(locationVersionProvider.notifier).bump();
});

/// إشعار بسيط يُعاد بناؤه عند تغيير الموقع/طريقة الحساب — نفس نمط
/// `bookmarkVersionProvider` (تخزين متزامن بلا Stream خاص به).
class LocationVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final locationVersionProvider = NotifierProvider<LocationVersionNotifier, int>(
  LocationVersionNotifier.new,
);

/// يجلب موقع GPS الفعلي أو يضبط مدينة يدوية، ويخزّنه بـ`LocationPrefs`.
/// حالة `AsyncValue<void>` تعكس فقط عملية "استخدام GPS" (تحتاج انتظار
/// إذن/قراءة حسّاس)؛ اختيار مدينة يدوي فوري لا يحتاج حالة تحميل.
///
/// **لم يُختبر تدفّق إذن GPS على جهاز فعلي** — لا هاتف متّصل الليلة. مبني
/// حسب توثيق `geolocator` الرسمي (فحص/طلب إذن ثم قراءة الموقع).
class LocationController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  Future<void> useGps() async {
    state = const AsyncValue.loading();
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw StateError(
          'خدمة الموقع غير مفعّلة بالجهاز — فعّلها من الإعدادات',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw StateError('إذن الموقع مرفوض');
      }
      if (permission == LocationPermission.deniedForever) {
        throw StateError('إذن الموقع مرفوض دائماً — فعّله من إعدادات النظام');
      }

      final position = await Geolocator.getCurrentPosition();
      final resolvedName = await reverseGeocodeCityName(
        position.latitude,
        position.longitude,
      );
      await ref
          .read(locationPrefsProvider)
          .setLocation(
            lat: position.latitude,
            lon: position.longitude,
            cityName: resolvedName ?? 'الموقع الحالي (GPS)',
          );
      await ref
          .read(sharedPreferencesProvider)
          .setBool(kPrayerLocationManualOverrideKey, false);
      ref.read(locationVersionProvider.notifier).bump();
      await _rescheduleAdhanNotifications();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// يضبط مدينة يدوية بلا أي إذن/شبكة — بديل كامل عن GPS لمن رفضه
  /// (بند ٢-٣). يحدّث الاسم والإحداثيات ثم يعيد جدولة الأذان فوراً.
  Future<void> useManualCity(ManualCity city) async {
    await ref
        .read(locationPrefsProvider)
        .setLocation(lat: city.lat, lon: city.lon, cityName: city.nameAr);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(kPrayerLocationManualOverrideKey, true);
    ref.read(locationVersionProvider.notifier).bump();
    await _rescheduleAdhanNotifications();
  }

  Future<void> setCalculationMethod(String key) async {
    await ref.read(locationPrefsProvider).setCalculationMethod(key);
    ref.read(locationVersionProvider.notifier).bump();
    await _rescheduleAdhanNotifications();
  }

  /// يعيد جدولة إشعارات الأذان لتطابق الموقع/الطريقة الجديدة — فشل صامت
  /// (استثناء لا يوقف تحديث الموقع نفسه، فقط الإشعارات قد تتأخر لإعادة
  /// جدولة لاحقة). تمرّ بالدالة الموحّدة كي لا تفقد مؤذن/نمط كل صلاة.
  Future<void> _rescheduleAdhanNotifications() async {
    try {
      await rescheduleAdhanNotificationsFromPrefs(
        location: ref.read(locationPrefsProvider),
        notifPrefs: ref.read(adhanNotificationPrefsProvider),
        userPrefs: ref.read(userPrefsProvider),
      );
    } catch (_) {
      // راجع تعليق الدالة — لا نُفشل تحديث الموقع بسبب الإشعارات.
    }
  }
}

final locationControllerProvider =
    NotifierProvider<LocationController, AsyncValue<void>>(
      LocationController.new,
    );

/// يعيد جدولة **كل** إشعارات الأذان (بما فيها مؤذن/نمط كل صلاة على حدة
/// ومتابعة "هل صليت؟") لتطابق أحدث تفضيلات محفوظة — تُستدعى من أي مكان
/// يُعدَّل فيه إعداد يؤثر على الجدولة (إزاحة وقت، مدة إقامة، تنبيه مبكر،
/// مؤذن صلاة بعينها، نمط التنبيه...). مستخرجة من `prayer_screen.dart`
/// (كانت `_rescheduleAdhans` خاصة بالملف) لتُشارَك مع أوراق سفلية بملفات
/// منفصلة (`widgets/prayer_detail_sheet.dart`,
/// `widgets/prayer_voice_picker_sheet.dart`) بلا تكرار.
Future<void> rescheduleAdhanNotifications(WidgetRef ref, LocationPrefs prefs) {
  return rescheduleAdhanNotificationsFromPrefs(
    location: prefs,
    notifPrefs: ref.read(adhanNotificationPrefsProvider),
    userPrefs: ref.read(userPrefsProvider),
  );
}

/// الجدولة الكاملة الموحّدة — تقبل التفضيلات مباشرة كي تخدم `WidgetRef`
/// وشاشات RIverpod و`ProviderContainer` عند الإقلاع بلا تكرار.
/// كل مسارات التطبيق يجب أن تمرّ من هنا حتى لا يمحو استدعاء جزئي إعدادات
/// المؤذن/النمط/الإقامة/الرواتب/الإزاحة (بند ٢-١).
Future<void> rescheduleAdhanNotificationsFromPrefs({
  required LocationPrefs location,
  required AdhanNotificationPrefs notifPrefs,
  required UserPrefs userPrefs,
}) async {
  if (userPrefs.excusedModeEnabled) {
    final svc = AdhanNotificationService.instance;
    await svc.cancelAll();
    await svc.cancelAllPreAdhanReminders();
    await svc.cancelAllPrayerCheckins();
    await svc.cancelAllPostPrayerAzkarReminders();
    await svc.cancelAllRawatibReminders();
    await svc.cancelAllImsakReminders();
    await svc.cancelAllIqamahReminders();
    return;
  }
  if (!location.hasLocation) return;
  // مفتاح "تنبيه السحور والإمساك" من مساعد الصيام (بند ٤-٢) — يُقرأ هنا كي
  // تمرّ كل مسارات الجدولة (الإقلاع/تغيير الموقع/تبديل المفتاح) به فعلياً.
  final suhoorReminderEnabled = await FastingPrefs().isSuhoorReminderEnabled();
  await AdhanNotificationService.instance.rescheduleUpcoming(
    lat: location.lat!,
    lon: location.lon!,
    methodKey: location.calculationMethod,
    isEnabled: notifPrefs.effectivelyEnabled,
    voiceId: userPrefs.adhanVoiceId,
    getVoiceIdFor: (m) => userPrefs.adhanVoiceFor(m.name),
    getModeFor: (m) => notifPrefs.notificationModeFor(m),
    preAdhanMinutes: userPrefs.preAdhanMinutes,
    checkinEnabled: userPrefs.prayerCheckinEnabled,
    checkinFirstDelayMinutes: userPrefs.prayerCheckinFirstDelayMinutes,
    postPrayerAzkarEnabled: userPrefs.postPrayerAzkarEnabled,
    postPrayerAzkarDelayMinutes: userPrefs.postPrayerAzkarDelayMinutes,
    rawatibEnabled: userPrefs.rawatibEnabled,
    suhoorReminderEnabled: suhoorReminderEnabled,
    getIqamahMinutesFor: (m) => userPrefs.iqamahMinutesFor(m.name),
    isIqamahEnabledFor: (m) => userPrefs.iqamahNotificationEnabledFor(m.name),
    getPreAdhanMinutesFor: (m) => userPrefs.preAdhanMinutesFor(m.name),
    getOffsetMinutesFor: (m) => userPrefs.prayerOffsetFor(m.name),
  );
}

/// يتحقق بصمت عند فتح التطبيق أو عودته من الخلفية ممّا إذا انتقل المستخدم
/// لموقع جديد (بمسافة لا تقل عن [kAutoLocationMinDistanceMeters]) فيحدّث
/// الإحداثيات واسم المدينة ويعيد جدولة الأذان تلقائياً — بدون طلب إذن موقع
/// قسرياً، وبدون المساس باختيار المدينة اليدوية الصريح.
Future<bool> autoRefreshLocationIfMoved({
  required LocationPrefs location,
  required AdhanNotificationPrefs notifPrefs,
  required UserPrefs userPrefs,
  SharedPreferences? sharedPreferences,
  VoidCallback? onLocationUpdated,
  bool force = false,
}) async {
  if (kIsWeb || _autoLocationRefreshRunning) return false;
  final now = DateTime.now();
  if (!force &&
      _lastAutoLocationCheckAt != null &&
      now.difference(_lastAutoLocationCheckAt!) < const Duration(minutes: 15)) {
    return false;
  }

  _autoLocationRefreshRunning = true;
  _lastAutoLocationCheckAt = now;
  try {
    final sp = sharedPreferences ?? await SharedPreferences.getInstance();
    if (sp.getBool(kPrayerLocationManualOverrideKey) == true) {
      return false;
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return false;
    }

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      position = await Geolocator.getLastKnownPosition();
    }
    if (position == null) return false;

    final moved =
        !location.hasLocation ||
        Geolocator.distanceBetween(
              location.lat!,
              location.lon!,
              position.latitude,
              position.longitude,
            ) >=
            kAutoLocationMinDistanceMeters;
    if (!moved) return false;

    final resolvedName = await reverseGeocodeCityName(
      position.latitude,
      position.longitude,
    );
    await location.setLocation(
      lat: position.latitude,
      lon: position.longitude,
      cityName: resolvedName ?? location.cityName ?? 'الموقع الحالي (GPS)',
    );
    onLocationUpdated?.call();

    await rescheduleAdhanNotificationsFromPrefs(
      location: location,
      notifPrefs: notifPrefs,
      userPrefs: userPrefs,
    );
    return true;
  } catch (e) {
    debugPrint('تحديث الموقع التلقائي تعذّر بصمت: $e');
    return false;
  } finally {
    _autoLocationRefreshRunning = false;
  }
}

/// يبدّل وضع «العذر الشرعي» ويُحدّث إشعارات الصلاة والصيام فوراً.
Future<void> toggleExcusedModeAndSync(
  WidgetRef ref, {
  required bool enabled,
}) async {
  final userPrefs = ref.read(userPrefsProvider);
  await userPrefs.setExcusedModeEnabled(enabled);
  ref.read(excusedModeVersionProvider.notifier).bump();
  ref.read(adhanNotificationVersionProvider.notifier).bump();
  ref.read(categoryStreakVersionProvider.notifier).bump();

  final notifPrefs = ref.read(adhanNotificationPrefsProvider);
  final loc = ref.read(locationPrefsProvider);
  final svc = AdhanNotificationService.instance;
  try {
    await rescheduleAdhanNotificationsFromPrefs(
      location: loc,
      notifPrefs: notifPrefs,
      userPrefs: userPrefs,
    );
    if (enabled) {
      await svc.scheduleFastingReminders(enabled: false);
      await svc.scheduleWhiteDaysReminder(enabled: false);
    } else {
      if (notifPrefs.sunnahFastingEnabled) {
        final fHour = userPrefs.reminderHourFor('sunnah_fasting_hour') ?? 20;
        final fMin = userPrefs.reminderMinuteFor('sunnah_fasting_hour');
        await svc.scheduleFastingReminders(
          enabled: true,
          hour: fHour,
          minute: fMin,
        );
      }
      if (notifPrefs.sunnahWhiteDaysEnabled) {
        final wHour = userPrefs.reminderHourFor('sunnah_white_days_hour') ?? 20;
        final wMin = userPrefs.reminderMinuteFor('sunnah_white_days_hour');
        await svc.scheduleWhiteDaysReminder(
          enabled: true,
          hour: wHour,
          minute: wMin,
        );
      }
    }
  } catch (e) {
    debugPrint('مزامنة إشعارات العذر الشرعي تعذّرت: $e');
  }
}

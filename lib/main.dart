import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:audio_service/audio_service.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/data/hadith/hadith_providers.dart';
import 'core/deep_links/deep_link_service.dart';
import 'core/platform/dnd_service.dart';
import 'core/data/user/hifz_prefs.dart';
import 'core/data/user/khatma_prefs.dart';
import 'core/data/user/location_prefs.dart';
import 'core/data/user/prefs_migration.dart';
import 'core/data/user/user_database.dart';
import 'core/data/user/user_prefs.dart';
import 'core/data/user/user_providers.dart';
import 'core/data/user/user_repository.dart';
import 'core/theme/app_accent_colors.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/audio/quran_audio_handler.dart';
import 'features/mushaf/mushaf_settings.dart';
import 'features/notifications/adhan_notification_prefs.dart';
import 'features/notifications/adhan_notification_service.dart';
import 'features/notifications/evening_summary_text.dart';
import 'features/notifications/notification_history_service.dart';
import 'features/notifications/push_notification_service.dart';
import 'features/notifications/reminder_messages.dart';
import 'features/notifications/smart_reminder_sync.dart';
import 'features/notifications/weekly_summary_text.dart';
import 'features/prayer/prayer_location_controller.dart';
import 'features/splash/splash_screen.dart';

/// مفتاح ملاح جذري — يسمح لـ`DeepLinkService` بالتنقّل (فتح حوار الانضمام
/// لمجموعة عبر رابط دعوة) بلا `BuildContext` محلي جاهز عند وصول الرابط.
final rootNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  // `user.db` (drift) — يحل محل بيانات المستخدم التي كانت بـSharedPreferences
  // مباشرة (تصميم-النظام.md §٢.٢/٢.٥). الهجرة والتحميل المسبق (preload)
  // *يجب* أن يكتملا قبل `runApp` حتى تبقى كل قراءات `UserPrefs`/`KhatmaPrefs`/...
  // متزامنة بالشاشات بلا إعادة كتابتها لـ`FutureProvider` — راجع تعليق
  // `UserRepository.preload`.
  final userDb = UserDatabase();
  final userRepo = UserRepository(userDb);
  try {
    await migrateSharedPreferencesToUserDb(prefs: prefs, repo: userRepo);
  } catch (e) {
    debugPrint('تحذير: تعذّرت هجرة SharedPreferences: $e');
  }
  try {
    await migrateAdhanNotificationPrefs(prefs: prefs, repo: userRepo);
  } catch (e) {
    debugPrint('تحذير: تعذّرت هجرة تفضيلات الأذان: $e');
  }
  if (!await _preloadUserData(userRepo)) {
    runApp(_StartupFailureApp(prefs: prefs, repo: userRepo));
    return;
  }

  _startApp(prefs, userRepo);
}

/// يحاول تحميل بيانات المستخدم مرّتين (فورية + بعد ٢٠٠مث) — `false` لو
/// فشلتا معاً. بلا هذا الفحص كانت شاشات التطبيق تُفتح فارغة بلا أي تفسير
/// (بند ٦-٥) لأن `UserPrefs` تقرأ من مستودع لم يكتمل تحميله.
Future<bool> _preloadUserData(UserRepository userRepo) async {
  try {
    await userRepo.preload();
    return true;
  } catch (e) {
    debugPrint(
      'تحذير: تعذّر التحميل المسبق لبيانات المستخدم (المحاولة الأولى): $e',
    );
    try {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await userRepo.preload();
      return true;
    } catch (e2) {
      debugPrint('تحذير حرج: فشل التحميل المسبق لبيانات المستخدم: $e2');
      return false;
    }
  }
}

/// بقية تهيئة الإقلاع بعد نجاح التحميل المسبق — مفصولة عن `main` كي تُكملها
/// شاشة فشل الإقلاع [_StartupFailureApp] بعد إعادة محاولة ناجحة.
void _startApp(SharedPreferences prefs, UserRepository userRepo) {
  // شبكة أمان لوضع "لا تُزعجني وقت القراءة": لو أُغلق التطبيق (تحطّم/قتل
  // النظام) أثناء الكتم فعلياً بشاشة المصحف، `MushafScreen.dispose` ما
  // بتنفَّذ أبداً فيبقى هاتف المستخدم مكتوماً للأبد بلا علمه. استدعاء غير
  // مشروط هون (بلا انتظار — لا يؤخّر الإقلاع) يُعيد فلتر المقاطعة
  // للوضع الطبيعي دائماً عند كل إقلاع؛ `DndService.setActive` نفسها آمنة
  // كلياً لو الإذن غير ممنوح أو لو ماكانت مكتومة أصلاً (فشل صامت).
  if (!kIsWeb && Platform.isAndroid) {
    unawaited(DndService.setActive(false));
  }

  // حاوية providers نبنيها يدوياً (بدل ProviderScope العادي) لأن
  // `AudioService.init` يحتاج القارئ الصوتي (`quranAudioHandlerProvider`)
  // جاهزاً *قبل* `runApp` — راجع توثيق audio_service. الودجتات تصل لنفس
  // الحاوية عبر `UncontrolledProviderScope` بالأسفل.
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userRepositoryProvider.overrideWithValue(userRepo),
    ],
  );

  // سجل الإشعارات (بند ٤-١): خدمة الجدولة ورسائل FCM تكتبان السجل مباشرة
  // بـSharedPreferences (قد تكونان بلا واجهة/سياق Riverpod)، فهذا الخطّاف
  // يُبطل مزوّد السجل فتنعكس الكتابات على واجهة السجل ونقطة غير المقروء فوراً.
  NotificationHistoryStore.onChanged = () =>
      container.read(notificationHistoryProvider.notifier).refresh();

  // audio_service لا يدعم Windows/Linux إطلاقاً — تفعيله هون فقط بأندرويد
  // وiOS ليتحكّم بالتلاوة من إشعار النظام/شاشة القفل. بباقي المنصّات
  // (وضع التطوير المكتبي الليلة) المشغّل يشتغل عادي بلا إشعار نظام —
  // التحكّم من داخل التطبيق فقط عبر QuranAudioBar.
  //
  // ⚠️ **لا ننتظر (`await`) نتيجة `AudioService.init` قبل `runApp`** —
  // جُرِّب هذا على جهاز أندرويد حقيقي (Honor/Android 15) وعلّق التطبيق
  // إلى الأبد قبل أول رسم (ANR: "Input dispatching timed out ...
  // DRAW_PENDING")، لأن `init` لم يكتمل أبداً على ذاك الجهاز. المشغّل
  // الفعلي (`quranAudioControllerProvider` + just_audio بالأسفل) لا
  // يعتمد على نجاح هذا الاستدعاء إطلاقاً — `QuranAudioHandler` مجرّد
  // مترجم لأوامر الإشعار لنفس المشغّل، فتشغيله بالخلفية بلا حظر يبقي
  // الواجهة تشتغل دائماً حتى لو تعطّل/تأخّر إعداد الإشعار نفسه فقط.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    unawaited(_initAudioServiceInBackground(container));
  }

  // إشعارات الأذان — نفس فلسفة `AudioService.init` أعلاه: تُشغَّل بالخلفية
  // بلا حظر `runApp`. مقصورة على أندرويد/iOS فقط (نفس قيد `audio_service`
  // أعلاه) — `flutter_local_notifications` يحتاج `WindowsInitializationSettings`
  // صريحة (appUserModelId/guid) على ويندوز، غير معدّة هون لأن ويندوز بيئة
  // تطوير مكتبي فقط لا هدف نشر فعلي؛ تُرك التفعيل هناك خارج النطاق بدل
  // إعداد جزئي مضلِّل. جُرِّب فعلياً على ويندوز الليلة (`flutter run -d
  // windows`) وتأكّدنا أن غيابه هون لا يرمي استثناء غير مُمسَك — راجع أيضاً
  // `_toggleNotifications` بـ`prayer_screen.dart` لنفس الحماية عند التبديل اليدوي.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    // نؤجّل جدولة الإشعارات الثقيلة إلى ما بعد أول إطار حتى لا تتزاحم مع
    // رسم البداية ولا تُستدعى قبل ربط الـActivity بالكامل.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 900)).then(
          (_) => _initAdhanNotificationsInBackground(container),
        ),
      );
    });
  }

  // Firebase — يُستخدم للمصادقة، مجموعات الصحبة (Firestore)، والمزامنة السحابية،
  // مع Crashlytics وApp Check. `google-services.json` معدّ لـAndroid حالياً،
  // لذا يُهيَّأ بالخلفية بلا حظر `runApp`.
  if (!kIsWeb && Platform.isAndroid) {
    unawaited(_initFirebaseInBackground());
  }

  // رابط دعوة مباشر لمجموعات الصحبة (`humam://join/<code>`) — بالخلفية
  // بنفس فلسفة بقية التهيئات أعلاه، مقصورة على أندرويد/iOS (`app_links`
  // بلا دعم ويندوز فعلي). راجع `deep_link_service.dart`.
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    unawaited(DeepLinkService.instance.init(rootNavigatorKey));
  }

  // صمام أمان الأخطاء المرئية (Visual Error Boundary) — يمنع ظهور الشاشة
  // الرمادية في وضع الإصدار عند حدوث أي استثناء عارض أثناء بناء أي ودجت.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    debugPrint('ErrorWidget caught: ${details.exceptionAsString()}\n${details.stack}');
    return Material(
      color: Colors.transparent,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline_rounded, color: AppColors.gold, size: 36),
              const SizedBox(height: 8),
              const Text(
                'تعذّر عرض هذا العنصر مؤقتاً',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'IBMPlexSansArabic',
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                kDebugMode
                    ? details.exceptionAsString()
                    : details.exception.runtimeType.toString(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  };

  runApp(
    UncontrolledProviderScope(container: container, child: const HumamApp()),
  );
}

/// شاشة إقلاع بديلة تظهر فقط لو فشل `UserRepository.preload()` نهائياً بعد
/// محاولتين (بند ٦-٥). سابقاً كان الفشل يُبتلَع بـ`debugPrint` فيُفتح
/// التطبيق بشاشات فارغة/بيانات مفقودة بلا أي تفسير للمستخدم. زر إعادة
/// المحاولة يحاول مجدداً، وعند النجاح يُكمل الإقلاع الطبيعي عبر [_startApp].
class _StartupFailureApp extends StatefulWidget {
  const _StartupFailureApp({required this.prefs, required this.repo});
  final SharedPreferences prefs;
  final UserRepository repo;

  @override
  State<_StartupFailureApp> createState() => _StartupFailureAppState();
}

class _StartupFailureAppState extends State<_StartupFailureApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await widget.repo.preload();
      _startApp(widget.prefs, widget.repo);
    } catch (e) {
      debugPrint(
        'تحذير حرج: فشل التحميل المسبق لبيانات المستخدم (إعادة محاولة): $e',
      );
      if (!mounted) return;
      setState(() => _retrying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذّر تحميل بيانات التطبيق مجدداً — أعد المحاولة أو أعد تشغيل التطبيق',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'هُمام',
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.storage_outlined, size: 52, color: scheme.primary),
                const SizedBox(height: 20),
                const Text(
                  'تعذّر تحميل بيانات التطبيق',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text(
                  'قد تكون مساحة التخزين ممتلئة أو ملف بيانات التطبيق تالفاً. '
                  'بياناتك السابقة لم تُمحَ — أعد المحاولة أولاً.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: _retrying ? null : _retry,
                  icon: _retrying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: Text(
                    _retrying ? 'جارٍ إعادة المحاولة…' : 'إعادة المحاولة',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// يشغّل `AudioService.init` بالخلفية بلا حظر `runApp` — راجع الملاحظة
/// أعلى استدعائها بـ`main()`. أي فشل/استثناء هون يعطّل الإشعار فقط، لا
/// يوقف التطبيق ولا التشغيل داخل التطبيق نفسه.
Future<void> _initAudioServiceInBackground(ProviderContainer container) async {
  try {
    await AudioService.init(
      builder: () => container.read(quranAudioHandlerProvider),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.humam.app.audio',
        // كان اسمها "تلاوة القرآن" حصراً؛ عُمِّم الاسم بعد أن أصبح نفس
        // الإشعار يخدم دروس العلماء أيضاً (راجع `attachExternalSession`
        // بـ`quran_audio_handler.dart`) — الاسم هنا تصنيف قناة الإشعار
        // بإعدادات أندرويد فقط، لا يظهر بمحتوى الإشعار نفسه (العنوان/الفنان
        // يُؤخذان من `MediaItem` الفعلي بكل حالة).
        androidNotificationChannelName: 'تشغيل الصوت',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
        androidNotificationIcon: 'mipmap/ic_launcher',
      ),
    );
  } catch (e) {
    debugPrint('AudioService.init فشل/تعذّر — التشغيل من داخل التطبيق فقط: $e');
  }
}

/// يهيّئ إشعارات الأذان ويطلب أذوناتها ويجدول القادم منها بالخلفية —
/// راجع تحذيرات `AdhanNotificationService` (لا صوت أذان مخصَّص بعد، غير
/// مُختبرة بجهاز فعلي). فشل أي خطوة هون لا يوقف التطبيق، فقط الإشعارات
/// تتأخر لإعادة جدولة لاحقة (عند فتح شاشة الصلاة أو تغيير الموقع).
Future<void> _initAdhanNotificationsInBackground(
  ProviderContainer container,
) async {
  try {
    await AdhanNotificationService.instance.initialize();

    // لا نطلب أي إذن نظام تلقائياً عند كل إقلاع (بند ٢-٥) — الطلب حصراً
    // من إجراء مستخدم صريح (شاشة الأذونات/شاشة الصلاة). هنا نجدول فقط،
    // ونستخدم موقعاً محفوظاً، أو نقرأ موقعاً سريعاً إن كان إذن الموقع
    // ممنوحاً مسبقاً بالفعل.
    final loc = container.read(locationPrefsProvider);
    final prefs = container.read(sharedPreferencesProvider);
    final updatedLocation = await autoRefreshLocationIfMoved(
      location: loc,
      notifPrefs: container.read(adhanNotificationPrefsProvider),
      userPrefs: container.read(userPrefsProvider),
      sharedPreferences: prefs,
      force: true,
      onLocationUpdated: () {
        container.read(locationVersionProvider.notifier).bump();
      },
    );

    if (loc.hasLocation && !updatedLocation) {
      await rescheduleAdhanNotificationsFromPrefs(
        location: loc,
        notifPrefs: container.read(adhanNotificationPrefsProvider),
        userPrefs: container.read(userPrefsProvider),
      );
    }
  } catch (e) {
    debugPrint('تهيئة إشعارات الأذان والموقع فشلت/تعذّرت: $e');
  }

  // تذكيرَا قيام الليل/الحفظ: جدولتهما الدوّارة (راجع توثيق
  // `AdhanNotificationService.scheduleQiyamReminder`) تغطّي ٣٠ يوماً فقط
  // (خلافاً للتكرار الأزلي القديم) لتقدر تُنوِّع المحتوى يومياً — فتُعاد
  // تعبئتهما هون بكل إقلاع تطبيق (لا فقط عند تبديل المستخدم للإعداد يدوياً
  // بشاشتَي `qiyam_screen.dart`/`hifz_screen.dart`)، وإلا يتوقّفان صامتَين
  // بعد ٣٠ يوماً بلا تنبيه للمستخدم.
  try {
    final userPrefs = container.read(userPrefsProvider);
    final hifzPrefs = container.read(hifzPrefsProvider);
    final hadithRepo = container.read(hadithRepositoryProvider);
    final svc = AdhanNotificationService.instance;

    // كل الفروع أسفل تحترم "التكرار" المخصَّص (راجع `reminders_screen.dart`،
    // `pickRepeatIntervalMinutes`) — لو مفعَّل، الجدولة الدوّارة القديمة
    // (المحتوى المتجدّد يومياً) تُستبدَل بـ`scheduleRepeatingReminder`
    // (نافذة يومين/أول يوم أسبوع مطابق فقط)، فتحتاج نفس إعادة التعبئة
    // بكل إقلاع تطبيق وإلا تتوقّف صامتة.
    if (userPrefs.qiyamEnabled && userPrefs.qiyamHour != null) {
      final messages = await qiyamReminderMessages(hadithRepo);
      final interval = userPrefs.reminderIntervalMinutesFor(
        UserCategories.qiyam,
      );
      if (interval != null) {
        await svc.cancelQiyamReminder();
        await svc.scheduleRepeatingReminder(
          category: UserCategories.qiyam,
          body: messages[DateTime.now().day % messages.length],
          startHour: userPrefs.qiyamHour!,
          startMinute: userPrefs.qiyamMinute,
          intervalMinutes: interval,
        );
      } else {
        await svc.cancelRepeatingReminder(UserCategories.qiyam);
        await svc.scheduleQiyamReminder(
          hour: userPrefs.qiyamHour!,
          minute: userPrefs.qiyamMinute,
          messages: messages,
        );
      }
    }
    // لو راجع المستخدم آية حفظ واحدة على الأقل اليوم، لا نعيد جدولة تذكير
    // الحفظ من الأساس بهذا الإقلاع — نفس فكرة تفادي `readToday` بتذكير
    // الورد اليومي (راجع توثيق `syncHifzReminder`).
    if (hifzPrefs.reminderEnabled &&
        hifzPrefs.reminderHour != null &&
        !await hifzPrefs.reviewedToday()) {
      final messages = await hifzReminderMessages(hadithRepo);
      final interval = userPrefs.reminderIntervalMinutesFor(
        UserCategories.hifz,
      );
      if (interval != null) {
        await svc.cancelHifzReminder();
        await svc.scheduleRepeatingReminder(
          category: UserCategories.hifz,
          body: messages[DateTime.now().day % messages.length],
          startHour: hifzPrefs.reminderHour!,
          startMinute: hifzPrefs.reminderMinute,
          intervalMinutes: interval,
        );
      } else {
        await svc.cancelRepeatingReminder(UserCategories.hifz);
        await svc.scheduleHifzReminder(
          hour: hifzPrefs.reminderHour!,
          minute: hifzPrefs.reminderMinute,
          messages: messages,
        );
      }
    }
    if (userPrefs.hourlyDhikrEnabled) {
      await svc.rescheduleHourlyDhikr(
        isEnabled: true,
        startHour: userPrefs.hourlyDhikrStartHour,
        endHour: userPrefs.hourlyDhikrEndHour,
        // الدقائق هي المصدر — تمرير `intervalHours` وحده كان يمحو مستويي
        // «متوسط/مكثف» (٣٠/١٥ دقيقة) عند كل إقلاع لأن الساعات تُقرَّب لـ١.
        intervalMinutes: userPrefs.hourlyDhikrIntervalMinutes,
      );
    }

    // تنبيهات السنن وصيام التطوع
    final notifPrefs = container.read(adhanNotificationPrefsProvider);
    if (notifPrefs.sunnahKahfEnabled) {
      // الساعة المخصَّصة من المستخدم (راجع `reminders_screen.dart`،
      // `_kSunnahKahfHourKey`) — لا الافتراضي الثابت، وإلا كانت تُستبدَل
      // بـ٩:٠٠ص في كل إعادة تشغيل للتطبيق.
      final kahfHour = userPrefs.reminderHourFor('sunnah_kahf_hour') ?? 9;
      final kahfMinute = userPrefs.reminderMinuteFor('sunnah_kahf_hour');
      final kahfInterval = userPrefs.reminderIntervalMinutesFor('sunnah_kahf');
      if (kahfInterval != null) {
        await svc.scheduleFridayKahfReminder(enabled: false);
        await svc.scheduleRepeatingReminder(
          category: 'sunnah_kahf',
          body: 'نورٌ ما بين الجمعتين — لا تنسَ قراءة سورة الكهف اليوم',
          startHour: kahfHour,
          startMinute: kahfMinute,
          intervalMinutes: kahfInterval,
          onlyWeekday: DateTime.friday,
        );
      } else {
        await svc.cancelRepeatingReminder('sunnah_kahf');
        await svc.scheduleFridayKahfReminder(
          enabled: true,
          hour: kahfHour,
          minute: kahfMinute,
        );
      }
    }
    if (notifPrefs.sunnahSalawatEnabled) {
      final fridayHour =
          userPrefs.reminderHourFor('sunnah_salawat_friday_hour') ?? 10;
      final fridayMinute = userPrefs.reminderMinuteFor(
        'sunnah_salawat_friday_hour',
      );
      final eveHour =
          userPrefs.reminderHourFor('sunnah_salawat_eve_hour') ?? 20;
      final eveMinute = userPrefs.reminderMinuteFor('sunnah_salawat_eve_hour');
      final fridayInterval = userPrefs.reminderIntervalMinutesFor(
        'sunnah_salawat_friday',
      );
      final eveInterval = userPrefs.reminderIntervalMinutesFor(
        'sunnah_salawat_eve',
      );
      await svc.scheduleFridaySalawatReminder(
        enabled: true,
        fridayHour: fridayHour,
        fridayMinute: fridayMinute,
        eveHour: eveHour,
        eveMinute: eveMinute,
        scheduleEve: eveInterval == null,
        scheduleFriday: fridayInterval == null,
      );
      if (eveInterval != null) {
        await svc.scheduleRepeatingReminder(
          category: 'sunnah_salawat_eve',
          body:
              'إن من أفضل أيامكم يوم الجمعة، فأكثروا عليّ من الصلاة فيه فإن صلاتكم معروضة عليّ',
          startHour: eveHour,
          startMinute: eveMinute,
          intervalMinutes: eveInterval,
          onlyWeekday: DateTime.thursday,
        );
      } else {
        await svc.cancelRepeatingReminder('sunnah_salawat_eve');
      }
      if (fridayInterval != null) {
        await svc.scheduleRepeatingReminder(
          category: 'sunnah_salawat_friday',
          body:
              'أكثروا من الصلاة والسلام على نبينا محمد ﷺ في هذا اليوم المبارك',
          startHour: fridayHour,
          startMinute: fridayMinute,
          intervalMinutes: fridayInterval,
          onlyWeekday: DateTime.friday,
        );
      } else {
        await svc.cancelRepeatingReminder('sunnah_salawat_friday');
      }
    }
    if (notifPrefs.sunnahFastingEnabled && !userPrefs.excusedModeEnabled) {
      final fHour = userPrefs.reminderHourFor('sunnah_fasting_hour') ?? 20;
      final fMin = userPrefs.reminderMinuteFor('sunnah_fasting_hour');
      await AdhanNotificationService.instance.scheduleFastingReminders(
        enabled: true,
        hour: fHour,
        minute: fMin,
      );
    } else if (userPrefs.excusedModeEnabled) {
      await AdhanNotificationService.instance.scheduleFastingReminders(enabled: false);
    }
    if (notifPrefs.sunnahWhiteDaysEnabled && !userPrefs.excusedModeEnabled) {
      final wHour = userPrefs.reminderHourFor('sunnah_white_days_hour') ?? 20;
      final wMin = userPrefs.reminderMinuteFor('sunnah_white_days_hour');
      await AdhanNotificationService.instance.scheduleWhiteDaysReminder(
        enabled: true,
        hour: wHour,
        minute: wMin,
      );
    } else if (userPrefs.excusedModeEnabled) {
      await AdhanNotificationService.instance.scheduleWhiteDaysReminder(enabled: false);
    }
  } catch (e) {
    debugPrint('إعادة جدولة تذكيرات قيام الليل/الحفظ/السنن/الصيام فشلت: $e');
  }

  // الملخّص المسائي: مثل تذكيرَي القيام/الحفظ أعلاه، محتواه (لا وقته فقط)
  // يحتاج إعادة تعبئة بكل إقلاع — راجع توثيق `scheduleEveningSummary` لسبب
  // هذا القيد تحديداً (محتوى "حيّ" بلا حزمة مهام خلفية جديدة).
  try {
    final userPrefs = container.read(userPrefsProvider);
    const category = 'evening_summary';
    final hour = userPrefs.reminderHourFor(category);
    if (userPrefs.reminderEnabledFor(category) && hour != null) {
      final body = await buildEveningSummaryBodyFor(userPrefs);
      await AdhanNotificationService.instance.scheduleEveningSummary(
        hour: hour,
        minute: userPrefs.reminderMinuteFor(category),
        body: body,
      );
    }
  } catch (e) {
    debugPrint('إعادة جدولة الملخّص المسائي فشلت: $e');
  }

  // ملخّص الأسبوع: نفس فكرة الملخّص المسائي أعلاه بالضبط (محتوى حيّ يحتاج
  // إعادة تعبئة بكل إقلاع) لكن على مستوى الأسبوع — راجع توثيق
  // `scheduleWeeklySummary`/`buildWeeklySummaryBodyFor`.
  try {
    final userPrefs = container.read(userPrefsProvider);
    const category = 'weekly_summary';
    final hour = userPrefs.reminderHourFor(category);
    if (userPrefs.reminderEnabledFor(category) && hour != null) {
      final khatmaPrefs = container.read(khatmaPrefsProvider);
      final body = await buildWeeklySummaryBodyFor(userPrefs, khatmaPrefs);
      await AdhanNotificationService.instance.scheduleWeeklySummary(
        hour: hour,
        minute: userPrefs.reminderMinuteFor(category),
        body: body,
      );
    }
  } catch (e) {
    debugPrint('إعادة جدولة ملخّص الأسبوع فشلت: $e');
  }

  // تذكير "الورد اليومي" الذكي — يُلغى تلقائياً لو المستخدم قرأ اليوم
  // فعلاً (بدل تذكير أعمى يتكرر بلا وعي بالإنجاز)، راجع توثيق
  // `syncDailyWirdReminder` الكامل.
  await syncDailyWirdReminder(container.read(userPrefsProvider));

  // تذكير ذكي بالورد/النشاط الفائت (ورد يومي، حفظ، أذكار الصباح/المساء/
  // النوم) — اقتراح تخفيف الخطة بدل تكرار نفس التذكير عند تفويت يومين
  // متتاليين فأكثر، راجع توثيق `syncMissedActivityReminders` الكامل.
  await syncMissedActivityReminders(container.read(userPrefsProvider));
}

/// يهيّئ اتصال Firebase بالخلفية — راجع الملاحظة أعلى استدعائها بـ`main()`.
/// أي فشل (لا إنترنت وقت الإقلاع، إعداد ناقص) لا يوقف التطبيق ولا أي ميزة
/// موجودة فعلياً (لا شيء يعتمد على Firebase حالياً).
Future<void> _initFirebaseInBackground() async {
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase.initializeApp فشل/تعذّر: $e');
    return; // بلا Firebase مهيَّأ، Crashlytics لن يشتغل — لا داعي للمحاولة.
  }

  // Crashlytics: تسجيل الاستثناءات غير المُمسَكة عن بعد فقط — لا يستبدل أي
  // `try/catch` موجود (كل التقاط هنا أعلى بالملف يبقى كما هو، يطبع تحذيراً
  // محلياً ويكمل التطبيق عادي). فشل تفعيل Crashlytics نفسه لا يوقف التطبيق،
  // بنفس فلسفة بقية التهيئات بالخلفية هون.
  try {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
      !kDebugMode,
    );
    if (!kDebugMode) {
      FlutterError.onError = (details) {
        if (_isBenignFirestoreTransactionCancel(details.exception)) {
          FirebaseCrashlytics.instance.recordFlutterError(
            details,
            fatal: false,
          );
          return;
        }
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        final isBenign = _isBenignFirestoreTransactionCancel(error);
        FirebaseCrashlytics.instance.recordError(
          error,
          stack,
          fatal: !isBenign,
        );
        return true;
      };
    }
  } catch (e) {
    debugPrint('تفعيل Crashlytics فشل/تعذّر: $e');
  }

  // App Check (Play Integrity): طبقة تحقّق أن الطلبات (Firestore/Auth) قادمة
  // من تطبيقنا الأصلي غير المُعدَّل — تحمي من الاستدعاء المباشر لـAPI
  // بمعرّف مجهول (راجع ثغرة تعداد المجموعات بالتقارير). **آمنة للتفعيل بلا
  // إعداد بالكونسول**: ما دام "التنفيذ" (Enforcement) مطفأً بالـConsole لا
  // يُحجب أي طلب، وبمجرد تسجيل التطبيق بالتسجيل تتولّد الرموز تلقائياً. لو
  // فشلت (بلا تسجيل بالكونسول) نُسجّل تحذيراً ونكمل — لا نُسقط التطبيق.
  // بالتصحيح نستخدم مزوّد `debug` (مفتاح تسجيل تشخيصي) لأن Play Integrity
  // لا يعمل على نسخة تصحيح غير موقّعة.
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
      providerApple: const AppleDeviceCheckProvider(),
    );
  } catch (e) {
    debugPrint('تفعيل App Check فشل/تعذّر: $e');
  }

  // إشعارات Push (FCM) — بنية تحتية فقط؛ لا خادم يرسل بعد (راجع توثيق
  // `PushNotificationService`). مقصورة على أندرويد لأن Firebase مهيَّأ
  // لأندرويد فقط حالياً (لا `GoogleService-Info.plist` لـiOS). فشلها لا
  // يوقف التطبيق ولا الإشعارات المحلية أبداً.
  if (Platform.isAndroid) {
    try {
      await PushNotificationService.instance.init();
    } catch (e) {
      debugPrint('تهيئة FCM فشلت/تعذّرت: $e');
    }
  }
}

/// جذر تطبيق هُمَام. عربية فقط، بلا استثناء — لا تُضف `supportedLocales`
/// أخرى ولا بنية ترجمة. `flutter_localizations` هنا لتفعيل عناصر Material
/// الأصلية (منتقي التاريخ، شريط التمرير...) بالعربية فقط، وليست بذرة تعدد لغات.
class HumamApp extends ConsumerWidget {
  const HumamApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final isAmoled = ref.watch(amoledDarkModeProvider);
    final textScale = ref.watch(appTextScaleProvider);
    ref.watch(numeralStyleProvider);
    ref.watch(accentColorVersionProvider);
    final accent = appAccentColorById(
      ref.read(userPrefsProvider).accentColorId,
    );
    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: 'هُمَام',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(accent: accent),
      darkTheme: AppTheme.dark(accent: accent, isAmoled: isAmoled),
      themeMode: themeMode,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale.scale)),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const SplashScreen(),
      // الروابط العميقة تُعالَج عبر DeepLinkService + app_links؛ إذا دفعها
      // النظام أيضاً كمسار غير معروف عبر didPushRouteInformation نتفادى
      // انهيار _WidgetsAppState._onUnknownRoute بإغلاق المسار الفارغ أو
      // العودة للشاشة الابتدائية عند الإقلاع البارد.
      onUnknownRoute: (settings) => PageRouteBuilder<void>(
        settings: settings,
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (ctx, _, _) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!ctx.mounted) return;
            final nav = Navigator.of(ctx);
            if (nav.canPop()) {
              nav.pop();
            } else {
              nav.pushReplacement(
                MaterialPageRoute<void>(builder: (_) => const SplashScreen()),
              );
            }
          });
          return const SizedBox.shrink();
        },
      ),
    );
  }
}

/// سباق معروف في `cloud_firestore`: إلغاء قناة `EventChannel` لـ transaction
/// بعدما تكون القناة الـ native أُغلقت بالفعل. لا يُسقط التطبيق فعلياً لذا
/// يُسجَّل كخطأ غير حرج بدل انهيار قاتل.
bool _isBenignFirestoreTransactionCancel(Object error) {
  if (error is MissingPluginException) {
    final msg = error.message ?? '';
    return msg.contains('plugins.flutter.io/firebase_firestore/transaction/') &&
        msg.contains('cancel');
  }
  return false;
}

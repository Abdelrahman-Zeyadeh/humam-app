import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/audio_prefs.dart';
import '../../core/data/user/hifz_prefs.dart';
import '../../core/data/user/khatma_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_providers.dart';
import '../groups/providers/groups_providers.dart' show myGroupIdsProvider;
import '../groups/services/groups_service.dart';

/// حد أقصى احترازي لحجم صورة الملف الشخصي قبل التحويل لـ Base64 وتخزينها
/// داخل مستند Firestore نفسه (بلا Firebase Storage) — مستند Firestore محدود
/// بـ١ ميجابايت، وBase64 يضيف ~٣٣٪ فوق حجم الملف الأصلي.
const int _kMaxAvatarBytesForSync = 700 * 1024;

/// معرّف عميل الويب (`client_type: 3` بـ`android/app/google-services.json`)
/// — لازم لـ`GoogleSignIn.initialize(serverClientId:)` عشان يرجّع `idToken`
/// صالحاً لـ`GoogleAuthProvider.credential`. **هذا ليس سرّاً** (نفس القيمة
/// موجودة أصلاً بملف `google-services.json` المضمَّن بالتطبيق، يقدر أي حد
/// يستخرجها من الـAPK) — لا داعي لإخفائها أو نقلها لمتغيّر بيئة.
const String _kGoogleSignInServerClientId =
    '312827165247-scjdv0abrf8lr8739llt5c7lrc2js5ij.apps.googleusercontent.com';

const _kSyncCheckpointPrefKey = 'cloud_sync_checkpoint_at';

/// مفاتيح الصلوات الخمس كما تستخدمها `UserRepository` (راجع `prefs_migration`).
const List<String> _kPrayerKeys = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

/// **هل يجب سحب نسخة السحابة بدل رفع النسخة المحلية الآن؟** دالة نقيّة
/// (بلا آثار جانبية) — تحمل منطق "last-write-wins" الفعلي لـ[CloudSyncController.
/// syncNow] بمعزل تام عن Firestore الحقيقي، فتُختبَر مباشرة بلا حاجة
/// Firestore Mock. **مستوى المقارنة: الحساب كاملاً، لا حقل بحقل** — قرار
/// متعمَّد (بديل عن نظام CRDT/تعارض حقيقي لكل حقل، يحتاج عمود "آخر تعديل"
/// على كل جدول قابل للمزامنة، تعقيد غير مبرَّر لميزة اختيارية بالكامل
/// راجع توثيق `syncNow`): [remoteLastSyncedAt] وقت آخر كتابة **لأي** جهاز
/// على المستند السحابي، [localSyncCheckpoint] آخر لحظة زامن فيها **هذا**
/// الجهاز تحديداً (نجاحاً، دفعاً أو سحباً) — مخزَّن محلياً بـ
/// `SharedPreferences`. السحابة أحدث ⇐ اسحب؛ وإلا (أو لا بيانات سحابية
/// بعد) ⇐ ارفع نسخة هذا الجهاز.
bool shouldPullInsteadOfPush({
  required DateTime? remoteLastSyncedAt,
  required DateTime? localSyncCheckpoint,
}) {
  if (remoteLastSyncedAt == null) return false;
  if (localSyncCheckpoint == null) return true;
  return remoteLastSyncedAt.isAfter(localSyncCheckpoint);
}

enum CloudSyncStatus { idle, syncing, success, error }

class CloudSyncState {
  const CloudSyncState({
    this.user,
    this.status = CloudSyncStatus.idle,
    this.lastSyncedAt,
    this.errorMessage,
  });

  final User? user;
  final CloudSyncStatus status;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  bool get isSignedIn => user != null && !user!.isAnonymous;

  CloudSyncState copyWith({
    User? user,
    CloudSyncStatus? status,
    DateTime? lastSyncedAt,
    String? errorMessage,
  }) {
    return CloudSyncState(
      user: user ?? this.user,
      status: status ?? this.status,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: errorMessage,
    );
  }
}

class CloudSyncController extends Notifier<CloudSyncState> {
  FirebaseAuth? get _auth {
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  FirebaseFirestore? get _firestore {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  @override
  CloudSyncState build() {
    ref.onDispose(() => _debounce?.cancel());
    final auth = _auth;
    if (auth != null) {
      auth.authStateChanges().listen((user) {
        state = state.copyWith(user: user);
      });
      return CloudSyncState(user: auth.currentUser);
    }
    return const CloudSyncState();
  }

  bool _googleSignInInitialized = false;

  /// تسجيل الدخول باستخدام حساب Google — **باج حقيقي مُصلَح**: كان يستخدم
  /// `FirebaseAuth.signInWithProvider(GoogleAuthProvider())` (تدفّق ويب
  /// كامل عبر صفحة `*.firebaseapp.com/__/auth/handler` حتى على أندرويد)،
  /// اكتُشف فشله فعلياً على جهاز حقيقي: "Unable to process request due to
  /// missing initial state... storage-partitioned browser environment" —
  /// خطأ معروف لهالتدفّق تحديداً بمتصفحات أندرويد الحديثة (تقسيم تخزين
  /// الجلسة بين نافذة إعادة التوجيه والصفحة الأصلية). **الحل الرسمي
  /// لأندرويد حسب توثيق Firebase نفسه**: حزمة `google_sign_in` (موجودة
  /// أصلاً بـ`pubspec.yaml` كاعتماد بلا استخدام فعلي قبل هذا الإصلاح) عبر
  /// `authenticate()` الأصلية، ثم `signInWithCredential` بدل `signInWithProvider`.
  Future<bool> signInWithGoogle() async {
    final auth = _auth;
    if (auth == null) {
      state = state.copyWith(errorMessage: 'خدمة تسجيل الدخول غير متوفرة');
      return false;
    }

    try {
      state = state.copyWith(
        status: CloudSyncStatus.syncing,
        errorMessage: null,
      );

      final googleSignIn = GoogleSignIn.instance;
      if (!_googleSignInInitialized) {
        await googleSignIn
            .initialize(serverClientId: _kGoogleSignInServerClientId)
            .timeout(const Duration(seconds: 15));
        _googleSignInInitialized = true;
      }
      if (!googleSignIn.supportsAuthenticate()) {
        state = state.copyWith(
          status: CloudSyncStatus.error,
          errorMessage:
              'تسجيل الدخول عبر Google غير مدعوم على هذا الجهاز. استخدم البريد الإلكتروني وكلمة المرور.',
        );
        return false;
      }
      final googleUser = await googleSignIn.authenticate().timeout(
        const Duration(seconds: 35),
      );
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('تعذّر الحصول على رمز مصادقة Google صالح');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);

      // ربط الحساب المجهول بحساب Google (بنفس منطق `registerWithEmail`) كي
      // لا تضيع بيانات المجموعات المرتبطة بالمعرّف المجهول.
      final current = auth.currentUser;
      UserCredential cred;
      if (current != null && current.isAnonymous) {
        try {
          cred = await current
              .linkWithCredential(credential)
              .timeout(const Duration(seconds: 20));
        } on FirebaseAuthException catch (e) {
          if (e.code == 'credential-already-in-use' ||
              e.code == 'email-already-in-use') {
            cred = await auth
                .signInWithCredential(credential)
                .timeout(const Duration(seconds: 20));
          } else {
            rethrow;
          }
        }
      } else {
        cred = await auth
            .signInWithCredential(credential)
            .timeout(const Duration(seconds: 20));
      }
      if (cred.user?.displayName != null &&
          cred.user!.displayName!.isNotEmpty) {
        await ref.read(userPrefsProvider).setUserName(cred.user!.displayName!);
      }
      state = state.copyWith(user: cred.user, status: CloudSyncStatus.idle);
      await pullFromCloud().timeout(
        const Duration(seconds: 15),
        onTimeout: () => false,
      );
      return true;
    } on TimeoutException {
      state = state.copyWith(
        status: CloudSyncStatus.error,
        errorMessage:
            'انتهت مهلة الاتصال بخدمات Google. تأكد من اتصالك بالإنترنت أو حدّث خدمات Google Play وحاول مجدداً.',
      );
      return false;
    } catch (e) {
      debugPrint('Google Sign-In error: $e');
      final isCancel =
          e is GoogleSignInException &&
          e.code == GoogleSignInExceptionCode.canceled;
      final errStr = e.toString().toLowerCase();
      final String friendly;
      if (isCancel) {
        friendly = 'تم إلغاء نافذة اختيار حساب Google.';
      } else if (e is GoogleSignInException &&
          (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
              e.code == GoogleSignInExceptionCode.providerConfigurationError)) {
        friendly =
            'إعدادات Google/Firebase غير مكتملة لهذا الإصدار (تأكد من SHA-1 في Firebase).';
      } else if (errStr.contains('10') || errStr.contains('developer_error')) {
        friendly =
            'فشل التحقق من توقيع التطبيق (SHA-1) في Firebase. تأكد من تطابق البصمة ثم أعد المحاولة.';
      } else if (errStr.contains('network') || errStr.contains('socket')) {
        friendly =
            'تعذّر الاتصال بخوادم Google. تحقق من اتصال الإنترنت وحاول مجدداً.';
      } else {
        friendly =
            'تعذّر تسجيل الدخول بحساب Google. تأكد من تحديث خدمات Google Play أو جرّب البريد الإلكتروني.';
      }
      state = state.copyWith(
        status: isCancel ? CloudSyncStatus.idle : CloudSyncStatus.error,
        errorMessage: friendly,
      );
      return false;
    }
  }

  /// تسجيل الدخول بالبريد الإلكتروني وكلمة المرور
  Future<bool> signInWithEmail(String email, String password) async {
    final auth = _auth;
    if (auth == null) {
      state = state.copyWith(errorMessage: 'خدمة تسجيل الدخول غير متوفرة');
      return false;
    }

    try {
      state = state.copyWith(status: CloudSyncStatus.syncing);
      final cred = await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      state = state.copyWith(user: cred.user, status: CloudSyncStatus.idle);
      // تنزيل بيانات الحساب (بما فيها الصورة الشخصية) من السحابة فور الدخول —
      // لا نرفع الحالة المحلية فوق السحابية هون، لأنها قد تكون فارغة على هذا
      // الجهاز تحديداً (أول تسجيل دخول من جهاز جديد).
      await pullFromCloud();
      return true;
    } on FirebaseAuthException catch (e) {
      String msg = 'تعذّر تسجيل الدخول';
      if (e.code == 'user-not-found') {
        msg = 'البريد الإلكتروني غير مسجل، يرجى إنشاء حساب جديد';
      } else if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        msg = 'كلمة المرور غير صحيحة';
      } else if (e.code == 'invalid-email') {
        msg = 'صيغة البريد الإلكتروني غير صحيحة';
      }
      state = state.copyWith(status: CloudSyncStatus.error, errorMessage: msg);
      return false;
    } catch (e) {
      state = state.copyWith(status: CloudSyncStatus.error, errorMessage: '$e');
      return false;
    }
  }

  /// إنشاء حساب جديد بالبريد الإلكتروني
  Future<bool> registerWithEmail(
    String email,
    String password,
    String displayName,
  ) async {
    final auth = _auth;
    if (auth == null) {
      state = state.copyWith(errorMessage: 'خدمة التسجيل غير متوفرة');
      return false;
    }

    try {
      state = state.copyWith(status: CloudSyncStatus.syncing);
      // **ربط الحساب المجهول**: التطبيق يسجّل دخولاً مجهولاً (بلا واجهة)
      // لحفظ عضويات المجموعات. لو أنشأ المستخدم حساباً الآن بـ
      // `createUserWithEmailAndPassword` وحده، يستبدل Firebase الجلسة بحساب
      // جديد بمعرّف مختلف → تضيع كل بياناته المرتبطة بالمعرّف المجهول
      // (المجموعات). الحل الرسمي: `linkWithCredential` على الحساب المجهول
      // فيحافظ على نفس `uid`. لو الإيميل مرتبط بحساب آخر (نفس البريد
      // مسجَّل سابقاً)، نرجع لتسجيل الدخول العادي تكافؤاً مع السلوك القديم.
      final current = auth.currentUser;
      UserCredential cred;
      if (current != null && current.isAnonymous) {
        try {
          cred = await current.linkWithCredential(
            EmailAuthProvider.credential(
              email: email.trim(),
              password: password,
            ),
          );
        } on FirebaseAuthException catch (e) {
          if (e.code == 'credential-already-in-use' ||
              e.code == 'email-already-in-use') {
            cred = await auth.signInWithEmailAndPassword(
              email: email.trim(),
              password: password,
            );
          } else {
            rethrow;
          }
        }
      } else {
        cred = await auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
      }
      if (displayName.trim().isNotEmpty) {
        await cred.user?.updateDisplayName(displayName.trim());
        // لازم نخزّنه محلياً بـ`userPrefs` أيضاً لا Firebase Auth بس —
        // `syncToCloud` صار يرفع `userPrefs.userName` (المصدر المحلي
        // الحقيقي، نفس مصدر الصورة/التقدم) بدل `user.displayName` الثابت،
        // فبلا هالسطر كان الاسم المكتوب هون يضيع فور أول رفع سحابي.
        await ref.read(userPrefsProvider).setUserName(displayName.trim());
      }
      state = state.copyWith(user: cred.user, status: CloudSyncStatus.idle);
      // حفظ بيانات المستخدم الأولية بالسحابة
      await syncToCloud();
      return true;
    } on FirebaseAuthException catch (e) {
      String msg = 'تعذّر إنشاء الحساب';
      if (e.code == 'email-already-in-use') {
        msg = 'البريد الإلكتروني مسجل مسبقاً، يرجى تسجيل الدخول';
      } else if (e.code == 'weak-password') {
        msg = 'كلمة المرور ضعيفة (يجب أن تتكون من 6 خانات على الأقل)';
      }
      state = state.copyWith(status: CloudSyncStatus.error, errorMessage: msg);
      return false;
    } catch (e) {
      state = state.copyWith(status: CloudSyncStatus.error, errorMessage: '$e');
      return false;
    }
  }

  /// رفع وحفظ نسخة السحابة
  Future<bool> syncToCloud() async {
    final auth = _auth;
    final firestore = _firestore;
    final user = auth?.currentUser;

    if (auth == null || firestore == null || user == null || user.isAnonymous) {
      return false;
    }

    try {
      state = state.copyWith(status: CloudSyncStatus.syncing);
      final userPrefs = ref.read(userPrefsProvider);
      final khatmaPrefs = ref.read(khatmaPrefsProvider);
      final hifzPrefs = ref.read(hifzPrefsProvider);
      final audioPrefs = ref.read(audioPrefsProvider);

      // **بند ٥-٦**: قبل بناء اللقطة ندمج خطط السحابة (إن وُجدت) محلياً —
      // كي لا يمسح رفعُ هذا الجهاز خططاً أضافها جهاز آخر (كان LWW على
      // المصفوفة كاملة)، ولتصل خطط الأجهزة الأخرى لهذا الجهاز فوراً.
      // (سباق نادر بين جهازين يرفعان بنفس اللحظة يبقى آخر-كتابة-تفوز —
      // مزامنة "أفضل جهد" لبيانات خفيفة، لا ضمان معاملات موزّعة.)
      try {
        final existing = await firestore
            .collection('users')
            .doc(user.uid)
            .get();
        final existingData = existing.data();
        final cloudDeletedKhatmaDates = existingData?['deletedKhatmaDates'];
        if (cloudDeletedKhatmaDates is List &&
            cloudDeletedKhatmaDates.isNotEmpty) {
          await userPrefs.applyDeletedKhatmaDatesFromCloud(
            cloudDeletedKhatmaDates.whereType<String>().toList(),
          );
        }
        final cloudKhatmaPlans = existingData?['khatmaPlans'];
        if (cloudKhatmaPlans is List && cloudKhatmaPlans.isNotEmpty) {
          await userPrefs.mergeKhatmaPlansFromCloud([
            for (final p in cloudKhatmaPlans)
              if (p is Map) Map<String, dynamic>.from(p),
          ]);
        }
        final cloudDeletedHifzDates = existingData?['deletedHifzDates'];
        if (cloudDeletedHifzDates is List && cloudDeletedHifzDates.isNotEmpty) {
          await userPrefs.applyDeletedHifzDatesFromCloud(
            cloudDeletedHifzDates.whereType<String>().toList(),
          );
        }
        final cloudHifzPlans = existingData?['hifzPlans'];
        if (cloudHifzPlans is List && cloudHifzPlans.isNotEmpty) {
          await userPrefs.mergeHifzPlansFromCloud([
            for (final p in cloudHifzPlans)
              if (p is Map) Map<String, dynamic>.from(p),
          ]);
        }
      } catch (e) {
        debugPrint('تعذّر دمج خطط السحابة قبل الرفع (نُكمل بالمحلي كما هو): $e');
      }

      final userRepo = ref.read(userRepositoryProvider);
      final sp = await SharedPreferences.getInstance();
      final prayerCutoff = DateTime.now().subtract(const Duration(days: 120));
      final prayerPerfLogs = <String, String>{};
      for (final key in sp.getKeys()) {
        if (!key.startsWith('prayer_perf_')) continue;
        final val = sp.getString(key);
        if (val == null || val.isEmpty) continue;
        // الاحتفاظ بآخر ١٢٠ يوماً فقط لتفادي تضخم مستند Firestore (حد ١ ميجا).
        final parts = key.split('_');
        final datePart = parts.isNotEmpty ? parts.last : '';
        final parsedDate = DateTime.tryParse(datePart);
        if (parsedDate != null && parsedDate.isBefore(prayerCutoff)) continue;
        prayerPerfLogs[key] = val;
      }
      final loggedFasts = sp.getStringList('humam_logged_fasts_v1') ?? const <String>[];
      final qadaaTotal = sp.getInt('qadaa_fasting_total') ?? 0;
      final qadaaDone = sp.getInt('qadaa_fasting_done') ?? 0;

      final payload = <String, dynamic>{
        'lastSyncedAt': FieldValue.serverTimestamp(),
        'email': user.email,
        // كان يُرفَع من `user.displayName` (نسخة Firebase Auth الثابتة وقت
        // التسجيل فقط) بدل `userPrefs.userName` (المخزَّن المحلي الفعلي
        // القابل للتعديل من الإعدادات) — فأي تغيير اسم لاحق محلياً ما كان
        // يوصل السحابة إطلاقاً، بعكس الصورة/التقدم اللي بتقرأ من `userPrefs`
        // دايماً. بلاغ مستخدم حقيقي: "الصورة والتقدم بينحفظ، ليش الاسم لا".
        'displayName': userPrefs.userName,
        'streakDays': userPrefs.streakDays,
        // `streakLastDay` يُرفَع مع العدّاد حتى تُستعاد السلسلة سليمة على
        // جهاز جديد (`readToday` ومنطق "انقطع يوم" يعتمدان على آخر يوم).
        'streakLastDay': userPrefs.streakLastDay,
        'accentColorId': userPrefs.accentColorId,
        'adhanVoiceId': userPrefs.adhanVoiceId,
        'mushafPaletteId': userPrefs.mushafPaletteId,
        // --- تفصيلات الأذان لكل صلاة (كانت تُرفَع جزئياً ثم لا تُستعاد) ---
        'adhanVoicePerPrayer': {
          for (final k in _kPrayerKeys) k: userPrefs.adhanVoiceFor(k),
        },
        'adhanModePerPrayer': {
          for (final k in _kPrayerKeys) k: userPrefs.adhanModeFor(k),
        },
        'preAdhanMinutesPerPrayer': {
          for (final k in _kPrayerKeys) k: userPrefs.preAdhanMinutesFor(k),
        },
        'iqamahMinutesPerPrayer': {
          for (final k in _kPrayerKeys) k: userPrefs.iqamahMinutesFor(k),
        },
        'iqamahEnabledPerPrayer': {
          for (final k in _kPrayerKeys)
            k: userPrefs.iqamahNotificationEnabledFor(k),
        },
        'prayerOffsets': {
          for (final k in _kPrayerKeys) k: userPrefs.prayerOffsetFor(k),
        },
        'preAdhanMinutes': userPrefs.preAdhanMinutes,
        // --- إعدادات الاستماع (قارئ/سرعة) — كانت غائبة تماماً عن المزامنة ---
        'reciterId': audioPrefs.reciterId,
        'playbackSpeed': audioPrefs.speed,
        // --- تذكيرات السنن والأنشطة (كانت غائبة) ---
        'rawatibEnabled': userPrefs.rawatibEnabled,
        'postPrayerAzkarEnabled': userPrefs.postPrayerAzkarEnabled,
        'postPrayerAzkarDelayMinutes': userPrefs.postPrayerAzkarDelayMinutes,
        'qiyamEnabled': userPrefs.qiyamEnabled,
        'qiyamHour': userPrefs.qiyamHour,
        'qiyamMinute': userPrefs.qiyamMinute,
        'prayerCheckinEnabled': userPrefs.prayerCheckinEnabled,
        'prayerCheckinFirstDelayMinutes':
            userPrefs.prayerCheckinFirstDelayMinutes,
        'hourlyDhikrEnabled': userPrefs.hourlyDhikrEnabled,
        'hourlyDhikrStartHour': userPrefs.hourlyDhikrStartHour,
        'hourlyDhikrEndHour': userPrefs.hourlyDhikrEndHour,
        'hourlyDhikrIntervalHours': userPrefs.hourlyDhikrIntervalHours,
        'hourlyDhikrIntervalMinutes': userPrefs.hourlyDhikrIntervalMinutes,
        'dndWhileReadingEnabled': userPrefs.dndWhileReadingEnabled,
        'dndDuringPrayerEnabled': userPrefs.dndDuringPrayerEnabled,
        // --- عضويات المجموعات (بالأكواد، لأن معرّف المجموعة وحده لا يكفي
        // للانضمام من جهاز جديد: القواعد تمنع قراءة مجموعة لسنا أعضاء بها) ---
        'joinedGroupCodes': await GroupsService.instance.getMyGroupCodes(),
        'categoryStreaks': await userRepo.exportCategoryStreaksForCloud(),
        'categoryDailyLogs': await userRepo.exportCategoryDailyLogsForCloud(),
        'prayerPerfLogs': prayerPerfLogs,
        'loggedFasts': loggedFasts,
        'qadaaFastingTotal': qadaaTotal,
        'qadaaFastingDone': qadaaDone,
        'customHabits': await userRepo.exportCustomHabitsForCloud(),
        'version': 5,
        // لقطة كاملة (ختمة/حفظ/علامات/أذكار) — راجع توثيق [syncNow] لآلية
        // last-write-wins للحقول المفردة، وتوثيق [UserRepository.
        // mergeKhatmaPlansFromCloud]/[mergeHifzPlansFromCloud] لدمج الخطط
        // الاتحادي عند السحب **وعند الرفع** (بند ٥-٦ — لا فقدان خطة عند
        // تعدد الأجهزة).
        'khatmaPlans': [
          for (final plan in khatmaPrefs.activePlans)
            {
              'startDate': plan.startDate.toIso8601String(),
              'targetDays': plan.targetDays,
              'startPage': plan.startPage,
              'currentPage': plan.currentPage,
              'lastPositionPage': plan.lastPositionPage,
              'baselinePage': plan.baselinePage,
              'compensationPagesPerDay': plan.compensationPagesPerDay,
              'compensationStartDate': plan.compensationStartDate
                  ?.toIso8601String(),
            },
        ],
        'deletedKhatmaDates': await userPrefs.getDeletedKhatmaStartDates(),
        'deletedHifzDates': await userPrefs.getDeletedHifzCreatedDates(),
        'hifzPlans': [
          for (final plan in hifzPrefs.plans)
            {
              'fromAyahId': plan.fromAyahId,
              'toAyahId': plan.toAyahId,
              'currentAyahId': plan.currentAyahId,
              'createdAt': plan.createdAt.toIso8601String(),
            },
        ],
        'bookmarkedAyahIds': userPrefs.bookmarkedAyahIds.toList(),
        'azkarFavoriteCategoryIds': userPrefs.azkarFavoriteCategoryIds.toList(),
      };

      // الصورة الشخصية: تُخزَّن Base64 داخل نفس المستند (بلا Firebase Storage
      // — بطلب صاحب المشروع تفادي ترقية خطة Blaze). لو المستخدم حذف صورته
      // محلياً، نُرسل قيمة فارغة صراحة عشان تُحذف بالأجهزة الأخرى أيضاً.
      final avatarPath = userPrefs.userAvatar.trim();
      if (avatarPath.isEmpty) {
        payload['photoBase64'] = '';
      } else {
        final avatarFile = File(avatarPath);
        if (await avatarFile.exists()) {
          final bytes = await avatarFile.readAsBytes();
          if (bytes.length <= _kMaxAvatarBytesForSync) {
            payload['photoBase64'] = base64Encode(bytes);
          } else {
            // أكبر من الحد المسموح — لا نُضيف المفتاح إطلاقاً حتى لا نمحو
            // (بالدمج) صورة سابقة صالحة كانت مخزَّنة بالسحابة.
            debugPrint(
              'صورة الملف الشخصي كبيرة جداً للمزامنة السحابية (${bytes.length} بايت)',
            );
          }
        }
      }

      await firestore
          .collection('users')
          .doc(user.uid)
          .set(payload, SetOptions(merge: true));
      final now = DateTime.now();
      await _writeLocalSyncCheckpoint(now);
      state = state.copyWith(
        status: CloudSyncStatus.success,
        lastSyncedAt: now,
      );
      return true;
    } catch (e) {
      debugPrint('CloudSync error: $e');
      state = state.copyWith(
        status: CloudSyncStatus.error,
        errorMessage: 'تعذّرت المزامنة السحابية',
      );
      return false;
    }
  }

  /// تنزيل بيانات الحساب من السحابة وتطبيقها على هذا الجهاز (الاسم +
  /// الصورة الشخصية) — يُستدعى فور تسجيل الدخول بدل `syncToCloud` مباشرة،
  /// لأن الحالة المحلية بجهاز جديد قد تكون فارغة ولا يصح رفعها فوق ما هو
  /// مخزَّن أصلاً بالسحابة. لو لا يوجد مستند سحابي بعد (أول تسجيل دخول لهذا
  /// الحساب من أي جهاز)، تُرفَع الحالة المحلية الحالية كبداية.
  Future<bool> pullFromCloud() async {
    final auth = _auth;
    final firestore = _firestore;
    final user = auth?.currentUser;

    if (auth == null || firestore == null || user == null || user.isAnonymous) {
      return false;
    }

    try {
      state = state.copyWith(status: CloudSyncStatus.syncing);
      final snap = await firestore.collection('users').doc(user.uid).get();
      final data = snap.data();
      if (data != null) {
        await _applyCloudProfile(data);
      } else {
        // لا بيانات سحابية بعد لهذا الحساب — ابدأ بالحالة المحلية الحالية.
        return await syncToCloud();
      }
      final now = DateTime.now();
      await _writeLocalSyncCheckpoint(now);
      state = state.copyWith(
        status: CloudSyncStatus.success,
        lastSyncedAt: now,
      );
      return true;
    } catch (e) {
      debugPrint('CloudSync pull error: $e');
      state = state.copyWith(
        status: CloudSyncStatus.error,
        errorMessage: 'تعذّر تنزيل بيانات الحساب من السحابة',
      );
      return false;
    }
  }

  /// يطبّق لقطة السحابة الكاملة (اسم/صورة/لون لوحة + ختمة/حفظ/علامات/أذكار)
  /// على تخزين الجهاز المحلي. خطط الختمة/الحفظ تُدمَج **اتحادياً بالهوية**
  /// (بند ٥-٦): خطة موجودة بنفس تاريخ البدء/الإنشاء لا تُكرَّر وتأخذ الأبعد
  /// تقدّماً، والخطط الغائبة محلياً تُضاف — لا فقدان أي خطة من أي جهاز،
  /// والعلامات/الأذكار المفضَّلة تُدمَج اتحادياً (لا حذف لأي شيء محلي).
  Future<void> _applyCloudProfile(Map<String, dynamic> data) async {
    final userPrefs = ref.read(userPrefsProvider);

    final displayName = data['displayName'];
    if (displayName is String && displayName.trim().isNotEmpty) {
      await userPrefs.setUserName(displayName.trim());
    }

    final paletteId = data['mushafPaletteId'];
    if (paletteId is String && paletteId.isNotEmpty) {
      await userPrefs.setMushafPaletteId(paletteId);
    }

    // سلسلة القراءة — تُستعاد فقط لو السحابة أعلى (لا رجوع فوق تقدّم محلي).
    final cloudStreak = data['streakDays'];
    if (cloudStreak is num) {
      await userPrefs.restoreStreakFromCloud(
        days: cloudStreak.toInt(),
        lastDay: data['streakLastDay'] as String?,
      );
    }

    final cloudDeletedKhatmaDates = data['deletedKhatmaDates'];
    if (cloudDeletedKhatmaDates is List && cloudDeletedKhatmaDates.isNotEmpty) {
      await userPrefs.applyDeletedKhatmaDatesFromCloud(
        cloudDeletedKhatmaDates.whereType<String>().toList(),
      );
    }

    final khatmaPlans = data['khatmaPlans'];
    if (khatmaPlans is List && khatmaPlans.isNotEmpty) {
      await userPrefs.mergeKhatmaPlansFromCloud([
        for (final p in khatmaPlans)
          if (p is Map) Map<String, dynamic>.from(p),
      ]);
    }

    final cloudDeletedHifzDates = data['deletedHifzDates'];
    if (cloudDeletedHifzDates is List && cloudDeletedHifzDates.isNotEmpty) {
      await userPrefs.applyDeletedHifzDatesFromCloud(
        cloudDeletedHifzDates.whereType<String>().toList(),
      );
    }

    final hifzPlans = data['hifzPlans'];
    if (hifzPlans is List && hifzPlans.isNotEmpty) {
      await userPrefs.mergeHifzPlansFromCloud([
        for (final p in hifzPlans)
          if (p is Map) Map<String, dynamic>.from(p),
      ]);
    }

    final bookmarkIds = data['bookmarkedAyahIds'];
    if (bookmarkIds is List && bookmarkIds.isNotEmpty) {
      await userPrefs.mergeBookmarksFromCloud(
        bookmarkIds.whereType<num>().map((e) => e.toInt()).toList(),
      );
    }

    final azkarIds = data['azkarFavoriteCategoryIds'];
    if (azkarIds is List && azkarIds.isNotEmpty) {
      await userPrefs.mergeAzkarFavoritesFromCloud(
        azkarIds.whereType<num>().map((e) => e.toInt()).toList(),
      );
    }

    // --- استعادة سلاسل وسجلات الفئات (أذكار الصباح/المساء/النوم/القيام/الضحى/السنن/الصلوات) ---
    final userRepo = ref.read(userRepositoryProvider);
    final cloudCategoryStreaks = data['categoryStreaks'];
    if (cloudCategoryStreaks is Map) {
      await userRepo.mergeCategoryStreaksFromCloud(
        Map<String, dynamic>.from(cloudCategoryStreaks),
      );
    }
    final cloudCategoryDailyLogs = data['categoryDailyLogs'];
    if (cloudCategoryDailyLogs is List && cloudCategoryDailyLogs.isNotEmpty) {
      await userRepo.mergeCategoryDailyLogsFromCloud(
        cloudCategoryDailyLogs.whereType<String>().toList(),
      );
    }

    // --- استعادة سجل الصلوات الخمس اليومي/الأسبوعي والصيام والقضاء ---
    final sp = await SharedPreferences.getInstance();
    final cloudPrayerPerf = data['prayerPerfLogs'];
    if (cloudPrayerPerf is Map) {
      for (final entry in cloudPrayerPerf.entries) {
        final key = entry.key;
        final val = entry.value;
        if (key is String &&
            key.startsWith('prayer_perf_') &&
            val is String &&
            val.isNotEmpty) {
          if (!sp.containsKey(key)) {
            await sp.setString(key, val);
          }
        }
      }
    }
    final cloudFasts = data['loggedFasts'];
    if (cloudFasts is List && cloudFasts.isNotEmpty) {
      final merged = <String>{
        ...(sp.getStringList('humam_logged_fasts_v1') ?? const <String>[]),
        ...cloudFasts.whereType<String>(),
      };
      await sp.setStringList('humam_logged_fasts_v1', merged.toList()..sort());
    }
    final cloudQadaaTotal = data['qadaaFastingTotal'];
    if (cloudQadaaTotal is num) {
      final local = sp.getInt('qadaa_fasting_total') ?? 0;
      if (cloudQadaaTotal.toInt() > local) {
        await sp.setInt('qadaa_fasting_total', cloudQadaaTotal.toInt());
      }
    }
    final cloudQadaaDone = data['qadaaFastingDone'];
    if (cloudQadaaDone is num) {
      final local = sp.getInt('qadaa_fasting_done') ?? 0;
      if (cloudQadaaDone.toInt() > local) {
        await sp.setInt('qadaa_fasting_done', cloudQadaaDone.toInt());
      }
    }

    // --- استعادة العادات الإيمانية الشخصية وسجلاتها ---
    final cloudHabits = data['customHabits'];
    if (cloudHabits is List && cloudHabits.isNotEmpty) {
      await userRepo.mergeCustomHabitsFromCloud([
        for (final h in cloudHabits)
          if (h is Map) Map<String, dynamic>.from(h),
      ]);
    }

    if (data.containsKey('photoBase64')) {
      final photoBase64 = data['photoBase64'];
      if (photoBase64 is String && photoBase64.isNotEmpty) {
        try {
          final bytes = base64Decode(photoBase64);
          final appDir = await getApplicationDocumentsDirectory();
          final targetPath = p.join(
            appDir.path,
            'user_avatar_cloud_${DateTime.now().millisecondsSinceEpoch}.jpg',
          );
          await File(targetPath).writeAsBytes(bytes);
          await userPrefs.setUserAvatar(targetPath);
        } catch (e) {
          debugPrint('تعذّر تطبيق صورة الملف الشخصي من السحابة: $e');
        }
      } else if (userPrefs.userAvatar.isEmpty) {
        // مفتاح موجود وفارغ والبيانات المحلية أصلاً فارغة
        await userPrefs.setUserAvatar('');
      }
    }

    // --- حقول كانت **تُرفَع ولا تُستعاد** إطلاقاً قبل هذا الإصلاح ---
    // (`accentColorId`/`adhanVoiceId`/تفصيلات الأذان/الاستماع/التذكيرات):
    // كان المستخدم يفقد تخصيصاته عند تغيير الجهاز رغم أنها محفوظة سحابياً.

    final accentColorId = data['accentColorId'];
    if (accentColorId is String && accentColorId.isNotEmpty) {
      await userPrefs.setAccentColorId(accentColorId);
      ref.read(accentColorVersionProvider.notifier).bump();
    }

    final adhanVoiceId = data['adhanVoiceId'];
    if (adhanVoiceId is String && adhanVoiceId.isNotEmpty) {
      await userPrefs.setAdhanVoiceId(adhanVoiceId);
      ref.read(adhanVoiceVersionProvider.notifier).bump();
    }

    await _applyStringMap(
      data['adhanVoicePerPrayer'],
      (k, v) => userPrefs.setAdhanVoiceFor(k, v),
    );
    await _applyStringMap(
      data['adhanModePerPrayer'],
      (k, v) => userPrefs.setAdhanModeFor(k, v),
    );
    await _applyIntMap(
      data['preAdhanMinutesPerPrayer'],
      (k, v) => userPrefs.setPreAdhanMinutesFor(k, v),
    );
    await _applyIntMap(
      data['iqamahMinutesPerPrayer'],
      (k, v) => userPrefs.setIqamahMinutesFor(k, v),
    );
    await _applyBoolMap(
      data['iqamahEnabledPerPrayer'],
      (k, v) => userPrefs.setIqamahNotificationEnabledFor(k, v),
    );
    await _applyIntMap(
      data['prayerOffsets'],
      (k, v) => userPrefs.setPrayerOffsetFor(k, v),
    );

    final preAdhanMinutes = data['preAdhanMinutes'];
    if (preAdhanMinutes is num) {
      await userPrefs.setPreAdhanMinutes(preAdhanMinutes.toInt());
    }

    // الاستماع: القارئ والسرعة
    final audioPrefs = ref.read(audioPrefsProvider);
    final reciterId = data['reciterId'];
    if (reciterId is String && reciterId.isNotEmpty) {
      await audioPrefs.setReciterId(reciterId);
    }
    final playbackSpeed = data['playbackSpeed'];
    if (playbackSpeed is num) {
      await audioPrefs.setSpeed(playbackSpeed.toDouble());
    }

    // تذكيرات السنن والأنشطة
    final rawatibEnabled = data['rawatibEnabled'];
    if (rawatibEnabled is bool) {
      await userPrefs.setRawatibEnabled(rawatibEnabled);
    }

    if (data['postPrayerAzkarEnabled'] is bool ||
        data['postPrayerAzkarDelayMinutes'] is num) {
      await userPrefs.setPostPrayerAzkarSettings(
        enabled:
            data['postPrayerAzkarEnabled'] as bool? ??
            userPrefs.postPrayerAzkarEnabled,
        delayMinutes: (data['postPrayerAzkarDelayMinutes'] as num?)?.toInt(),
      );
    }

    if (data['qiyamEnabled'] is bool || data['qiyamHour'] is num) {
      await userPrefs.setQiyamReminder(
        enabled: data['qiyamEnabled'] as bool? ?? userPrefs.qiyamEnabled,
        hour: (data['qiyamHour'] as num?)?.toInt(),
        minute: (data['qiyamMinute'] as num?)?.toInt(),
      );
    }

    if (data['prayerCheckinEnabled'] is bool ||
        data['prayerCheckinFirstDelayMinutes'] is num) {
      await userPrefs.setPrayerCheckinSettings(
        enabled:
            data['prayerCheckinEnabled'] as bool? ??
            userPrefs.prayerCheckinEnabled,
        firstDelayMinutes: (data['prayerCheckinFirstDelayMinutes'] as num?)
            ?.toInt(),
      );
    }

    if (data['hourlyDhikrEnabled'] is bool ||
        data['hourlyDhikrStartHour'] is num) {
      await userPrefs.setHourlyDhikr(
        enabled:
            data['hourlyDhikrEnabled'] as bool? ?? userPrefs.hourlyDhikrEnabled,
        startHour: (data['hourlyDhikrStartHour'] as num?)?.toInt(),
        endHour: (data['hourlyDhikrEndHour'] as num?)?.toInt(),
        intervalHours: (data['hourlyDhikrIntervalHours'] as num?)?.toInt(),
        intervalMinutes: (data['hourlyDhikrIntervalMinutes'] as num?)?.toInt(),
      );
      ref.read(hourlyDhikrVersionProvider.notifier).bump();
    }

    final dndReading = data['dndWhileReadingEnabled'];
    if (dndReading is bool) {
      await userPrefs.setDndWhileReadingEnabled(dndReading);
    }
    final dndPrayer = data['dndDuringPrayerEnabled'];
    if (dndPrayer is bool) await userPrefs.setDndDuringPrayerEnabled(dndPrayer);

    // عضويات المجموعات — يُعاد الانضمام بالأكواد (بأفضل جهد، لا يُسقط المزامنة)
    final joinedCodes = data['joinedGroupCodes'];
    if (joinedCodes is List && joinedCodes.isNotEmpty) {
      try {
        await GroupsService.instance.rejoinGroupsByCodes(
          joinedCodes.whereType<String>().toList(),
          displayName: userPrefs.userName,
          avatarIndex: await GroupsService.instance.getMyAvatarIndex(),
        );
      } catch (e) {
        debugPrint('تعذّر استعادة عضويات المجموعات من السحابة: $e');
      }
    }

    ref.read(userNameVersionProvider.notifier).bump();
    ref.read(categoryStreakVersionProvider.notifier).bump();
  }

  /// يمرّر خريطة `<String,String>` سحابية إلى ضابط محلي لكل مفتاح صلاة
  /// معروف (تجاهل المفاتيح غير المعروفة والقيم من نوع خاطئ).
  Future<void> _applyStringMap(
    Object? raw,
    Future<void> Function(String key, String value) apply,
  ) async {
    if (raw is! Map) return;
    for (final k in _kPrayerKeys) {
      final v = raw[k];
      if (v is String && v.isNotEmpty) await apply(k, v);
    }
  }

  Future<void> _applyIntMap(
    Object? raw,
    Future<void> Function(String key, int value) apply,
  ) async {
    if (raw is! Map) return;
    for (final k in _kPrayerKeys) {
      final v = raw[k];
      if (v is num) await apply(k, v.toInt());
    }
  }

  Future<void> _applyBoolMap(
    Object? raw,
    Future<void> Function(String key, bool value) apply,
  ) async {
    if (raw is! Map) return;
    for (final k in _kPrayerKeys) {
      final v = raw[k];
      if (v is bool) await apply(k, v);
    }
  }

  /// **"مزامنة الآن"** — نقطة الدخول المخصَّصة للزر اليدوي بالإعدادات/الملف
  /// الشخصي بعد أول تسجيل دخول (`pullFromCloud`/`syncToCloud` الأوليين
  /// تكفيان لحظة الدخول نفسها). تقارن وقت آخر كتابة سحابية بآخر نقطة
  /// تزامن معروفة لهذا الجهاز (راجع [shouldPullInsteadOfPush]) بدل رفع كل
  /// شيء دائماً — لو السحابة أحدث (جهاز آخر عدَّل بعد آخر تزامن هون) تُسحَب
  /// نسخته بدل الكتابة فوقها.
  Future<bool> syncNow({bool forcePush = true}) async {
    final auth = _auth;
    final firestore = _firestore;
    final user = auth?.currentUser;
    if (auth == null || firestore == null || user == null || user.isAnonymous) {
      return false;
    }

    try {
      state = state.copyWith(status: CloudSyncStatus.syncing);

      if (!forcePush) {
        final docRef = firestore.collection('users').doc(user.uid);
        final snap = await docRef.get();
        final data = snap.data();
        final remoteLastSyncedAt = (data?['lastSyncedAt'] as Timestamp?)
            ?.toDate();
        final localCheckpoint = await _readLocalSyncCheckpoint();

        if (shouldPullInsteadOfPush(
          remoteLastSyncedAt: remoteLastSyncedAt,
          localSyncCheckpoint: localCheckpoint,
        )) {
          if (data != null) await _applyCloudProfile(data);
          final now = remoteLastSyncedAt ?? DateTime.now();
          await _writeLocalSyncCheckpoint(now);
          state = state.copyWith(
            status: CloudSyncStatus.success,
            lastSyncedAt: now,
          );
          return true;
        }
      }

      final pushed = await syncToCloud();
      return pushed;
    } catch (e) {
      debugPrint('CloudSync syncNow error: $e');
      state = state.copyWith(
        status: CloudSyncStatus.error,
        errorMessage: 'تعذّرت المزامنة السحابية',
      );
      return false;
    }
  }

  /// **نسخ احتياطي سحابي دوري تلقائي** — يُستدعى من `RootShell` عند إقلاع
  /// التطبيق وعند كل عودة من الخلفية (`AppLifecycleState.resumed`)، بلا أي
  /// واجهة أو مؤشر تحميل (فشل صامت تماماً لو لا اتصال إنترنت الآن — ستُعاد
  /// المحاولة بالمرة التالية). لا نضيف جدولة نظام حقيقية (WorkManager/
  /// AlarmManager) تعمل والتطبيق مغلق تماماً — تعقيد اعتماد أصلي جديد غير
  /// متناسب مع كون هذه أصلاً مزامنة "أفضل جهد" لبيانات خفيفة (راجع
  /// `syncToCloud`)، لا نسخة ملفات ضخمة تحتاج ضمان تنفيذ صارم. يتحقق من:
  /// تسجيل دخول فعلي + تفعيل الإعداد + مرور [interval] منذ آخر تزامن ناجح
  /// لهذا الجهاز (يُعاد استخدام نفس نقطة تفتيش `syncNow` — أي تزامن يدوي
  /// حديث يؤجّل هذا التلقائي أيضاً، لا ازدواجية).
  Future<void> maybeAutoSync({
    Duration interval = const Duration(minutes: 15),
  }) async {
    if (!state.isSignedIn) return;
    try {
      if (!ref.read(userPrefsProvider).autoCloudBackupEnabled) return;
      final checkpoint = await _readLocalSyncCheckpoint();
      if (checkpoint != null &&
          DateTime.now().difference(checkpoint) < interval) {
        return;
      }
      await syncNow(forcePush: false);
    } catch (e) {
      debugPrint('CloudSync maybeAutoSync error: $e');
    }
  }

  Future<DateTime?> _readLocalSyncCheckpoint() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final iso = sp.getString(_kSyncCheckpointPrefKey);
      return iso == null ? null : DateTime.tryParse(iso);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeLocalSyncCheckpoint(DateTime at) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_kSyncCheckpointPrefKey, at.toIso8601String());
    } catch (_) {}
  }

  /// **مزامنة سحابية مؤجَّلة (debounce)** — بديل خفيف عن رفع كل تغيير فوراً
  /// (كتابة/حذف لكل فعل = استهلاك غير ضروري لحد Spark المجاني). تُستدعى بعد
  /// أكثر التعديلات تكراراً (علامة مرجعية/ملاحظة/إعداد) فتُجمَّع كلها برفع
  /// واحد بعد انتهاء النشاط. تفشل بصمت إن لا تسجيل دخول فعلي.
  Timer? _debounce;

  void scheduleDebouncedSync({Duration delay = const Duration(seconds: 6)}) {
    if (!state.isSignedIn) return;
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      // تجاهُل الخطأ عمداً — المزامنة الدورية (maybeAutoSync) واليدوية تكفيان.
      syncToCloud();
    });
  }

  /// **حذف الحساب وكل بياناته** — متطلب إلزامي لسياسة Google Play (يجب أن
  /// يقدر المستخدم يطلب حذف حسابه وبياناته داخل التطبيق). الترتيب مهم:
  /// (١) تصفية بيانات المجموعات المستضافة باسمه (عضوية + نكزات) وهي الفريدة
  /// التي لا يقدر يحذفها بعد فقدان الجلسة، (٢) حذف مستند `users/{uid}`،
  /// (٣) حذف حساب المصادقة نفسه. `requires-recent-login` يتطلّب دخولاً
  /// حديثاً — نعرض رسالة واضحة بدل فشل صامت.
  Future<bool> deleteAccount() async {
    final auth = _auth;
    final firestore = _firestore;
    final user = auth?.currentUser;
    if (auth == null || firestore == null || user == null) return false;

    try {
      state = state.copyWith(
        status: CloudSyncStatus.syncing,
        errorMessage: null,
      );

      try {
        await GroupsService.instance.purgeMyGroupData();
      } catch (e) {
        debugPrint('deleteAccount: purgeMyGroupData failed: $e');
      }

      try {
        await firestore.collection('users').doc(user.uid).delete();
      } catch (e) {
        debugPrint('deleteAccount: users doc delete failed: $e');
      }

      await user.delete();

      _debounce?.cancel();
      await _clearLocalSyncCheckpoint();
      state = const CloudSyncState();
      return true;
    } on FirebaseAuthException catch (e) {
      final msg = e.code == 'requires-recent-login'
          ? 'لأمانك، يرجى تسجيل الخروج ثم الدخول من جديد، وبعدها أعد محاولة حذف الحساب.'
          : 'تعذّر حذف الحساب: ${e.message ?? e.code}';
      state = state.copyWith(status: CloudSyncStatus.error, errorMessage: msg);
      return false;
    } catch (e) {
      debugPrint('deleteAccount error: $e');
      state = state.copyWith(
        status: CloudSyncStatus.error,
        errorMessage: 'تعذّر حذف الحساب: $e',
      );
      return false;
    }
  }

  Future<void> _clearLocalSyncCheckpoint() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_kSyncCheckpointPrefKey);
    } catch (_) {}
  }

  /// تسجيل الخروج — **بند ٥-١**: قبل الخروج نرفع نسخة سحابية أخيرة (أفضل
  /// جهد) كي تبقى أكواد عضويات المجموعات محفوظة بحساب المستخدم، ثم بعد
  /// الخروج نُفرغ كاش معرّفات العضويات المحلي ونبطل المزوّد فوراً — الجلسة
  /// المجهولة الجديدة (uid مختلف) ما لازم تعرض مجموعات المعرّف القديم
  /// كأنها عضويات حية. عند الدخول من جديد تُستعاد العضويات من الأكواد
  /// تلقائياً (`_applyCloudData` → `rejoinGroupsByCodes`).
  Future<void> signOut() async {
    _debounce?.cancel();
    try {
      await syncToCloud();
    } catch (e) {
      debugPrint('signOut: final syncToCloud failed: $e');
    }
    await _auth?.signOut();
    try {
      await GroupsService.instance.clearLocalMembershipCache();
    } catch (e) {
      debugPrint('signOut: clearing local group cache failed: $e');
    }
    try {
      await ref.read(userRepositoryProvider).clearAllUserDataOnSignOut();
      ref.read(userNameVersionProvider.notifier).bump();
    } catch (e) {
      debugPrint('signOut: clearing local user repository failed: $e');
    }
    ref.invalidate(myGroupIdsProvider);
    state = const CloudSyncState();
  }
}

final cloudSyncControllerProvider =
    NotifierProvider<CloudSyncController, CloudSyncState>(
      CloudSyncController.new,
    );

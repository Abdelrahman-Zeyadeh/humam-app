import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'user_prefs.dart' show sharedPreferencesProvider;
import 'user_providers.dart';
import 'user_repository.dart' show KhatmaPlan, UserRepository;

export 'user_repository.dart' show KhatmaPlan;

/// خطط الختمة — واجهة رقيقة فوق [UserRepository]. تدير **قائمة** خطط لا
/// خطة واحدة (بطلب صاحب المشروع توحيد سلوك الختمة مع الحفظ) — نفس نمط
/// `hifz_prefs.dart` بالضبط.
class KhatmaPrefs {
  KhatmaPrefs(this._repo);
  final UserRepository _repo;

  List<KhatmaPlan> get activePlans => _repo.khatmaPlans;

  Future<KhatmaPlan> start(int targetDays, {required int startPage}) =>
      _repo.startKhatma(targetDays, startPage: startPage);

  Future<void> cancel(int planId) => _repo.cancelKhatmaPlan(planId);

  Future<int?> updateCurrentPage(int planId, int page) =>
      _repo.recordKhatmaPosition(planId, page);

  /// يحدّث موضع الخطة فقط (فتح مصحف/رجوع/انتقال بلا احتساب).
  Future<int?> recordPosition(int planId, int page) =>
      _repo.recordKhatmaPosition(planId, page);

  /// يسجّل صفحات مقروءة فعلاً في نطاق، ويعيد عدد الصفحات الجديدة.
  Future<int> recordPagesRead(
    int planId,
    int fromPage,
    int toPage, {
    int? positionPage,
  }) => _repo.recordKhatmaPagesRead(
    planId,
    fromPage,
    toPage,
    positionPage: positionPage,
  );

  /// يسجّل ورداً يدوياً بعدد صفحات محدَّد من موضع معيّن.
  Future<int> markPortionRead(
    int planId, {
    required int fromPage,
    required int pagesToRead,
  }) => _repo.markKhatmaPortionRead(
    planId,
    fromPage: fromPage,
    pagesToRead: pagesToRead,
  );

  Future<int?> markProgress(int planId, int page) =>
      _repo.markKhatmaProgress(planId, page);

  /// يفعّل خطة تعويض بوتيرة يومية صريحة (٢/٤/٦ عادةً).
  Future<KhatmaPlan?> startCompensation(int planId, int pagesPerDay) =>
      _repo.startKhatmaCompensation(planId, pagesPerDay);

  /// يلغي التعويض ويعود للجدول الأصلي.
  Future<KhatmaPlan?> cancelCompensation(int planId) =>
      _repo.cancelKhatmaCompensation(planId);
}

final khatmaPrefsProvider = Provider<KhatmaPrefs>((ref) {
  return KhatmaPrefs(ref.watch(userRepositoryProvider));
});

/// نفس نمط `hifzVersionProvider` — تخزين متزامن عبر الذاكرة المؤقتة،
/// فنجبر إعادة البناء يدوياً بعد بدء/إلغاء خطة عبر `bump()`.
class KhatmaVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final khatmaVersionProvider = NotifierProvider<KhatmaVersionNotifier, int>(
  KhatmaVersionNotifier.new,
);

/// الصفحات المتبقّية من ورد اليوم لخطة ختمة — `remainingToday` الفعلي
/// (المشتق من سجل القراءة)، وصفر لو اكتملت الختمة أو أُتمّ ورد اليوم.
int wirdPagesForToday(KhatmaPlan plan) =>
    plan.isCompleted ? 0 : plan.remainingToday;

/// تفعيل أو إخفاء بطاقة وِرد الختمة في الواجهة الرئيسية بطلب المستخدم
class ShowHomeKhatmaCardNotifier extends Notifier<bool> {
  static const _key = 'show_home_khatma_card';

  @override
  bool build() {
    final sp = ref.watch(sharedPreferencesProvider);
    return sp.getBool(_key) ?? true;
  }

  Future<void> toggle() async {
    final sp = ref.read(sharedPreferencesProvider);
    state = !state;
    await sp.setBool(_key, state);
  }

  Future<void> set(bool show) async {
    final sp = ref.read(sharedPreferencesProvider);
    state = show;
    await sp.setBool(_key, show);
  }
}

final showHomeKhatmaCardProvider =
    NotifierProvider<ShowHomeKhatmaCardNotifier, bool>(
  ShowHomeKhatmaCardNotifier.new,
);

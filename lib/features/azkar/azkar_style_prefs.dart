import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/user_prefs.dart' show sharedPreferencesProvider;

const _kHideCompletedAzkarKey = 'azkar_hide_completed';

/// خيار إخفاء الذكر المكتمل تلقائياً من الشاشة (بطلب صاحب المشروع)
/// افتراضياً: true (مفعّل كأساسي)
class HideCompletedAzkarNotifier extends Notifier<bool> {
  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    // القيمة الافتراضية true (مفعّل كأساسي لراحة المستخدم)
    return prefs.getBool(_kHideCompletedAzkarKey) ?? true;
  }

  Future<void> setHideCompleted(bool value) async {
    state = value;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_kHideCompletedAzkarKey, value);
  }

  Future<void> toggle() async {
    await setHideCompleted(!state);
  }
}

final hideCompletedAzkarProvider =
    NotifierProvider<HideCompletedAzkarNotifier, bool>(
      HideCompletedAzkarNotifier.new,
    );

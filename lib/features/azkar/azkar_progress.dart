import 'dart:async' show unawaited;
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/user_prefs.dart' show sharedPreferencesProvider;
import 'azkar_repository.dart' show AzkarPeriod;

/// مفتاح تقدّم الذكر: `order` وحده **غير كافٍ** — ٢٨ من ٤٦ ذكراً بمصدر
/// البيانات نوعها `0` (صباح ومساء معاً، راجع `Dhikr.appliesTo`) فتظهر
/// بنفس `order` بشاشتَي الصباح والمساء معاً. المفتاح هون `(period, order)`
/// يفصل تقدّم كل فترة تماماً — كان قبلاً `order` فقط، فتحديد ذكر مشترك
/// "تم" بالصباح كان يظهر "تم" تلقائياً بالمساء أيضاً (بلاغ صاحب المشروع).
typedef AzkarProgressKey = (AzkarPeriod period, int order);

const _kAzkarProgressStorageKey = 'azkar_progress_v1';

/// تقدّم أذكار اليوم **محفوظ ومتزامن** (بند ٥-٢) — كان بالذاكرة فقط فيضيع
/// كلياً عند إغلاق التطبيق أياً كان التقدم. التخزين مربوط **بيوم محدد**:
/// إغلاق التطبيق وفتحه بنفس اليوم يستكمل من حيث توقّف، وأول تشغيل بيوم جديد
/// يبدأ أذكار اليوم من جديد (وهذا هو السلوك المقصود لأذكار الصباح/المساء
/// اليومية)، حتى لو التطبيق بقي مفتوحاً عبر منتصف الليل.
class AzkarProgressNotifier extends Notifier<Map<AzkarProgressKey, int>> {
  String _dayKey = '';

  @override
  Map<AzkarProgressKey, int> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    _dayKey = _todayKey();
    final raw = prefs.getString(_kAzkarProgressStorageKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['date'] != _dayKey) return const {};
      final entries = data['entries'];
      if (entries is! Map) return const {};
      final restored = <AzkarProgressKey, int>{};
      for (final e in entries.entries) {
        final key = _parseKey(e.key as String);
        final value = e.value;
        // صفر قيمة صحيحة (الذكر مكتمل) — لا تُصفَّى كأنها فاسدة، وإلا
        // "تمّ" يضيع عند إعادة التشغيل ويظهر الذكر غير مكتمل من جديد.
        if (key != null && value is num && value.toInt() >= 0) {
          restored[key] = value.toInt();
        }
      }
      return restored;
    } catch (e) {
      debugPrint('Error loading azkar progress: $e');
      return const {};
    }
  }

  int remainingFor(AzkarPeriod period, int order, int total) =>
      state[(period, order)] ?? total;

  void tap(AzkarPeriod period, int order, int total) {
    _ensureToday();
    final key = (period, order);
    final current = state[key] ?? total;
    if (current <= 0) return;
    if (current == 1) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    state = {...state, key: current - 1};
    _save();
  }

  /// إتمام الذكر بالكامل دفعة واحدة بضغطة زر "تمّ"
  void complete(AzkarPeriod period, int order) {
    _ensureToday();
    final key = (period, order);
    HapticFeedback.mediumImpact();
    state = {...state, key: 0};
    _save();
  }

  /// إتمام جميع أذكار الفترة دفعة واحدة
  void completePeriod(AzkarPeriod period, List<int> orders) {
    _ensureToday();
    HapticFeedback.heavyImpact();
    final updated = Map<AzkarProgressKey, int>.from(state);
    for (final order in orders) {
      updated[(period, order)] = 0;
    }
    state = updated;
    _save();
  }

  /// إعادة ضبط ذكر واحد فقط
  void resetSingle(AzkarPeriod period, int order) {
    _ensureToday();
    final key = (period, order);
    final copy = Map<AzkarProgressKey, int>.from(state);
    copy.remove(key);
    state = copy;
    _save();
  }

  /// إعادة ضبط **فترة واحدة فقط** (زر التصفير بشاشة الصباح لا يلمس تقدّم
  /// المساء، والعكس) — بخلاف السلوك القديم اللي كان يصفّر كل شي معاً.
  void resetPeriod(AzkarPeriod period) {
    _ensureToday();
    state = {
      for (final e in state.entries)
        if (e.key.$1 != period) e.key: e.value,
    };
    _save();
  }

  /// لو تغيّر اليوم ونحن بنفس الجلسة (تطبيق مفتوح عبر منتصف الليل) يُصفَّر
  /// التقدّم أولاً كي لا تُخلط أذكار أمس مع أذكار اليوم نفسه.
  void _ensureToday() {
    final today = _todayKey();
    if (today == _dayKey) return;
    _dayKey = today;
    state = const {};
  }

  void _save() {
    final prefs = ref.read(sharedPreferencesProvider);
    final payload = jsonEncode({
      'date': _dayKey,
      'entries': {
        for (final e in state.entries) '${e.key.$1.name}:${e.key.$2}': e.value,
      },
    });
    unawaited(prefs.setString(_kAzkarProgressStorageKey, payload));
  }

  static String _todayKey() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  static AzkarProgressKey? _parseKey(String raw) {
    final parts = raw.split(':');
    if (parts.length != 2) return null;
    final order = int.tryParse(parts[1]);
    if (order == null) return null;
    for (final period in AzkarPeriod.values) {
      if (period.name == parts[0]) return (period, order);
    }
    return null;
  }
}

final azkarProgressProvider =
    NotifierProvider<AzkarProgressNotifier, Map<AzkarProgressKey, int>>(
      AzkarProgressNotifier.new,
    );

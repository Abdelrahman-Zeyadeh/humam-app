import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/user_prefs.dart' show sharedPreferencesProvider;

const kQuietHoursEnabledKey = 'quiet_hours_enabled';
const kQuietHoursStartHourKey = 'quiet_hours_start_hour';
const kQuietHoursEndHourKey = 'quiet_hours_end_hour';

/// إعداد «أوقات الهدوء» لكتم التذكيرات غير الأساسية (الذكر الدوري، حديث اليوم،
/// إلخ) خلال فترة يختارها المستخدم مثل وقت النوم — لا يشمل أذان الصلوات
/// أو الإقامة أو قيام الليل أو السحور.
class QuietHoursConfig {
  const QuietHoursConfig({
    this.enabled = false,
    this.startHour = 22,
    this.endHour = 7,
  });

  final bool enabled;
  final int startHour;
  final int endHour;

  /// يتحقّق إذا كانت الساعة [hour] (`0..23`) تقع داخل فترة الهدوء
  /// مع دعم الامتداد عبر منتصف الليل (مثلاً من 22 إلى 7 صباحاً).
  bool containsHour(int hour) {
    if (!enabled) return false;
    final h = hour % 24;
    if (startHour == endHour) return false;
    if (startHour < endHour) {
      return h >= startHour && h < endHour;
    }
    return h >= startHour || h < endHour;
  }

  QuietHoursConfig copyWith({bool? enabled, int? startHour, int? endHour}) {
    return QuietHoursConfig(
      enabled: enabled ?? this.enabled,
      startHour: startHour ?? this.startHour,
      endHour: endHour ?? this.endHour,
    );
  }
}

Future<QuietHoursConfig> loadQuietHoursConfig([SharedPreferences? sp]) async {
  try {
    final prefs = sp ?? await SharedPreferences.getInstance();
    return QuietHoursConfig(
      enabled: prefs.getBool(kQuietHoursEnabledKey) ?? false,
      startHour: (prefs.getInt(kQuietHoursStartHourKey) ?? 22).clamp(0, 23),
      endHour: (prefs.getInt(kQuietHoursEndHourKey) ?? 7).clamp(0, 23),
    );
  } catch (_) {
    return const QuietHoursConfig();
  }
}

class QuietHoursNotifier extends Notifier<QuietHoursConfig> {
  @override
  QuietHoursConfig build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return QuietHoursConfig(
      enabled: prefs.getBool(kQuietHoursEnabledKey) ?? false,
      startHour: (prefs.getInt(kQuietHoursStartHourKey) ?? 22).clamp(0, 23),
      endHour: (prefs.getInt(kQuietHoursEndHourKey) ?? 7).clamp(0, 23),
    );
  }

  Future<void> setEnabled(bool enabled) async {
    state = state.copyWith(enabled: enabled);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(kQuietHoursEnabledKey, enabled);
  }

  Future<void> setRange({required int startHour, required int endHour}) async {
    final s = startHour.clamp(0, 23);
    final e = endHour.clamp(0, 23);
    state = state.copyWith(startHour: s, endHour: e);
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt(kQuietHoursStartHourKey, s);
    await prefs.setInt(kQuietHoursEndHourKey, e);
  }
}

final quietHoursProvider =
    NotifierProvider<QuietHoursNotifier, QuietHoursConfig>(
      QuietHoursNotifier.new,
    );

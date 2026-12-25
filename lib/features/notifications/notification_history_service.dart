import 'dart:async' show unawaited;
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/user_prefs.dart' show sharedPreferencesProvider;

/// تصنيفات الإشعارات المعروضة بالواجهة
enum NotificationCategory {
  all('الكل'),
  prayer('الصلاة'),
  azkar('الأذكار'),
  quran('القرآن'),
  occasions('المناسبات');

  const NotificationCategory(this.label);
  final String label;

  static NotificationCategory fromString(String key) {
    switch (key.toLowerCase()) {
      case 'prayer':
      case 'salah':
        return NotificationCategory.prayer;
      case 'azkar':
      case 'dhikr':
        return NotificationCategory.azkar;
      case 'quran':
      case 'khatma':
      case 'hifz':
        return NotificationCategory.quran;
      case 'occasions':
      case 'hadith':
      case 'event':
        return NotificationCategory.occasions;
      default:
        return NotificationCategory.all;
    }
  }
}

/// سجل الإشعار الفردي
class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.timestamp,
    this.isRead = false,
    this.payload,
  });

  final String id;
  final String title;
  final String body;
  final String category; // 'prayer' | 'azkar' | 'quran' | 'occasions'
  final DateTime timestamp;
  final bool isRead;
  final String? payload;

  AppNotificationItem copyWith({
    String? id,
    String? title,
    String? body,
    String? category,
    DateTime? timestamp,
    bool? isRead,
    String? payload,
  }) {
    return AppNotificationItem(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      category: category ?? this.category,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
      payload: payload ?? this.payload,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'category': category,
    'timestamp': timestamp.toIso8601String(),
    'isRead': isRead,
    'payload': payload,
  };

  factory AppNotificationItem.fromJson(Map<String, dynamic> json) {
    return AppNotificationItem(
      id: json['id'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      category: (json['category'] as String?) ?? 'azkar',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      isRead: (json['isRead'] as bool?) ?? false,
      payload: json['payload'] as String?,
    );
  }
}

const _kNotificationHistoryStorageKey = 'app_notification_history_log_v1';

/// يقرأ السجل المخزَّن ويرجع عناصره مع علم `changed` إذا احتاج تنظيفاً
/// دائمياً (إشعارات وهمية من نسخ سابقة، أو بيانات فاسدة) — بند ٤-١.
({List<AppNotificationItem> items, bool changed}) _parseStoredHistory(
  String? raw,
) {
  if (raw == null || raw.isEmpty) {
    return (items: const <AppNotificationItem>[], changed: false);
  }
  try {
    final list = jsonDecode(raw) as List<dynamic>;
    final parsed = list
        .map((e) => AppNotificationItem.fromJson(e as Map<String, dynamic>))
        .toList();
    // حذف ما زُرع وهمياً في النسخ السابقة بدل عرضه كماضٍ لم يحدث (بند ٤-١)
    final cleaned = parsed.where((e) => !e.id.startsWith('notif_sample_'));
    final items = cleaned.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return (items: items, changed: items.length != parsed.length);
  } catch (e) {
    debugPrint('Error loading notification history: $e');
    // بيانات فاسدة لا تُعرض أبداً — نبدأ من سجل نظيف ونستبدلها بالكامل
    return (items: const <AppNotificationItem>[], changed: true);
  }
}

/// مخزن سجل الإشعارات الفعلي — يعمل مباشرة مع `SharedPreferences` بلا حاجة
/// لحاوية Riverpod كي تستطيع خدمات الخلفية (جدولة الأذان، رسائل FCM
/// الواردة بالتطبيق مغلقاً) تسجيل إشعارات حقيقية بأي سياق (بند ٤-١).
/// `notificationHistoryProvider` يقرأ الحقل نفسه.
class NotificationHistoryStore {
  NotificationHistoryStore._();

  /// خطّاف يُوصله `main.dart` لإبطال مزوّد السجل كي تنعكس الإشعارات
  /// المسجَّلة أثناء تشغيل التطبيق على الواجهة (السجل + نقطة غير المقروء) فوراً.
  static VoidCallback? onChanged;

  static void _persist(SharedPreferences prefs, List<AppNotificationItem> items) {
    unawaited(
      prefs.setString(
        _kNotificationHistoryStorageKey,
        jsonEncode(items.map((e) => e.toJson()).toList()),
      ),
    );
  }

  /// يسجّل إشعاراً حقيقياً بمعرّف حتمي — إعادة تسجيل نفس المعرّف (إعادة
  /// جدولة الأذان مثلاً) تحدّث العنصر ولا تُنشئ تكراراً، وتحافظ على حالة
  /// "مقروء/غير مقروء" القائمة.
  static Future<void> record({
    required String id,
    required String title,
    required String body,
    required String category,
    DateTime? timestamp,
    String? payload,
    SharedPreferences? prefs,
  }) async {
    prefs ??= await SharedPreferences.getInstance();
    final items = List<AppNotificationItem>.from(
      _parseStoredHistory(prefs.getString(_kNotificationHistoryStorageKey)).items,
    );
    final index = items.indexWhere((e) => e.id == id);
    final item = AppNotificationItem(
      id: id,
      title: title,
      body: body,
      category: category,
      timestamp: timestamp ?? DateTime.now(),
      isRead: index >= 0 ? items[index].isRead : false,
      payload: payload,
    );
    if (index >= 0) {
      items[index] = item;
    } else {
      items.insert(0, item);
    }
    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    // سقف بسيط كي لا يتضخم الملف مع الاستخدام الطويل
    const maxItems = 200;
    final trimmed = items.length > maxItems
        ? items.sublist(0, maxItems)
        : items;
    _persist(prefs, trimmed);
    onChanged?.call();
  }

  /// يحذف من السجل كل إشعار أذان **لم يحن وقته بعد** — يُستدعى عند
  /// `cancelAll` (تعطيل الإشعارات أو قبل إعادة الجدولة) كي لا تبقى عناصر
  /// مستقبلية ستُجدَّل من جديد أصلاً، أو لن تصل بعد التعطيل.
  static Future<void> removeFutureScheduledAdhans(
    DateTime now, {
    SharedPreferences? prefs,
  }) => removeFutureByPrefix('adhan_', now, prefs: prefs);

  /// يحذف من السجل كل إشعار مجدوَل مستقبلاً يبدأ معرّفه بـ[prefix].
  static Future<void> removeFutureByPrefix(
    String prefix,
    DateTime now, {
    SharedPreferences? prefs,
  }) async {
    prefs ??= await SharedPreferences.getInstance();
    final stored = _parseStoredHistory(
      prefs.getString(_kNotificationHistoryStorageKey),
    );
    final kept = stored.items
        .where((e) => !(e.id.startsWith(prefix) && e.timestamp.isAfter(now)))
        .toList();
    if (kept.length == stored.items.length) return;
    _persist(prefs, kept);
    onChanged?.call();
  }
}

class NotificationHistoryNotifier extends Notifier<List<AppNotificationItem>> {
  @override
  List<AppNotificationItem> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final result = _parseStoredHistory(
      prefs.getString(_kNotificationHistoryStorageKey),
    );
    if (result.changed) {
      // تنظيف دائم: لا إشعارات وهمية تُعرض مجدداً بأي تشغيل قادم (بند ٤-١)
      NotificationHistoryStore._persist(prefs, result.items);
    }
    return result.items;
  }

  Future<void> _save(List<AppNotificationItem> items) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final raw = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_kNotificationHistoryStorageKey, raw);
  }

  /// تسجيل إشعار جديد مرسل — `id` اختياري حتمي لمنع التكرار، وإلا يُولَّد
  /// تلقائياً لكل إشعار لحظي فريد.
  Future<void> recordNotification({
    required String title,
    required String body,
    required String category,
    DateTime? timestamp,
    String? payload,
    String? id,
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await NotificationHistoryStore.record(
      id: id ?? 'notif_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      body: body,
      category: category,
      timestamp: timestamp,
      payload: payload,
      prefs: prefs,
    );
    final result = _parseStoredHistory(
      prefs.getString(_kNotificationHistoryStorageKey),
    );
    state = result.items;
  }

  /// تمييز الكل كمقروء
  Future<void> markAllAsRead() async {
    final updated = state.map((item) => item.copyWith(isRead: true)).toList();
    state = updated;
    await _save(updated);
  }

  /// تمييز إشعار محدد كمقروء
  Future<void> markAsRead(String id) async {
    final updated = state.map((item) {
      if (item.id == id) {
        return item.copyWith(isRead: true);
      }
      return item;
    }).toList();
    state = updated;
    await _save(updated);
  }

  /// حذف جميع الإشعارات
  Future<void> clearAll() async {
    state = const [];
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(_kNotificationHistoryStorageKey);
  }

  /// إعادة التحميل والتحديث
  void refresh() {
    ref.invalidateSelf();
  }
}

final notificationHistoryProvider =
    NotifierProvider<NotificationHistoryNotifier, List<AppNotificationItem>>(
      NotificationHistoryNotifier.new,
    );

final unreadNotificationsCountProvider = Provider<int>((ref) {
  final now = DateTime.now();
  final items = ref.watch(notificationHistoryProvider);
  // الإشعارات المجدولة المستقبلية (أذان اليوم/الغد) لا تُحتسب قبل حلول
  // وقتها كأنها وصلت فعلاً (بند ٤-١).
  return items.where((e) => !e.isRead && !e.timestamp.isAfter(now)).length;
});

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/text/time_format.dart';

/// وحدة الحفظ اليومي التي يختارها المستخدم لخطته الزمنية.
enum HifzScheduleUnit { pages, ayahs }

/// بيانات الخطة الزمنية لحفظ نطاق من القرآن الكريم (مدة محددة + ورد يومي محسوب).
class HifzPlanScheduleMeta {
  const HifzPlanScheduleMeta({
    required this.planId,
    required this.unit,
    required this.targetDays,
    required this.dailyQuota,
    required this.totalPages,
    required this.totalAyahs,
    this.dailyReminderEnabled = true,
    this.reminderHour,
    this.reminderMinute = 0,
  });

  final int planId;
  final HifzScheduleUnit unit;
  final int targetDays;
  final double dailyQuota;
  final int totalPages;
  final int totalAyahs;
  final bool dailyReminderEnabled;
  final int? reminderHour;
  final int reminderMinute;

  int get totalInUnit =>
      unit == HifzScheduleUnit.pages ? totalPages : totalAyahs;

  /// حساب الحصة اليومية المطلوبة عند اختيار المدة بالأيام.
  static double computeDailyQuota({
    required int totalCount,
    required int targetDays,
  }) {
    if (totalCount <= 0 || targetDays <= 0) return 1;
    return totalCount / targetDays;
  }

  /// حساب عدد الأيام اللازمة عند تحديد مقدار يومي.
  static int computeDaysForQuota({
    required int totalCount,
    required double dailyQuota,
  }) {
    if (totalCount <= 0 || dailyQuota <= 0) return 1;
    return (totalCount / dailyQuota).ceil().clamp(1, 3650);
  }

  String get dailyQuotaLabel {
    if (unit == HifzScheduleUnit.ayahs) {
      final count = dailyQuota.ceil().clamp(1, totalAyahs > 0 ? totalAyahs : 6236);
      return '${toArabicDigits(count)} ${count == 1 ? 'آية' : (count <= 10 ? 'آيات' : 'آية')} يومياً';
    }
    if ((dailyQuota - 1.0).abs() < 0.08) {
      return 'صفحة واحدة يومياً';
    }
    if ((dailyQuota - 0.5).abs() < 0.08) {
      return 'نصف صفحة يومياً';
    }
    if ((dailyQuota - dailyQuota.roundToDouble()).abs() < 0.08) {
      final whole = dailyQuota.round();
      return '${toArabicDigits(whole)} ${whole <= 10 ? 'صفحات' : 'صفحة'} يومياً';
    }
    final formatted = dailyQuota.toStringAsFixed(1);
    return '${toArabicDigits(formatted)} صفحة يومياً';
  }

  /// نص توضيحي مختصر يعرض القيمة المكافئة بالوحدة الأخرى (صفحات / آيات).
  String get equivalentLabel {
    if (unit == HifzScheduleUnit.pages) {
      final approxAyahs = (totalAyahs / targetDays).ceil().clamp(1, 999);
      return 'يعادل تقريباً ${toArabicDigits(approxAyahs)} ${approxAyahs <= 10 ? 'آيات' : 'آية'} باليوم';
    }
    final approxPages = totalPages / targetDays;
    final formatted = approxPages < 0.1 ? '٠.١' : toArabicDigits(approxPages.toStringAsFixed(1));
    return 'يعادل تقريباً $formatted صفحة باليوم';
  }

  int remainingDaysFrom(DateTime createdAt, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final startDay = DateTime(createdAt.year, createdAt.month, createdAt.day);
    final today = DateTime(current.year, current.month, current.day);
    final elapsed = today.difference(startDay).inDays.clamp(0, targetDays);
    return (targetDays - elapsed).clamp(0, targetDays);
  }

  DateTime expectedEndDate(DateTime createdAt) =>
      DateTime(createdAt.year, createdAt.month, createdAt.day)
          .add(Duration(days: targetDays));

  Map<String, dynamic> toJson() => {
        'planId': planId,
        'unit': unit.name,
        'targetDays': targetDays,
        'dailyQuota': dailyQuota,
        'totalPages': totalPages,
        'totalAyahs': totalAyahs,
        'dailyReminderEnabled': dailyReminderEnabled,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
      };

  static HifzPlanScheduleMeta? fromJson(Map<String, dynamic> json) {
    final planId = (json['planId'] as num?)?.toInt();
    final targetDays = (json['targetDays'] as num?)?.toInt();
    final dailyQuota = (json['dailyQuota'] as num?)?.toDouble();
    final totalPages = (json['totalPages'] as num?)?.toInt();
    final totalAyahs = (json['totalAyahs'] as num?)?.toInt();
    if (planId == null ||
        targetDays == null ||
        dailyQuota == null ||
        totalPages == null ||
        totalAyahs == null) {
      return null;
    }
    final unitName = json['unit'] as String?;
    return HifzPlanScheduleMeta(
      planId: planId,
      unit: unitName == HifzScheduleUnit.pages.name
          ? HifzScheduleUnit.pages
          : HifzScheduleUnit.ayahs,
      targetDays: targetDays,
      dailyQuota: dailyQuota,
      totalPages: totalPages,
      totalAyahs: totalAyahs,
      dailyReminderEnabled: json['dailyReminderEnabled'] as bool? ?? true,
      reminderHour: (json['reminderHour'] as num?)?.toInt(),
      reminderMinute: (json['reminderMinute'] as num?)?.toInt() ?? 0,
    );
  }
}

/// مخزن محلي خفيف لجدولة كل خطة حفظ (`hifz_plan_meta_<planId>`).
class HifzScheduleStore {
  static const _prefix = 'hifz_plan_meta_';

  static String keyFor(int planId) => '$_prefix$planId';

  static Future<void> save(HifzPlanScheduleMeta meta) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(keyFor(meta.planId), jsonEncode(meta.toJson()));
  }

  static Future<HifzPlanScheduleMeta?> load(int planId) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(keyFor(planId));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return HifzPlanScheduleMeta.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> delete(int planId) async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(keyFor(planId));
  }
}

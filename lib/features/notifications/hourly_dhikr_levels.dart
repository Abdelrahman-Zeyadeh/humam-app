/// مستويات تكرار إشعارات «أذكار وأدعية دورية» — ثلاث درجات واضحة بدل قائمة
/// الفواصل الطويلة السابقة (١٥/٣٠/٤٥ دقيقة…٤ ساعات).
///
/// الفاصل بالدقائق يبقى مصدر الحقيقة الوحيد، ويُخزَّن في نفس مفتاح
/// `hourly_dhikr_interval_minutes` القديم — فلا مفتاح جديد ولا هجرة بيانات.
/// أي قيمة قديمة غير مطابقة (٤٥/١٢٠/١٨٠/٢٤٠) تُطبَّع لأقرب مستوى عند أول
/// فتح لإعدادات التذكير (راجع `HourlyDhikrSection`).
enum HourlyDhikrLevel {
  light(minutes: 60, label: 'خفيف', perHourLabel: '١ في الساعة'),
  medium(minutes: 30, label: 'متوسط', perHourLabel: '٢ في الساعة'),
  intensive(minutes: 15, label: 'مكثف', perHourLabel: '٤ في الساعة');

  const HourlyDhikrLevel({
    required this.minutes,
    required this.label,
    required this.perHourLabel,
  });

  final int minutes;
  final String label;
  final String perHourLabel;

  /// عدد الإشعارات في الساعة الواحدة لهذا المستوى.
  int get notificationsPerHour => 60 ~/ minutes;

  /// المستوى المطابق تماماً للفاصل، أو `null` لقيمة قديمة غير معروفة.
  static HourlyDhikrLevel? exactForMinutes(int minutes) {
    for (final level in values) {
      if (level.minutes == minutes) return level;
    }
    return null;
  }

  /// أقرب مستوى لفاصل محفوظ من الواجهة القديمة. التعادل (٤٥ دقيقة بين
  /// الخفيف والمتوسط) يُحسم للخفيف — إشعارات أقل ألطف على المستخدم.
  static HourlyDhikrLevel nearestForMinutes(int minutes) {
    var best = light;
    var bestDelta = (minutes - light.minutes).abs();
    for (final level in values.skip(1)) {
      final delta = (minutes - level.minutes).abs();
      if (delta < bestDelta) {
        best = level;
        bestDelta = delta;
      }
    }
    return best;
  }

  /// عدد الإشعارات اليومي التقريبي ضمن نافذة `[startHour]..[endHour]` —
  /// نفس حساب الجدولة في `AdhanNotificationService.rescheduleHourlyDhikr`:
  /// النهاية شاملة (٢٣ تعني حتى ٢٣:٥٩).
  int dailyNotificationCount({required int startHour, required int endHour}) {
    final windowMinutes = (endHour - startHour) * 60 + 59;
    if (windowMinutes < 0) return 0;
    return windowMinutes ~/ minutes + 1;
  }
}

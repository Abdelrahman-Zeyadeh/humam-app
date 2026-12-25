/// نمط عرض الأرقام الموحّد في واجهة التطبيق.
/// الافتراضي [western] (0-9) لوضوح القراءة وتفادي ظهور الصفر المشرقي `٠`
/// كنقطة صغيرة في خط `IBMPlexSansArabic` ومنع خلط النمطين في نفس الشاشة.
enum AppNumeralStyle { western, eastern }

AppNumeralStyle appNumeralStyle = AppNumeralStyle.western;

/// تنسيق وقت عربي "12:30 م" (12 ساعة + ص/م).
String formatTimeOfDay(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final period = hour < 12 ? 'ص' : 'م';
  final m = minute.toString().padLeft(2, '0');
  return '${toArabicDigits(h12)}:${toArabicDigits(m)} $period';
}

/// تنسيق الأرقام وفق النمط الموحّد للتطبيق (`appNumeralStyle`).
/// عند اختيار [AppNumeralStyle.eastern] تُحوَّل إلى الأرقام المشرقية (٠-٩).
String toArabicDigits(dynamic input) {
  final str = input.toString();
  if (appNumeralStyle == AppNumeralStyle.western) return str;
  final buf = StringBuffer();
  for (var i = 0; i < str.length; i++) {
    final code = str.codeUnitAt(i);
    if (code >= 48 && code <= 57) {
      buf.writeCharCode(0x0660 + (code - 48));
    } else {
      buf.writeCharCode(code);
    }
  }
  return buf.toString();
}

/// تنسيق الوقت بالأرقام الموحّدة للتطبيق: "5:20 م" أو "12:05 ص".
String formatTimeOfDayArabic(int hour, int minute, {bool showPeriod = true}) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final period = hour < 12 ? 'ص' : 'م';
  final m = minute.toString().padLeft(2, '0');
  final timeStr = '${toArabicDigits(h12)}:${toArabicDigits(m)}';
  return showPeriod ? '$timeStr $period' : timeStr;
}

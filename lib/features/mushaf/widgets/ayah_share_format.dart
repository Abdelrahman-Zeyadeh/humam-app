export '../../../core/text/time_format.dart' show toArabicDigits;

/// الاسم المعروض لكتاب التفسير المختار (أو "بدون تفسير" حين لا يوجد اختيار).
String tafsirDisplayName(String key) {
  switch (key) {
    case 'mukhtasar':
      return 'تفسير المختصر';
    case 'saadi':
      return 'تفسير السعدي';
    case 'muyassar':
      return 'التفسير الميسر';
    case 'jalalayn':
      return 'تفسير الجلالين';
    case 'asbab':
      return 'أسباب النزول';
    case 'en_sahih':
      return 'English (Sahih)';
    default:
      return 'بدون تفسير';
  }
}

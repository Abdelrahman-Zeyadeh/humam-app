/// تطبيع نص البحث العربي. **يجب** أن يُطبَّق بالضبط بنفس منطق
/// `tools/build_quran_db.py` (الدالة `normalize_search_text`) — أي اختلاف
/// بينهما يكسر البحث لأن الفهرس `fts_ayahs` مبنيّ بمنطق بايثون.
library;

// نطاق التشكيل وعلامات الضبط الموسعة (بما فيها التنوين القرآني 08F0-08F2 وعلامات الضبط)
final RegExp _diacriticsExceptDagger = RegExp(
  r'[\u0610-\u061A\u064B-\u065F\u06D6-\u06ED\u08F0-\u08F2]',
);

/// يحذف التشكيل وعلامات الضبط القرآنية، ويوحّد الحروف المتشابهة رسماً
/// (أإآٱ → ا، ة → ه، ى → ي)، ويعالج الألف الخنجرية العثمانية
/// لمطابقة نص البحث `text_search` بقاعدة البيانات سواء كُتب قياسياً أو عثمانياً.
String normalizeArabicSearch(String input) {
  var text = input;

  // 1. دمج وتوحيد الهمزات المنفصلة
  text = text.replaceAll('\u0627\u0654', 'ا').replaceAll('\u0627\u0655', 'ا');
  text = text.replaceAll('\u064A\u0654', 'ئ').replaceAll('\u0649\u0654', 'ئ').replaceAll('\u0640\u0654', 'ئ');
  text = text.replaceAll('\u0648\u0654', 'ؤ');
  text = text.replaceAll('\u06E7', 'ي'); // ياء إبراهيم الصغيرة بسورة البقرة

  // 2. حذف التشكيل والرموز عدا الألف الخنجرية
  text = text.replaceAll(_diacriticsExceptDagger, '');
  text = text.replaceAll('ـ', ''); // تطويل

  // 3. الواو الحاملة للألف الخنجرية (الصلاة، الزكاة، الحياة، الربا...)
  text = text.replaceAll('وٰة', 'اة');
  text = text.replaceAll('ربوٰ', 'ربا');

  // 4. أسماء الإشارة والكلمات التي لا يُكتب فيها ألف إملائياً
  text = text.replaceAllMapped(RegExp(r'هٰ(ذ[اهيك])'), (m) => 'ه${m[1]}');
  text = text.replaceAllMapped(RegExp(r'هٰ(ؤ[للا])'), (m) => 'ه${m[1]}');
  text = text.replaceAllMapped(RegExp(r'ذٰ(ل[ككم])'), (m) => 'ذ${m[1]}');
  text = text.replaceAllMapped(RegExp(r'كذٰ(ل[ككم])'), (m) => 'كذ${m[1]}');
  text = text.replaceAllMapped(RegExp(r'ولٰ(ك[نن])'), (m) => 'ول${m[1]}');
  text = text.replaceAllMapped(RegExp(r'لٰ(ك[نن])'), (m) => 'ل${m[1]}');
  text = text.replaceAllMapped(RegExp(r'اولٰ(ئ[ككم])'), (m) => 'اول${m[1]}');
  text = text.replaceAllMapped(RegExp(r'فاولٰ(ئ[ككم])'), (m) => 'فاول${m[1]}');
  text = text.replaceAll('رحمٰن', 'رحمن');
  text = text.replaceAll('الٰه', 'اله');

  // 5. ياء / ألف مقصورة في أواخر الكلمات
  text = text.replaceAll(RegExp(r'[ىي]ٰ'), 'ي');

  // 6. سائر الألفات الخنجرية تُستبدل بألف عادية (مالك، الصراط، العالمين، السماوات...)
  text = text.replaceAll('ٰ', 'ا');

  // 7. همزة منفصلة متبوعة بألف (ءامنوا -> امنوا، ءايات -> ايات)
  text = text.replaceAll(RegExp(r'ءا'), 'ا');

  // 8. توحيد الحروف الشائعة
  text = text.replaceAll(RegExp(r'[آأإٱ]'), 'ا');
  text = text.replaceAll('ة', 'ه');
  text = text.replaceAll('ى', 'ي');

  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// يفحص إن كانت الكلمة في المصحف تطابق رمز بحث معيّن (مع مراعاة الألف الخنجرية
/// وبدائل الرسم العثماني والقياسي كـ مالك/ملك، ابراهيم/ابرهيم، العالمين/العلمين،
/// السماوات/السموات، الصلاة/الصلوة، والبادئات كـ و/ف).
bool isQuranWordMatch(String rawWord, String queryToken) {
  final normWord = normalizeArabicSearch(rawWord);
  final normToken = normalizeArabicSearch(queryToken);

  if (normWord.isEmpty || normToken.isEmpty) return false;
  if (normWord == normToken || normWord.contains(normToken)) return true;

  // تطابق بدون ألف (يعالج كل حالات الألف الخنجرية العثمانية: مالك/ملك، ابراهيم/ابرهيم...)
  final wordNoAlif = normWord.replaceAll('ا', '');
  final tokenNoAlif = normToken.replaceAll('ا', '');
  if (wordNoAlif.isNotEmpty && wordNoAlif == tokenNoAlif) return true;

  // بدائل خاصة متكافئة:
  if ((normWord == 'الرحمن' && normToken == 'الرحمان') ||
      (normWord == 'الرحمان' && normToken == 'الرحمن')) {
    return true;
  }
  if ((normWord == 'داود' && normToken == 'داوود') ||
      (normWord == 'داوود' && normToken == 'داود')) {
    return true;
  }
  if (normWord == 'الصلاه' && (normToken == 'الصلوه' || normToken == 'الصلوة')) {
    return true;
  }

  // تجريد واو أو فاء العطف من الكلمة إن كانت متصلة:
  if ((normWord.startsWith('و') || normWord.startsWith('ف')) && normWord.length >= 4) {
    final baseWord = normWord.substring(1);
    if (baseWord == normToken || baseWord.contains(normToken)) return true;
    final baseNoAlif = baseWord.replaceAll('ا', '');
    if (baseNoAlif.isNotEmpty && baseNoAlif == tokenNoAlif) return true;
  }

  return false;
}

/// نطاق علامات الضبط القرآنية الخاصة فقط (ۖ-ۭ، أي U+06D6–U+06ED: علامات وقف/سكتة/رأس آية...)
final RegExp _quranicAnnotationMarksOnly = RegExp('[ۖ-ۭ]');

/// يحذف **علامات الضبط القرآنية الخاصة فقط** ([_quranicAnnotationMarksOnly])
/// ويحوّل التنوين والسكون القرآني التتابعي إلى تشكيل قياسي متوافق مع كافة الخطوط،
/// ويزيل أي مسافات خاطئة بين التنوين وحرف الألف/الياء التابع له، بلا لمس أي حرف
/// من حروف الكلمة القرآنية.
String stripQuranicMarksForDisplay(String input) {
  var text = input.replaceAll(_quranicAnnotationMarksOnly, '');
  // إزالة أي مدات عثمانية طافية (U+0653) قد تكسر تشبيك الهمزات في الخطوط القياسية
  text = text.replaceAll('\u0653', '');
  // إزالة علامات السكت والوقف والرموز القرآنية الإضافية (سكت، صلة، قلى، صفر مستدير/مستطيل، ميم صغيرة)
  text = text.replaceAll(RegExp(r'[\u06DF\u06E0\u06E2\u06EA-\u06ED\u0615-\u061A]'), '');
  // إزالة أي مسافات عارضة بين تنوين الفتح حصراً (\u064B/\u08F0) وحرف الألف/الياء التابع لنفس الكلمة
  text = text.replaceAllMapped(
    RegExp(r'([\u064B\u08F0])\s+([اى][ۖ-ۭ]?)(?=\s|$|[\u2000-\u200F])'),
    (m) => '${m[1]}${m[2]}',
  );
  // تحويل التنوين التتابعي القرآني والسكون لرسم قياسي تدعمه كل الخطوط
  text = text.replaceAll('\u08F0', '\u064B'); // فتحتان
  text = text.replaceAll('\u08F1', '\u064C'); // ضمتان
  text = text.replaceAll('\u08F2', '\u064D'); // كسرتان
  text = text.replaceAll('\u06E1', '\u0652'); // رأس خاء صغيرة -> سكون قياسي
  return text.trim();
}

/// تنظيف وتنسيق النص القرآني للعرض بالنصوص القياسية (بطاقات التطبيق والودجت):
/// 1. عدم تغيير أو إضافة أي حرف إطلاقاً (منع تحويل به إلى بهي أو له إلى لهو).
/// 2. تحويل التنوين والسكون القرآني العثماني إلى تشكيل قياسي 100%.
/// 3. إزالة رموز الوقف والسكت والصلة العثمانية الطافية التي تسبب دوائر منقطة.
String formatAyahForWidgetDisplay(String input) {
  var text = input.trim();

  // تحويل التنوين القرآني التتابعي والسكون لرسم قياسي تدعمه كافة الخطوط
  text = text.replaceAll('\u08F0', '\u064B'); // فتحتان
  text = text.replaceAll('\u08F1', '\u064C'); // ضمتان
  text = text.replaceAll('\u08F2', '\u064D'); // كسرتان
  text = text.replaceAll('\u06E1', '\u0652'); // سكون

  // 6. إزالة أي علامات وقف وسكت ورموز طافية عثمانية تسبب دوائر منقطة
  text = text.replaceAll(RegExp(r'[\u06DF\u06E0\u06E2\u06D6-\u06ED\u0653\u0615-\u061A]'), '');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();

  // 7. التقليم الذكي عند آخر كلمة كاملة لحساب الحروف الحقيقية (بدون التشكيل)
  final plainText = text.replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '');

  if (plainText.length > 140) {
    final words = text.split(' ');
    var currentPlainLength = 0;
    final resultWords = <String>[];

    for (final w in words) {
      final wPlain = w.replaceAll(RegExp(r'[\u064B-\u0652\u0670]'), '');
      if (currentPlainLength + wPlain.length > 140) {
        break;
      }
      resultWords.add(w);
      currentPlainLength += wPlain.length + 1;
    }

    if (resultWords.length < words.length) {
      text = '${resultWords.join(' ')}...';
    } else {
      text = resultWords.join(' ');
    }
  }

  if (!text.startsWith('﴿') && !text.startsWith('«')) {
    text = '﴿ $text ﴾';
  }

  return text;
}

/// ينظّف اسم السورة للعرض، ويزيل أي مدات أو تطويل أو علامات ضبط قد تفصل الهمزة عن النبرة في خطوط النسخ.
String sanitizeSurahNameForDisplay(String name) {
  var text = name.replaceAll('\u0653', '');
  text = text.replaceAll('ـ', '');
  text = text.replaceAll('المَـاۤئِدَةِ', 'المَائِدَةِ');
  text = text.replaceAll('المَـائِدَةِ', 'المَائِدَةِ');
  text = text.replaceAll('المـائدة', 'المائدة');
  text = text.replaceAll('الماۤئدة', 'المائدة');
  text = stripQuranicMarksForDisplay(text);
  return text;
}

/// اسم السورة المختصر بدون بادئة "سورة" لشريط الهوية العلوي (مثل "الأَنْعَام"، "المَائِدَة")
String surahShortName(String full) {
  var s = sanitizeSurahNameForDisplay(full);
  return s.replaceFirst(RegExp(r'^سُ?و?ْ?رَ?ةُ?\s*'), '').trim();
}



/// يُزيل أي بقايا بسملة قد تلتصق خطأً بالآية الأولى لأي سورة عدا الفاتحة
String cleanAyahTextForDisplay(String text, {int? surah, int? ayah}) {
  var t = text.trim();
  if (surah != null && surah > 1 && ayah == 1) {
    t = t.replaceFirst(RegExp(r'^[؀-ۿ\s]*?(?:الرَّحِيمِ|ٱلرَّحِيمِ)\s*'), '');
  }
  return t;
}

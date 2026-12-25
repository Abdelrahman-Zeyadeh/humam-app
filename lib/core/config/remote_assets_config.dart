import '../../features/mushaf/mushaf_settings.dart' show MushafFontEdition;

/// رابط استضافة ملفات الأرشيف المضغوطة (.zip) لخطوط صفحات المصحف
/// (V1 / V2 / V4 Tajweed) — GitHub Releases بمستودع `humam-app`، الإصدار `fonts-v1`.
String kFontsZipBaseUrl =
    'https://github.com/Abdelrahman-Zeyadeh/humam-app/releases/download/fonts-v1';

String fontZipDownloadUrl(MushafFontEdition edition) => switch (edition) {
      MushafFontEdition.v2 => '$kFontsZipBaseUrl/mushaf_v2_pages.zip',
      MushafFontEdition.v4Tajweed => '$kFontsZipBaseUrl/mushaf_v4_tajweed_fonts.zip',
      MushafFontEdition.v1 => '$kFontsZipBaseUrl/qcf-v1-fonts.zip',
    };

/// روابط التحميل الفردي للصفحات القديمة (محتفظ بها للتوافق مع الاختبارات)
String kFontsBaseUrl =
    'https://github.com/Abdelrahman-Zeyadeh/humam-app-assets/releases/download/v1';

String fontDownloadUrl(int page) => '$kFontsBaseUrl/p$page.ttf';

/// رابط استضافة خطوط صفحات مصحف QCF V1 (طبعة 1405هـ) — من مستودع
/// `fadihittih/quran-center-mushaf-assets` (رابط Raw GitHub مباشر).
String kFontsV1BaseUrl =
    'https://raw.githubusercontent.com/fadihittih/quran-center-mushaf-assets/main/fonts';

String fontV1DownloadUrl(int page) {
  final pad = page.toString().padLeft(3, '0');
  return '$kFontsV1BaseUrl/QCF_P$pad.TTF';
}

/// رابط استضافة خطوط صفحات مصحف QCF V4 Tajweed (طبعة ١٤٤١هـ)
String kFontsV4TajweedBaseUrl =
    'https://github.com/Abdelrahman-Zeyadeh/humam-app-assets/releases/download/mushaf-fonts-v4-tajweed-v1';

String fontV4TajweedDownloadUrl(int page) => '$kFontsV4TajweedBaseUrl/p$page.ttf';

/// رابط استضافة كتب الأحاديث المضغوطة (`.db.zip`). GitHub Releases،
/// مستودع `humam-app`، وسم `hadith-v1`.
const String kHadithBooksBaseUrl =
    'https://github.com/Abdelrahman-Zeyadeh/humam-app/releases/download/hadith-v1';

String hadithBookDownloadUrl(String bookKey) => '$kHadithBooksBaseUrl/$bookKey.db.zip';

/// رابط استضافة إصدارات التفسير/الإعراب/معاني الكلمات المضغوطة (`.db.zip`).
/// GitHub Releases، مستودع `humam-app`، وسم `Tafsir-v1`.
const String kTafsirEditionsBaseUrl =
    'https://github.com/Abdelrahman-Zeyadeh/humam-app/releases/download/Tafsir-v1';

String tafsirEditionDownloadUrl(String editionKey) => '$kTafsirEditionsBaseUrl/tafsir_$editionKey.db.zip';

/// رابط استضافة أصوات الأذان غير الافتراضية (تُحمَّل عند الطلب لتقليل حجم الـ APK).
/// GitHub Releases، مستودع `humam-app`، وسم `adhan-v1`.
const String kAdhanVoicesBaseUrl =
    'https://github.com/Abdelrahman-Zeyadeh/humam-app/releases/download/adhan-v1';

String adhanVoiceDownloadUrl(String fileName) => '$kAdhanVoicesBaseUrl/$fileName';

/// رابط استضافة نموذج التسميع الصوتي المحلي (`tarteel-ai/whisper-base-ar-quran`
/// و`whisper-tiny-ar-quran` بصيغة `sherpa-onnx` int8، ترخيص Apache-2.0) —
/// يُحمَّل لمرة واحدة عند الطلب عبر `download_helper.dart` ويُشغَّل محلياً بلا إنترنت.
const String kQuranAsrModelBaseUrl =
    'https://huggingface.co/Synthesium/quran-whisper-sherpa-onnx/resolve/main';

String quranAsrModelFileUrl(String fileName) => '$kQuranAsrModelBaseUrl/$fileName';



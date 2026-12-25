/// كتالوج ثابت لإصدارات التفسير والإعراب ومعاني الكلمات — **كلها تنزيل حسب الحاجة عبر GitHub Releases**
class TafsirEditionCatalogEntry {
  const TafsirEditionCatalogEntry({
    required this.key,
    required this.nameAr,
    required this.embedded,
    this.approxDownloadBytes = 0,
    this.category = 'tafsir',
    this.coverageNote,
  });

  final String key;
  final String nameAr;
  final bool embedded;
  final int approxDownloadBytes;
  final String category; // 'tafsir' | 'irab' | 'words'

  /// ملاحظة تنبّه المستخدم **قبل** التنزيل أن هذا الإصدار لا يغطي القرآن
  /// كاملاً — null يعني تغطية كاملة (٦٢٣٦ آية). بلا هذا التنويه يفاجأ
  /// المستخدم بآية "بلا تفسير" ويظنّها عطلاً بالتطبيق بدل نقص أصلي بمصدر
  /// التفسير نفسه (المؤلف توفي قبل إكماله).
  final String? coverageNote;
}

const Set<String> kEmbeddedTafsirEditions = {};

const List<TafsirEditionCatalogEntry> kTafsirEditionCatalog = [
  // المختصرات والمعاصرة — تحقّق فعلي من متوسط طول الشرح لكل آية بمحتوى
  // الملفات المبنية محلياً (لا حجم الملف، مضلِّل هون: تشفير/فهرسة مختلفة
  // بين الملفات تغيّر الحجم بلا علاقة بطول النص الفعلي) — الثلاثة هون
  // فعلاً بين ٣٠-٤٣ كلمة/آية بالمتوسط، فجوة واضحة عن "المتوسطات" التالية.
  TafsirEditionCatalogEntry(
    key: 'mukhtasar',
    nameAr: 'المختصر في التفسير',
    embedded: false,
    approxDownloadBytes: 597000,
  ),
  TafsirEditionCatalogEntry(
    key: 'jalalayn',
    nameAr: 'الجلالين',
    embedded: false,
    approxDownloadBytes: 629000,
  ),
  TafsirEditionCatalogEntry(
    key: 'muyassar',
    nameAr: 'الميسر',
    embedded: false,
    approxDownloadBytes: 692000,
  ),

  // المتوسطات والإيمانية — ٤٠٣-٥٦٠ كلمة/آية بالمتوسط (تحقّق فعلي، لا تقدير)
  TafsirEditionCatalogEntry(
    key: 'saadi',
    nameAr: 'السعدي',
    embedded: false,
    approxDownloadBytes: 4477000,
  ),
  TafsirEditionCatalogEntry(
    key: 'adwaa',
    nameAr: 'أضواء البيان (الشنقيطي)',
    embedded: false,
    approxDownloadBytes: 3743000,
    coverageNote: 'توفي الشنقيطي رحمه الله قبل إكماله — يغطي نحو ٣٧٪ من '
        'القرآن فقط (حتى قرابة سورة المجادلة)، فبعض الآيات بلا تفسير هون.',
  ),
  TafsirEditionCatalogEntry(
    key: 'baghawi',
    nameAr: 'البغوي (معالم التنزيل)',
    embedded: false,
    approxDownloadBytes: 4268000,
  ),

  // أمهات التفاسير المطولة
  TafsirEditionCatalogEntry(
    key: 'uthaymeen',
    nameAr: 'تفسير ابن عثيمين',
    embedded: false,
    approxDownloadBytes: 33750000,
    coverageNote: 'مُفرَّغ من دروسه رحمه الله، ولم يكمل تفسير القرآن كاملاً '
        '— يغطي نحو ٥٥٪ منه فقط (٣٤٥٦ من ٦٢٣٦ آية)، فبعض الآيات بلا تفسير هون.',
  ),
  TafsirEditionCatalogEntry(
    key: 'ibnkathir',
    nameAr: 'ابن كثير (تفسير القرآن العظيم)',
    embedded: false,
    approxDownloadBytes: 10390000,
  ),
  TafsirEditionCatalogEntry(
    key: 'tabari',
    nameAr: 'الطبري (جامع البيان)',
    embedded: false,
    approxDownloadBytes: 9531000,
  ),
  TafsirEditionCatalogEntry(
    key: 'qurtubi',
    nameAr: 'القرطبي (الجامع لأحكام القرآن)',
    embedded: false,
    approxDownloadBytes: 12268000,
  ),
  TafsirEditionCatalogEntry(
    key: 'aysar_al_tafasir',
    nameAr: 'أيسر التفاسير (الجزائري)',
    embedded: false,
    approxDownloadBytes: 2388664,
  ),
  TafsirEditionCatalogEntry(
    key: 'tadabbur_amal',
    nameAr: 'القرآن تدبر وعمل',
    embedded: false,
    approxDownloadBytes: 1734964,
  ),
  TafsirEditionCatalogEntry(
    key: 'zad_al_masir',
    nameAr: 'زاد المسير (ابن الجوزي)',
    embedded: false,
    approxDownloadBytes: 3426053,
  ),
  TafsirEditionCatalogEntry(
    key: 'fath_al_qadir',
    nameAr: 'فتح القدير (الشوكاني)',
    embedded: false,
    approxDownloadBytes: 23591777,
  ),
  TafsirEditionCatalogEntry(
    key: 'ma_thoor',
    nameAr: 'موسوعة التفسير المأثور (مركز تفسير)',
    embedded: false,
    approxDownloadBytes: 11535225,
  ),
  TafsirEditionCatalogEntry(
    key: 'ibn_abi_hatim',
    nameAr: 'تفسير ابن أبي حاتم',
    embedded: false,
    approxDownloadBytes: 1749545,
    coverageNote: 'تغطية جزئية من المصدر الأصلي (نحو ٣٥٪ من آيات القرآن — ٢٢١١ آية).',
  ),
  TafsirEditionCatalogEntry(
    key: 'ibn_al_qayyim',
    nameAr: 'التفسير القيّم (ابن القيم)',
    embedded: false,
    approxDownloadBytes: 6611819,
    coverageNote: 'تفسير منتقى من مؤلفات ابن القيم رحمه الله (نحو ٣٣٪ من آيات القرآن — ٢٠٦٤ آية).',
  ),

  // إعراب القرآن الكريم
  TafsirEditionCatalogEntry(
    key: 'irab_jadwal',
    nameAr: 'الجدول في إعراب القرآن (محمود صافي)',
    embedded: false,
    approxDownloadBytes: 2695000,
    category: 'irab',
  ),
  TafsirEditionCatalogEntry(
    key: 'irab_darwish',
    nameAr: 'إعراب القرآن وبيانه (محيي الدين درويش)',
    embedded: false,
    approxDownloadBytes: 5390000,
    category: 'irab',
  ),
  TafsirEditionCatalogEntry(
    key: 'irab_muyassar',
    nameAr: 'الإعراب الميسر للقرآن الكريم',
    embedded: false,
    approxDownloadBytes: 1174000,
    category: 'irab',
  ),

  // معاني الكلمات وغريب القرآن
  TafsirEditionCatalogEntry(
    key: 'words_meanings',
    nameAr: 'معاني الكلمات وغريب القرآن',
    embedded: false,
    approxDownloadBytes: 367000,
    category: 'words',
  ),
  TafsirEditionCatalogEntry(
    key: 'seraj_gharib',
    nameAr: 'السراج في بيان غريب القرآن (الخضيري)',
    embedded: false,
    approxDownloadBytes: 179635,
    category: 'words',
  ),
];

TafsirEditionCatalogEntry tafsirEditionCatalogByKey(String key) =>
    kTafsirEditionCatalog.firstWhere(
      (e) => e.key == key,
      orElse: () => throw StateError('إصدار تفسير غير معروف: $key'),
    );

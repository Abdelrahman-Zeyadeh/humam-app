/// كتالوج ثابت لكل كتب الأحاديث التسعة — مصدر الحقيقة الوحيد لقائمتها
/// بشاشة `hadith_books_screen.dart`، **قبل** معرفة أي كتاب منزَّل فعلياً.
/// الأسماء والمعرّفات والأعداد نفسها من `hadith_books`/`hadiths` الأصلية
/// (راجع `tools/split_hadith_shards.py`) — ثابتة تماماً (لا تتغيّر إلا
/// ببناء قاعدة بيانات جديد)، فتضمينها هنا حرفياً أبسط وأرخص من استعلام
/// قاعدة بيانات لكل كتاب غير منزَّل أصلاً (لا يوجد ملف نقرأ منه بعد).
enum HadithBookCategory {
  all('الكل'),
  sahih('الصحيحان'),
  sunan('السنن'),
  muwatta('الموطأ والمسانيد'),
  forty('الأربعينيات'),
  selected('جوامع ومختارات');

  const HadithBookCategory(this.label);
  final String label;
}

class HadithBookCatalogEntry {
  const HadithBookCatalogEntry({
    required this.id,
    required this.key,
    required this.nameAr,
    required this.hadithCount,
    required this.embedded,
    this.approxDownloadBytes = 0,
    this.authorAr = '',
    this.authorDeath = '',
    this.category = HadithBookCategory.all,
    this.description = '',
  });

  final int id;
  final String key;
  final String nameAr;
  final int hadithCount;

  /// `true` لكتاب مضمَّن دائماً بـ`assets/hadith/hadith.db` (لا يحتاج تنزيلاً
  /// إطلاقاً). راجع `kEmbeddedHadithBookKeys` أدناه — نفس المجموعة حرفياً.
  final bool embedded;

  /// حجم ملف الشظية تقريباً بالبايت (`tools/hadith_shards/{key}.db`) —
  /// للعرض فقط ("~١٩ ميجا")، لا يُستخدَم للتحقّق.
  final int approxDownloadBytes;

  /// اسم الإمام أو المصنّف
  final String authorAr;

  /// سنة الوفاة التاريخية المعتمدة
  final String authorDeath;

  /// تصنيف الكتاب التراثي
  final HadithBookCategory category;

  /// نبذة مختصرة عن مكانة الكتاب ومحتواه
  final String description;
}

/// مفاتيح الكتابين المضمَّنين دائماً — طابق `EMBEDDED_KEYS` بـ
/// `tools/build_hadith_db_slim.py` حرفياً لو تغيّر أحدهما.
const Set<String> kEmbeddedHadithBookKeys = {'nawawi', 'qudsi'};

const List<HadithBookCatalogEntry> kHadithBookCatalog = [
  HadithBookCatalogEntry(
    id: 1,
    key: 'bukhari',
    nameAr: 'صحيح البخاري',
    authorAr: 'الإمام البخاري',
    authorDeath: 'ت ٢٥٦ هـ',
    category: HadithBookCategory.sahih,
    description: 'الجامع المسند الصحيح المختصر، أصح كتاب بعد كتاب الله عز وجل.',
    hadithCount: 7580,
    embedded: false,
    approxDownloadBytes: 4280000,
  ),
  HadithBookCatalogEntry(
    id: 2,
    key: 'muslim',
    nameAr: 'صحيح مسلم',
    authorAr: 'الإمام مسلم النيسابوري',
    authorDeath: 'ت ٢٦١ هـ',
    category: HadithBookCategory.sahih,
    description: 'المسند الصحيح المختصر، تميز بحسن الصنعة والترتيب وطرق الحديث.',
    hadithCount: 7360,
    embedded: false,
    approxDownloadBytes: 3526000,
  ),
  HadithBookCatalogEntry(
    id: 3,
    key: 'nawawi',
    nameAr: 'الأربعون النووية',
    authorAr: 'الإمام يحيى بن شرف النووي',
    authorDeath: 'ت ٦٧٦ هـ',
    category: HadithBookCategory.forty,
    description: 'اثنان وأربعون حديثاً نبوياً تدور عليها أصول وقواعد الدين الإسلامي.',
    hadithCount: 42,
    embedded: true,
  ),
  HadithBookCatalogEntry(
    id: 4,
    key: 'abudawud',
    nameAr: 'سنن أبي داود',
    authorAr: 'الإمام أبو داود السجستاني',
    authorDeath: 'ت ٢٧٥ هـ',
    category: HadithBookCategory.sunan,
    description: 'كتاب السنن المعتمد في أحاديث الأحكام والفقه والعبادات.',
    hadithCount: 5272,
    embedded: false,
    approxDownloadBytes: 2674000,
  ),
  HadithBookCatalogEntry(
    id: 5,
    key: 'tirmidhi',
    nameAr: 'جامع الترمذي',
    authorAr: 'الإمام أبو عيسى الترمذي',
    authorDeath: 'ت ٢٧٩ هـ',
    category: HadithBookCategory.sunan,
    description: 'الجامع المختصر مع بيان درجة الحديث والعلل ومذاهب الفقهاء.',
    hadithCount: 3924,
    embedded: false,
    approxDownloadBytes: 2650000,
  ),
  HadithBookCatalogEntry(
    id: 6,
    key: 'nasai',
    nameAr: 'سنن النسائي',
    authorAr: 'الإمام أحمد بن شعيب النسائي',
    authorDeath: 'ت ٣٠٣ هـ',
    category: HadithBookCategory.sunan,
    description: 'المجتبى من السنن الصغرى، أشد كتب السنن الأربعة شرطاً وتثبتاً.',
    hadithCount: 5679,
    embedded: false,
    approxDownloadBytes: 2358000,
  ),
  HadithBookCatalogEntry(
    id: 7,
    key: 'ibnmajah',
    nameAr: 'سنن ابن ماجه',
    authorAr: 'الإمام ابن ماجه القزويني',
    authorDeath: 'ت ٢٧٣ هـ',
    category: HadithBookCategory.sunan,
    description: 'رابع كتب السنن، امتاز ببراعة التبويب وحسن الترتيب للأبواب الفقهية.',
    hadithCount: 4338,
    embedded: false,
    approxDownloadBytes: 1880000,
  ),
  HadithBookCatalogEntry(
    id: 8,
    key: 'malik',
    nameAr: 'موطأ مالك',
    authorAr: 'الإمام مالك بن أنس',
    authorDeath: 'ت ١٧٩ هـ',
    category: HadithBookCategory.muwatta,
    description: 'أقدم ديوان حديثي جامع، جمع بين حديث النبي ﷺ وفقه أهل المدينة.',
    hadithCount: 1829,
    embedded: false,
    approxDownloadBytes: 892000,
  ),
  HadithBookCatalogEntry(
    id: 9,
    key: 'qudsi',
    nameAr: 'الأربعون القدسية',
    authorAr: 'مرويات قدسية مسندة',
    authorDeath: 'عن رب العزة',
    category: HadithBookCategory.forty,
    description: 'أحاديث مسندة جليلة يرويها رسول الله ﷺ عن ربه تبارك وتعالى.',
    hadithCount: 40,
    embedded: true,
  ),
  HadithBookCatalogEntry(
    id: 10,
    key: 'ahmad',
    nameAr: 'مسند الإمام أحمد (مختارات)',
    authorAr: 'الإمام أحمد بن حنبل',
    authorDeath: 'ت ٢٤١ هـ',
    category: HadithBookCategory.muwatta,
    description: 'جزء منتقى من مسند الإمام أحمد (١٣٧٤ حديثاً من المصدر المفتوح).',
    hadithCount: 1374,
    embedded: false,
    approxDownloadBytes: 777919,
  ),
  HadithBookCatalogEntry(
    id: 11,
    key: 'darimi',
    nameAr: 'سنن الدارمي',
    authorAr: 'الإمام عبد الله بن عبد الرحمن الدارمي',
    authorDeath: 'ت ٢٥٥ هـ',
    category: HadithBookCategory.sunan,
    description: 'أحد الكتب التسعة المعتمدة، تميّز بحسن الترتيب الفقهي وجلالة الأسانيد.',
    hadithCount: 3406,
    embedded: false,
    approxDownloadBytes: 1369822,
  ),
  HadithBookCatalogEntry(
    id: 12,
    key: 'riyad',
    nameAr: 'رياض الصالحين',
    authorAr: 'الإمام يحيى بن شرف النووي',
    authorDeath: 'ت ٦٧٦ هـ',
    category: HadithBookCategory.selected,
    description: 'من أنفع كتب الحديث اليومية في الآداب والرقائق والأخلاق والعبادات.',
    hadithCount: 1896,
    embedded: false,
    approxDownloadBytes: 669841,
  ),
  HadithBookCatalogEntry(
    id: 13,
    key: 'adab',
    nameAr: 'الأدب المفرد',
    authorAr: 'الإمام البخاري',
    authorDeath: 'ت ٢٥٦ هـ',
    category: HadithBookCategory.selected,
    description: 'ديوان جامع لأحاديث البر والصلة والآداب النبوية وحسن الخلق.',
    hadithCount: 1326,
    embedded: false,
    approxDownloadBytes: 607495,
  ),
  HadithBookCatalogEntry(
    id: 14,
    key: 'bulugh',
    nameAr: 'بلوغ المرام',
    authorAr: 'الحافظ ابن حجر العسقلاني',
    authorDeath: 'ت ٨٥٢ هـ',
    category: HadithBookCategory.selected,
    description: 'عمدة أحاديث الأحكام الفقهية مع بيان درجاتها ومصادر تخريجها.',
    hadithCount: 1767,
    embedded: false,
    approxDownloadBytes: 825671,
  ),
  HadithBookCatalogEntry(
    id: 15,
    key: 'shamail',
    nameAr: 'الشمائل المحمدية',
    authorAr: 'الإمام أبو عيسى الترمذي',
    authorDeath: 'ت ٢٧٩ هـ',
    category: HadithBookCategory.selected,
    description: 'أشهر كتاب جامع في صفات النبي ﷺ الخَلقية والخُلقية وهديه اليومي.',
    hadithCount: 402,
    embedded: false,
    approxDownloadBytes: 181037,
  ),
];

HadithBookCatalogEntry hadithBookCatalogById(int id) =>
    kHadithBookCatalog.firstWhere((b) => b.id == id, orElse: () => throw StateError('كتاب أحاديث غير معروف: $id'));

HadithBookCatalogEntry hadithBookCatalogByKey(String key) => kHadithBookCatalog
    .firstWhere((b) => b.key == key, orElse: () => throw StateError('كتاب أحاديث غير معروف: $key'));

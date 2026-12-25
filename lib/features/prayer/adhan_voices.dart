import '../../core/config/remote_assets_config.dart' show adhanVoiceDownloadUrl;

/// معرّف صوت الأذان الافتراضي المدمج داخل حزمة التطبيق.
const String kDefaultBundledAdhanVoiceId = 'adhan_ibrahim_madani';

/// أصوات أذان مختارة قابلة للتفعيل بإشعارات دخول وقت الصلاة.
class AdhanVoice {
  const AdhanVoice({
    required this.id,
    required this.label,
    this.subLabel,
    this.assetPath,
    this.remoteUrl,
    this.rawResource,
    this.fileExtension = 'mp3',
  });

  final String id;
  final String label;
  final String? subLabel;
  final String? assetPath;
  final String? remoteUrl;
  final String? rawResource;
  final String fileExtension;

  bool get isSystemDefault => id == 'system';
  bool get isBundled => assetPath != null;
  String? get notificationSoundResource =>
      rawResource ?? (assetPath != null ? id : null);
}

/// قائمة المؤذنين المعتمدة في هُمَام: صوت الشيخ إبراهيم مدني هو الافتراضي
/// المدمج داخل الحزمة، وأذان الأقصى مدمج احتياطياً محلياً، وتُحمَّل بقية
/// الأصوات عند الطلب عبر `AdhanDownloadService`.
final List<AdhanVoice> kAdhanVoices = [
  const AdhanVoice(
    id: 'adhan_ibrahim_madani',
    label: 'الشيخ إبراهيم مدني',
    subLabel: 'أذان شجي خاشع بنبرة حجازية أصيلة (افتراضي مدمج)',
    assetPath: 'assets/audio/adhan/adhan_ibrahim_madani.mp3',
    rawResource: 'adhan_ibrahim_madani',
  ),
  const AdhanVoice(
    id: 'adhan_aqsa',
    label: 'أذان المسجد الأقصى المبارك',
    subLabel: 'القدس الشريف - صوت أذان خفيف مدمج',
    assetPath: 'assets/audio/adhan/adhan_aqsa.mp3',
    rawResource: 'adhan_aqsa',
  ),
  AdhanVoice(
    id: 'adhan_makkah',
    label: 'أذان الحرم المكي الشريف',
    subLabel: 'مكة المكرمة - تسجيل ندي عالي النقاوة (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_makkah.mp3'),
    rawResource: 'adhan_makkah',
  ),
  AdhanVoice(
    id: 'adhan_madinah',
    label: 'أذان المسجد النبوي الشريف',
    subLabel: 'المدينة المنورة - تسجيل خاشع ومهيب (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_madinah.mp3'),
    rawResource: 'adhan_madinah',
  ),
  AdhanVoice(
    id: 'adhan_sunbul',
    label: 'الشيخ الشاب عمر سنبل',
    subLabel: 'مؤذن المسجد النبوي الشريف - أداء حجازي ندي (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_sunbul.mp3'),
    rawResource: 'adhan_sunbul',
  ),
  AdhanVoice(
    id: 'adhan_alafasy',
    label: 'الشيخ مشاري راشد العفاسي',
    subLabel: 'أذان دولة الكويت - نبرة شجية عذبة (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_alafasy.mp3'),
    rawResource: 'adhan_alafasy',
  ),
  AdhanVoice(
    id: 'adhan_abdulbasit',
    label: 'الشيخ عبد الباسط عبد الصمد',
    subLabel: 'أذان مصر التاريخي الخالد من رحاب الأزهر (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_abdulbasit.mp3'),
    rawResource: 'adhan_abdulbasit',
  ),
  AdhanVoice(
    id: 'adhan_qatami',
    label: 'الشيخ ناصر القطامي',
    subLabel: 'أذان نجد بنبرة مؤثرة وخشوع تام (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_qatami.mp3'),
    rawResource: 'adhan_qatami',
  ),
  AdhanVoice(
    id: 'adhan_surayhi',
    label: 'الشيخ عبد المجيد السريحي',
    subLabel: 'مؤذن مسجد قباء والمسجد النبوي الشريف (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_surayhi.mp3'),
    rawResource: 'adhan_surayhi',
  ),
  AdhanVoice(
    id: 'adhan_qassas',
    label: 'الشيخ محمد بن مروان قصاص',
    subLabel: 'أذان ندي وهادئ ومريح للقلوب (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_qassas.mp3'),
    rawResource: 'adhan_qassas',
  ),
  AdhanVoice(
    id: 'adhan_saqqaf',
    label: 'الشيخ هاشم السقاف',
    subLabel: 'أذان حجازي خاشع وروحاني (تحميل عند الطلب)',
    remoteUrl: adhanVoiceDownloadUrl('adhan_saqqaf.m4a'),
    rawResource: 'adhan_saqqaf',
    fileExtension: 'm4a',
  ),
  const AdhanVoice(
    id: 'system',
    label: 'صوت الإشعار الافتراضي للنظام',
    subLabel: 'نغمة الهاتف الأساسية بدون صوت أذان',
  ),
];

/// معرّف غير معروف (صوت محذوف بنسخة سابقة، أو قيمة تالفة) يرجع لصوت
/// الإشعار الافتراضي لا لأول مؤذن بالقائمة — كان الرجوع لـ`first` يشغّل
/// أذاناً كاملاً بصوت عالٍ بدل نغمة النظام.
AdhanVoice adhanVoiceById(String id) =>
    kAdhanVoices.firstWhere((v) => v.id == id, orElse: () => kAdhanVoices.last);

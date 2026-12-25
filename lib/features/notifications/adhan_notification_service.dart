import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:hijri/hijri_calendar.dart';
import '../../core/data/user/user_database.dart';
import '../../core/data/user/user_repository.dart'
    show UserCategories, UserRepository;
import '../../core/hijri/hijri_occasions.dart' show isRamadan;
import '../prayer/adhan_voices.dart';
import '../prayer/prayer_times_service.dart';
import 'notification_history_service.dart';
import 'quiet_hours.dart';

part 'adhan_notification_handlers.dart';

const _kNotifIdBase = 9000;
const _kPreAdhanIdBase = 9050; // مدى منفصل ومستقل لمنع التداخل وإلغائه بدقة
const _kMaxScheduledPerCall = 20; // يومان × ٥ صلوات + هامش

/// معرّف القناة/اسمها لصوت أذان معيّن — قناة مستقلة لكل [AdhanVoice] لأن
/// صوت القناة بأندرويد 8+ **ثابت عند الإنشاء** ولا يتغيّر لاحقاً؛ التبديل
/// بين الأصوات فعلياً هو تبديل القناة المستخدَمة عند الجدولة، لا تعديلها.
String _adhanChannelId(String voiceId) => 'adhan_v2_ch_$voiceId';
String _adhanChannelName(String voiceId) =>
    'أذان مواقيت الصلاة — ${adhanVoiceById(voiceId).label}';

const _kQiyamChannelId = 'qiyam_reminder_ch';
const _kQiyamChannelName = 'تذكير قيام الليل';
const _kQiyamNotifIdBase = 9100; // بعيد عن مدى إشعارات الأذان (٩٠٠٠-٩٠١٩) عمداً

const _kHifzChannelId = 'hifz_reminder_ch';
const _kHifzChannelName = 'تذكير الحفظ';
const _kHifzNotifIdBase =
    9200; // بعيد عن مدى الأذان وقيام الليل (٩١٠٠-٩١٢٩) عمداً

// حديث اليوم واسم من أسماء الله الحسنى — بطلب صاحب المشروع "حديث اليوم
// بحب ينبعث كاشعار... واسماء الله الحسنى كذلك".
// **باج حقيقي مُصلَح هون**: كانا ٩٤٠٠/٩٥٠٠ أصلاً — يتصادمان فعلياً مع مدى
// متابعة "هل صليت؟" (٩٤٠٠-٩٤٩٩) ومعرّف إشعار أذكار ما بعد الصلاة (٩٥٠٠
// حرفياً) بالأسفل، فكان أي جدولة/إلغاء لأحد النظامين يمسح إشعارات
// النظام الآخر بصمت. نُقلا لمدى ١١٠٠٠+ الخالي تماماً.
const _kDailyHadithChannelId = 'daily_hadith_reminder_ch';
const _kDailyHadithChannelName = 'تذكير حديث اليوم';
const _kDailyHadithNotifIdBase = 11000;
const _kDailyNameOfAllahChannelId = 'daily_name_reminder_ch';
const _kDailyNameOfAllahChannelName = 'تذكير اسم من أسماء الله الحسنى';
const _kDailyNameOfAllahNotifIdBase = 11100;

/// عدد أيام دوران محتوى تذكيرَي قيام الليل/الحفظ — بطلب صاحب المشروع
/// "خليهن متغيرات مش ثابتات كل يوم". كل يوم إشعار مستقل بمحتوى مختلف (فهرس
/// دائري ضمن قائمة الرسائل المُمرَّرة) بدل إشعار واحد متكرر آلياً بنفس النص
/// (`matchDateTimeComponents: DateTimeComponents.time` القديمة لا تسمح
/// بتغيير المحتوى بين التكرارات). الثمن: يحتاج فتح التطبيق مرة كل ٣٠ يوماً
/// كحدّ أقصى لإعادة تعبئة الدوران (خلافاً للتكرار الأزلي القديم) — لذا
/// `main.dart` يعيد الجدولة أيضاً عند كل إقلاع تطبيق (راجع
/// `_initAdhanNotificationsInBackground`)، لا فقط عند تبديل المستخدم للإعداد
/// يدوياً.
const _kReminderRotationDays = 30;

const _kIqamahChannelId = 'iqamah_reminder_ch';
const _kIqamahChannelName = 'تنبيه وقت الإقامة';
const _kIqamahIdBase = 9350;

const _kCheckinChannelId = 'prayer_checkin_ch';
const _kCheckinChannelName = 'متابعة "هل صليت؟"';
const _kCheckinIdBase = 9400; // بعيد عن كل المدايات المستخدَمة (٩٠٠٠-٩٣٠٢)
const _kCheckinMaxSlots = 10; // يومان × ٥ صلوات — نفس حدّ `rescheduleUpcoming`
const _kCheckinMaxRepeatsPerSlot = 1; // تنبيه هادئ واحد فقط بلا إزعاج أو تكرار مزعج
const _kCheckinYesAction = 'prayer_checkin_yes';
const _kCheckinNoAction = 'prayer_checkin_no';
const _kAdhanAzkarAction = 'adhan_action_azkar';
const _kAdhanSnoozeAction = 'adhan_action_snooze_10';
const _kAdhanPayloadPrefix = 'adhan_moment|';
// تنبيه "أذكار بعد الصلاة" — كان هون قبل معرّفاً فردياً واحداً (٩٥٠٠) لإشعار
// فوري يُطلَق فقط عند ضغط "صليت"؛ صار الآن سلسلة مجدولة مسبقاً (نفس نمط
// `_kCheckinIdBase`/[_kCheckinMaxSlots]) بمعدَّل واحد لكل صلاة قادمة، مستقلة
// تماماً عن ردّ "هل صليت؟" — راجع `AdhanNotificationService.rescheduleUpcoming`
// ومعامل `postPrayerAzkarEnabled`. أبقيتها بنفس المدى القديم (٩٥٠٠+) عمداً
// (كان معرّفاً فردياً فقط، فبقي المدى بالكامل خالياً تحته).
const _kPostPrayerAzkarChannelId = 'post_prayer_azkar_ch';
const _kPostPrayerAzkarChannelName = 'تنبيه أذكار بعد الصلاة';
const _kPostPrayerAzkarIdBase = 9500;
const _kPostPrayerAzkarMaxSlots = 10; // يومان × ٥ صلوات — نفس حدّ checkin
const _kPostPrayerAzkarReadAction = 'post_prayer_azkar_read';
const _kPostPrayerAzkarDismissAction = 'post_prayer_azkar_dismiss';
const _kPostPrayerAzkarPayloadPrefix = 'post_prayer_azkar|';

/// تذكير السنن الرواتب — مستقل تماماً عن "أذكار بعد الصلاة" أعلاه (تفعيل
/// منفصل، ونص مختلف يذكر عدد ركعات السنة تحديداً بدل نص أذكار عام).
const _kRawatibChannelId = 'rawatib_reminder_ch';
const _kRawatibChannelName = 'تذكير السنن الرواتب';
const _kRawatibIdBase = 9520; // بين مدى أذكار بعد الصلاة (٩٥٠٠-٩٥٠٩) والإمساك (٩٦٠٠+)
const _kRawatibMaxSlots = 10; // يومان × ٥ صلوات — نفس حدّ أذكار بعد الصلاة

/// يسجّلها `RootShell` لحظة تركيب الشجرة — تفتح شاشة "أذكار بعد الصلاة"
/// مباشرة لو ضُغط "اقرأ الآن" والتطبيق حيّ فعلاً بنفس الجلسة. تبقى `null`
/// بحالة الإطلاق البارد (التطبيق لسّا ما انفتح)، فيُعتمَد بدلها على العلم
/// المحفوظ [kPendingOpenPostPrayerAzkarKey] عند الإقلاع القادم — راجع
/// [_handlePostPrayerAzkarResponse].
void Function()? postPrayerAzkarOpenCallback;

/// مفتاح SharedPreferences لعلم "افتح أذكار بعد الصلاة عند الإقلاع القادم" —
/// يُستهلَك (يُقرأ ثم يُحذَف) مرة واحدة فقط بأول شاشة جذر تُبنى.
const kPendingOpenPostPrayerAzkarKey = 'pending_open_post_prayer_azkar';

const _kImsakChannelId = 'ramadan_imsak_ch';
const _kImsakChannelName = 'تذكير السحور/الإمساك (رمضان)';
const _kImsakIdBase = 9600; // يومان بحدّ أقصى، بعيد عن كل المدايات الأخرى
const _kImsakMinutesBeforeFajr = 10;

const _kEveningSummaryChannelId = 'evening_summary_ch';
const _kEveningSummaryChannelName = 'الملخّص المسائي';
const _kEveningSummaryNotifId =
    9650; // بين مدى الإمساك (٩٦٠٠+) ومدى السنن (٩٧٠٠+) عمداً

const _kWeeklySummaryChannelId = 'weekly_summary_ch';
const _kWeeklySummaryChannelName = 'ملخّص الأسبوع';
const _kWeeklySummaryNotifId =
    9660; // بين الملخّص المسائي (٩٦٥٠) ومدى السنن (٩٧٠٠+) عمداً

const _kSunnahChannelId = 'sunnah_reminder_ch';
const _kSunnahChannelName = 'تذكير السنن والأيام الفاضلة';
const _kKahfNotifId = 9700;
const _kThursdaySalawatNotifId = 9701;
const _kFridaySalawatNotifId = 9705;
const _kMondayFastingNotifId = 9702;
const _kThursdayFastingNotifId = 9703;
const _kWhiteDaysNotifId = 9704;

/// تذكيرات العادات المخصّصة (عدد ديناميكي بلا حدّ معروف مسبقاً، بخلاف بقية
/// الأنشطة أعلاه ذات المعرّفات اليدوية الثابتة) — قناة واحدة مشتركة لكل
/// العادات (لا قناة لكل عادة، Android يعتبر القناة "تصنيفاً" لا نسخة فردية)
/// بمعرّف إشعار **مُشتَق** من `habitId` نفسه: `9800 + habitId`. بعيد عن كل
/// المدايات المستخدَمة أعلاه (أقصاها ٩٧٠٥) — يفترض عدد عادات المستخدم
/// الواحد محلياً لن يقارب ١٩٩ (`9800-9999`) عملياً.
const _kCustomHabitChannelId = 'custom_habit_reminder_ch';
const _kCustomHabitChannelName = 'تذكير العادات المخصّصة';
const _kCustomHabitNotifIdBase = 9800;

const _kHourlyDhikrChannelId = 'hourly_dhikr_ch';
const _kHourlyDhikrChannelName = 'أذكار وأدعية كل ساعة';
const _kHourlyDhikrNotifIdBase = 10000;
const _kMaxHourlySlots = 144; // متسع كافٍ لعدة فترات مجدولة مسبقاً

/// معرّفات إشعار "التكرار العام" (راجع [AdhanNotificationService.
/// scheduleRepeatingReminder]) — بلوك ١٠٠ معرّف لكل فئة، بعيد تماماً عن
/// كل المدايات أعلاه (أقصاها ١١١٢٩). بطلب صاحب المشروع "بقدر اضيف
/// التكرارات على كل التذكيرات... الصلاة على النبي وغيرها".
const _kRepeatingReminderIdBases = {
  UserCategories.morningAzkar: 12000,
  UserCategories.eveningAzkar: 12100,
  UserCategories.dailyWird: 12200,
  'evening_summary': 12300,
  UserCategories.qiyam: 12400,
  UserCategories.hifz: 12500,
  UserCategories.dailyHadith: 12600,
  UserCategories.dailyNameOfAllah: 12700,
  'sunnah_kahf': 12800,
  'sunnah_salawat_friday': 12900,
  'sunnah_salawat_eve': 13000,
};
const _kMaxRepeatingSlots = 100;

/// تذكير "باقي يوم على انتهاء التحدي الجماعي" — راجع `GroupsService`/
/// `group_details_screen.dart`. معرّف مُشتَق من hash معرّف التحدي نفسه
/// (كل جهاز يجدول محلياً لنفسه عند الانضمام لتحدٍ نشط، بلا خادم دفع) —
/// بلوك ١٠٠ معرّف بعيد تماماً عن كل المدايات أعلاه (أقصاها ١٣١٠٠).
const _kGroupChallengeReminderChannelId = 'group_challenge_reminder_ch';
const _kGroupChallengeReminderChannelName = 'تذكير التحدي الجماعي';
const _kGroupChallengeReminderIdBase = 13200;
const _kGroupChallengeReminderSlots = 100;

class _RepeatingReminderMeta {
  const _RepeatingReminderMeta({
    required this.channelId,
    required this.channelName,
    required this.title,
  });
  final String channelId;
  final String channelName;
  final String title;
}

/// عنوان/قناة كل فئة تدعم التكرار العام — راجع [_kRepeatingReminderIdBases].
const _kRepeatingReminderMeta = {
  UserCategories.morningAzkar: _RepeatingReminderMeta(
    channelId: 'morning_azkar_repeat_ch',
    channelName: 'تكرار تذكير أذكار الصباح',
    title: 'أذكار الصباح',
  ),
  UserCategories.eveningAzkar: _RepeatingReminderMeta(
    channelId: 'evening_azkar_repeat_ch',
    channelName: 'تكرار تذكير أذكار المساء',
    title: 'أذكار المساء',
  ),
  UserCategories.dailyWird: _RepeatingReminderMeta(
    channelId: 'daily_wird_repeat_ch',
    channelName: 'تكرار تذكير الورد اليومي',
    title: 'الورد اليومي',
  ),
  'evening_summary': _RepeatingReminderMeta(
    channelId: 'evening_summary_repeat_ch',
    channelName: 'تكرار الملخّص المسائي',
    title: 'الملخّص المسائي',
  ),
  UserCategories.qiyam: _RepeatingReminderMeta(
    channelId: 'qiyam_repeat_ch',
    channelName: 'تكرار تذكير قيام الليل',
    title: 'قيام الليل',
  ),
  UserCategories.hifz: _RepeatingReminderMeta(
    channelId: 'hifz_repeat_ch',
    channelName: 'تكرار تذكير الحفظ',
    title: 'تذكير الحفظ',
  ),
  UserCategories.dailyHadith: _RepeatingReminderMeta(
    channelId: 'daily_hadith_repeat_ch',
    channelName: 'تكرار تذكير حديث اليوم',
    title: 'حديث نبوي شريف',
  ),
  UserCategories.dailyNameOfAllah: _RepeatingReminderMeta(
    channelId: 'daily_name_repeat_ch',
    channelName: 'تكرار تذكير اسم من أسماء الله',
    title: 'من أسماء الله الحسنى',
  ),
  'sunnah_kahf': _RepeatingReminderMeta(
    channelId: 'sunnah_kahf_repeat_ch',
    channelName: 'تكرار تذكير سورة الكهف',
    title: 'سورة الكهف',
  ),
  'sunnah_salawat_friday': _RepeatingReminderMeta(
    channelId: 'sunnah_salawat_repeat_ch',
    channelName: 'تكرار تذكير الصلاة على النبي',
    title: 'الصلاة على النبي ﷺ',
  ),
  'sunnah_salawat_eve': _RepeatingReminderMeta(
    channelId: 'sunnah_salawat_repeat_ch',
    channelName: 'تكرار تذكير الصلاة على النبي',
    title: 'الصلاة على النبي ﷺ',
  ),
};

const List<({String title, String body})> kHourlyDhikrPool = [
  (
    title: '«كَلِمَتَانِ حَبِيبَتَانِ إِلَى الرَّحْمَنِ»',
    body: '«سُبْحَانَ اللَّهِ وَبِحَمْدِهِ ، سُبْحَانَ اللَّهِ الْعَظِيمِ» — خفيفتان على اللسان ثقيلتان في الميزان (متفق عليه)',
  ),
  (
    title: '«كَنْزٌ مِنْ كُنُوزِ الجَنَّةِ»',
    body: '«لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ» — أوصى بها النبي ﷺ أبا موسى الأشعري (متفق عليه)',
  ),
  (
    title: '«أَحَبُّ الكَلَامِ إِلَى اللَّهِ»',
    body: '«سُبْحَانَ اللَّهِ، وَالْحَمْدُ لِلَّهِ، وَلَا إِلَهَ إِلَّا اللَّهُ، وَاللَّهُ أَكْبَرُ» — الباقيات الصالحات (صحيح مسلم)',
  ),
  (
    title: '«الصَّلَاةُ عَلَى النَّبِيِّ ﷺ»',
    body: '«اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ إِنَّكَ حَمِيدٌ مَجِيدٌ» (متفق عليه)',
  ),
  (
    title: '«سَيِّدُ الاِسْتِغْفَارِ»',
    body: '«اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ» (صحيح البخاري)',
  ),
  (
    title: '«دَعْوَةُ ذِي النُّونِ عَلَيْهِ السَّلَامُ»',
    body: '«لَا إِلَهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ» — ما دعا بها مكروب قط إلا فرّج الله عنه (سنن الترمذي)',
  ),
  (
    title: '«التَّوْحِيدُ وَتَجْدِيدُ الإِيمَانِ»',
    body: '«لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ» (متفق عليه)',
  ),
  (
    title: '«دُعَاءُ العَفْوِ وَالعَافِيَةِ»',
    body: '«اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي الدُّنْيَا وَالآخِرَةِ» (سنن أبي داود وابن ماجه)',
  ),
  (
    title: '«الاِسْتِغْفَارُ وَالتَّوْبَةُ»',
    body: '«رَبِّ اغْفِرْ لِي وَتُبْ عَلَيَّ إِنَّكَ أَنْتَ التَّوَّابُ الرَّحِيمُ» — كان النبي ﷺ يعدها في المجلس مائة مرة (سنن أبي داود)',
  ),
  (
    title: '«دُعَاءُ الثَّبَاتِ عَلَى الدِّينِ»',
    body: '«يَا مُقَلِّبَ الْقُلُوبِ ثَبِّتْ قَلْبِي عَلَى دِينِكَ» — كان أكثر دعاء النبي ﷺ (جامع الترمذي)',
  ),
  (
    title: '«دُعَاءُ تَيْسِيرِ الأُمُورِ»',
    body: '«اللَّهُمَّ لَا سَهْلَ إِلَّا مَا جَعَلْتَهُ سَهْلًا، وَأَنْتَ تَجْعَلُ الْحَزْنَ إِذَا شِئْتَ سَهْلًا» (صحيح ابن حبان)',
  ),
  (
    title: '«غِرَاسُ الجَنَّةِ»',
    body: '«سُبْحَانَ اللَّهِ الْعَظِيمِ وَبِحَمْدِهِ» — مَن قالها غُرست له نخلة في الجنة (جامع الترمذي)',
  ),
  (
    title: '«دُعَاءُ الهِدَايَةِ وَالتُّقَى»',
    body: '«اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى» (صحيح مسلم)',
  ),
  (
    title: '«دُعَاءُ الكَرْبِ العَظِيمِ»',
    body: '«لَا إِلَهَ إِلَّا اللَّهُ الْعَظِيمُ الْحَلِيمُ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ الْعَرْشِ الْعَظِيمِ» (صحيح البخاري)',
  ),
  (
    title: '«تَحْصِينُ النَّفْسِ»',
    body: '«أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ» — لم يضره شيء حتى يرتحل من منزله ذلك (صحيح مسلم)',
  ),
  (
    title: '«شُكْرُ النِّعْمَةِ وَالحَمْدُ»',
    body: '«الْحَمْدُ لِلَّهِ حَمْدًا كَثِيرًا طَيِّبًا مُبَارَكًا فِيهِ» — بادرها بضعة وثلاثون مَلَكاً أيهم يكتبها أولاً (صحيح البخاري)',
  ),
];


class _ActivityReminderMeta {
  const _ActivityReminderMeta({
    required this.channelId,
    required this.channelName,
    required this.channelDescription,
    required this.notifId,
    required this.title,
    required this.body,
  });
  final String channelId;
  final String channelName;
  final String channelDescription;
  final int notifId;
  final String title;
  final String body;
}

/// تذكيرات أنشطة إضافية (أذكار الصباح/المساء، الورد اليومي) — معرّفات
/// إشعار ٩٣٠٠-٩٣٠٢ (بعيدة عن مدى الأذان/قيام الليل/الحفظ أعلاه عمداً).
/// معمَّمة بخريطة واحدة بدل ٣ دوال منسوخة (كـ`scheduleQiyamReminder`/
/// `scheduleHifzReminder` أسفل) — نفس المنطق يتكرر حرفياً لكل فئة هون،
/// وهاي أول نقطة تكراره ٣ مرّات فعلاً فاستحقّ التعميم.
const Map<String, _ActivityReminderMeta> _kActivityReminderMeta = {
  UserCategories.morningAzkar: _ActivityReminderMeta(
    channelId: 'morning_azkar_reminder_ch',
    channelName: 'تذكير أذكار الصباح',
    channelDescription:
        'تذكير يومي بالساعة التي يختارها المستخدم لأذكار الصباح',
    notifId: 9300,
    title: 'أذكار الصباح',
    body: '«أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ» — وقت أذكار الصباح وحصن المسلم المبارك',
  ),
  UserCategories.eveningAzkar: _ActivityReminderMeta(
    channelId: 'evening_azkar_reminder_ch',
    channelName: 'تذكير أذكار المساء',
    channelDescription:
        'تذكير يومي بالساعة التي يختارها المستخدم لأذكار المساء',
    notifId: 9301,
    title: 'أذكار المساء',
    body: '«أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ» — وقت أذكار المساء والحفظ والسكينة',
  ),
  UserCategories.dailyWird: _ActivityReminderMeta(
    channelId: 'daily_wird_reminder_ch',
    channelName: 'تذكير الورد اليومي',
    channelDescription:
        'تذكير يومي بالساعة التي يختارها المستخدم للورد اليومي من القرآن',
    notifId: 9302,
    title: 'الورد القرآني اليومي',
    body: '«اقْرَؤُوا القُرْآنَ فَإِنَّهُ يَأْتِي يَوْمَ القِيَامَةِ شَفِيعاً لأَصْحَابِهِ» — حان موعد وردك اليومي',
  ),
};

/// إشعارات دخول وقت الصلاة — محلية بالكامل (`flutter_local_notifications`
/// + حساب `computeDayTimes` نفسه المستخدَم بشاشة الصلاة)، بلا خادم وبلا
/// اعتماد شبكي. **تملك أيضاً تذكيرَي قيام الليل والحفظ** (`scheduleQiyamReminder`/
/// `scheduleHifzReminder` أسفله) — نفس نسخة `FlutterLocalNotificationsPlugin`
/// المهيَّأة هون (تهيئة واحدة فقط بكل التطبيق) بدل مثيل منفصل لكل واحد،
/// كل تذكير بقناة إشعار خاصة به.
///
/// **صوت الأذان قابل للاختيار** (راجع `adhan_voices.dart`) — ملفان أرسلهما
/// صاحب المشروع مباشرة (اختيار شخصي صريح، لا بحث ترخيص هون خلافاً لمحاولة
/// سابقة رُفضت لغموض الحقوق، ما زالت موثَّقة بـ`adhan_voices.dart`)، بجانب
/// صوت الإشعار الافتراضي للنظام. قناة Android مستقلة لكل صوت — راجع
/// [_adhanChannelId].
///
/// ⚠️ **قيود أخرى معروفة، غير مُختبرة بجهاز فعلي:**
/// - الجدولة تغطي يومين فقط (اليوم والغد) وتُعاد عند كل إقلاع أو تغيير
///   موقع/طريقة حساب — لو لم يُفتح التطبيق يومين متتاليين تتوقف الإشعارات
///   حتى يُفتح من جديد. لا آلية إعادة جدولة بالخلفية دون فتح التطبيق.
/// - `SCHEDULE_EXACT_ALARM` قد يحتاج تفعيلاً يدوياً من المستخدم بأندرويد
///   12+ ("التنبيهات والتذكيرات") — الخدمة تتراجع تلقائياً لجدولة غير
///   دقيقة (`inexactAllowWhileIdle`) لو رُفض، بلا فشل صامت كامل.
/// - إعادة الجدولة بعد إعادة تشغيل الجهاز (`ScheduledNotificationBootReceiver`
///   بـ`AndroidManifest.xml`) لم تُختبر بإعادة تشغيل فعلية.
class AdhanNotificationService {
  AdhanNotificationService._();
  static final instance = AdhanNotificationService._();

  static const MethodChannel _adhanAlarmChannel = MethodChannel(
    'com.humam.humam_app/adhan_alarm',
  );

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void>? _initFuture;
  Future<void> _rescheduleChain = Future<void>.value();

  /// ينشئ القناة أو يحدّث اسمها/وصفها بشكل متكرر آمن دون حذفها في كل إقلاع.
  /// حذف القنوات في كل إقلاع على أندرويد 8+ يعيد استعادة حالة القنوات المحذوفة
  /// أو يربك الإشعارات المجدولة — هنا ننشئها بأمان بمعرّف مُحدَّث (`adhan_v2_ch_*`).
  Future<void> _ensureChannel(AndroidNotificationChannel channel) async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(channel);
  }

  Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initFuture ??= _doInitialize();
  }

  Future<void> _doInitialize() async {
    try {
      tz_data.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (e) {
        debugPrint('تعذّر تحديد المنطقة الزمنية المحلية للإشعارات: $e');
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: androidInit,
          iOS: iosInit,
        ),
        onDidReceiveNotificationResponse: onPrayerCheckinNotificationResponse,
        onDidReceiveBackgroundNotificationResponse:
            onPrayerCheckinNotificationResponse,
      );

      for (final voice in kAdhanVoices) {
        await _ensureChannel(
          AndroidNotificationChannel(
            _adhanChannelId(voice.id),
            _adhanChannelName(voice.id),
            description: 'تنبيه عند دخول وقت كل صلاة',
            importance: Importance.max,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            sound:
                (voice.isSystemDefault ||
                    voice.notificationSoundResource == null)
                ? null
                : RawResourceAndroidNotificationSound(
                    voice.notificationSoundResource!,
                  ),
          ),
        );
      }

      await _ensureChannel(
        const AndroidNotificationChannel(
          _kQiyamChannelId,
          _kQiyamChannelName,
          description: 'تذكير يومي بالساعة التي يختارها المستخدم لقيام الليل',
          importance: Importance.high,
        ),
      );

      await _ensureChannel(
        const AndroidNotificationChannel(
          _kHifzChannelId,
          _kHifzChannelName,
          description: 'تذكير يومي بالساعة التي يختارها المستخدم لمتابعة الحفظ',
          importance: Importance.high,
        ),
      );

      await _ensureChannel(
        const AndroidNotificationChannel(
          _kCheckinChannelId,
          _kCheckinChannelName,
          description:
              'سؤال متابعة بعد كل صلاة، بزرّي "صليت"/"لسا"، يتكرر كل ١٠ دقائق حتى الإجابة',
          importance: Importance.high,
        ),
      );

      await _ensureChannel(
        const AndroidNotificationChannel(
          _kIqamahChannelId,
          _kIqamahChannelName,
          description: 'تنبيه عند حلول موعد إقامة الصلاة في المسجد',
          importance: Importance.high,
        ),
      );

      await _ensureChannel(
        const AndroidNotificationChannel(
          _kImsakChannelId,
          _kImsakChannelName,
          description:
              'تذكير قرب الإمساك خلال شهر رمضان فقط، تلقائياً بلا إعداد',
          importance: Importance.high,
        ),
      );

      await _ensureChannel(
        const AndroidNotificationChannel(
          _kSunnahChannelId,
          _kSunnahChannelName,
          description: 'تذكيرات بسنن يوم الجمعة وصيام النوافل والأيام البيض',
          importance: Importance.high,
        ),
      );

      await _ensureChannel(
        const AndroidNotificationChannel(
          _kCustomHabitChannelId,
          _kCustomHabitChannelName,
          description:
              'تذكير يومي بالساعة التي يختارها المستخدم لعاداته المخصّصة',
          importance: Importance.high,
        ),
      );

      for (final meta in _kActivityReminderMeta.values) {
        await _ensureChannel(
          AndroidNotificationChannel(
            meta.channelId,
            meta.channelName,
            description: meta.channelDescription,
            importance: Importance.high,
          ),
        );
      }

      for (final meta in _kRepeatingReminderMeta.values.toSet()) {
        await _ensureChannel(
          AndroidNotificationChannel(
            meta.channelId,
            meta.channelName,
            description: 'تذكير متكرر — ${meta.title}',
            importance: Importance.high,
          ),
        );
      }

      _initialized = true;
    } finally {
      _initFuture = null;
    }
  }

  /// يطلب أذونات النظام اللازمة — لا يفشل التطبيق ولا يرمي استثناءً لو
  /// رُفضت، فقط لا تصل الإشعارات (أو تصل بجدولة غير دقيقة).
  Future<void> requestPermissions() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      await android?.requestNotificationsPermission();
      await android?.requestExactAlarmsPermission();
    } catch (e) {
      debugPrint('طلب إذن إشعارات الأذان فشل/تعذّر: $e');
    }
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('طلب إذن إشعارات الأذان (iOS) فشل/تعذّر: $e');
    }
  }

  /// طلب إذن المنبهات الدقيقة (Schedule Exact Alarms) على أندرويد
  Future<void> requestExactAlarmsPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      await android?.requestExactAlarmsPermission();
    } catch (e) {
      debugPrint('طلب إذن المنبهات الدقيقة فشل: $e');
    }
  }

  /// التحقق من منح إذن الإشعارات
  Future<bool> areNotificationsEnabled() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.areNotificationsEnabled() ?? false;
      }
      return true;
    } catch (e) {
      debugPrint('فحص إذن الإشعارات فشل: $e');
      return false;
    }
  }

  /// التحقق من صلاحية جدولة المنبهات الدقيقة (أندرويد 12+)
  Future<bool> canScheduleExactNotifications() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.canScheduleExactNotifications() ?? false;
      }
      return true;
    } catch (e) {
      debugPrint('فحص إذن المنبهات الدقيقة فشل: $e');
      return false;
    }
  }

  /// يلغي كل إشعارات الأذان المجدولة حالياً — يُستخدم مباشرة عند تعطيل
  /// الإشعارات كلياً، وداخلياً أول كل [rescheduleUpcoming].
  Future<void> cancelAll() async {
    for (var i = 0; i < 50; i++) {
      await _plugin.cancel(id: _kNotifIdBase + i);
    }
    await _plugin.cancel(id: 9099);
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _adhanAlarmChannel.invokeMethod<bool>('cancelAllAlarms');
      } catch (e) {
        debugPrint('cancelAllAlarms native channel error: $e');
      }
    }
    unawaited(NotificationHistoryStore.removeFutureScheduledAdhans(DateTime.now()));
  }

  /// جدولة أذان تجريبي بعد [delaySeconds] ثوانٍ للتأكد من عمل الصوت والإشعار بالخلفية.
  Future<void> scheduleTestAdhan(
    String voiceId, {
    int delaySeconds = 5,
  }) async {
    if (!_initialized) await initialize();
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _adhanAlarmChannel.invokeMethod<bool>('scheduleTestAdhan', {
          'voiceId': voiceId,
          'delaySeconds': delaySeconds,
        });
        return;
      } catch (e) {
        debugPrint('scheduleTestAdhan native fallback: $e');
      }
    }
    final target = DateTime.now().add(Duration(seconds: delaySeconds));
    await _scheduleOne(
      9099,
      PrayerMoment.dhuhr,
      target,
      voiceId,
      mode: 'adhan',
    );
  }

  /// يوقف صوت الأذان الحالي إن كان قيد التشغيل.
  Future<void> stopAdhanPlayback() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _adhanAlarmChannel.invokeMethod<bool>('stopAdhan');
      } catch (_) {}
    }
  }

  /// يتحقق من استثناء التطبيق من قيود البطارية على أندرويد.
  Future<bool> isIgnoringBatteryOptimizations() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      return await _adhanAlarmChannel.invokeMethod<bool>(
            'isIgnoringBatteryOptimizations',
          ) ??
          true;
    } catch (_) {
      return true;
    }
  }

  /// يلغي كل تنبيهات ما قبل الأذان المجدولة
  Future<void> cancelAllPreAdhanReminders() async {
    for (var i = 0; i < _kMaxScheduledPerCall; i++) {
      await _plugin.cancel(id: _kPreAdhanIdBase + i);
    }
  }

  /// يلغي كل سلاسل إشعارات متابعة "هل صليت؟" المجدولة — نفس نمط [cancelAll]
  /// لكن بمدى معرّفات مستقل (راجع [_scheduleCheckinSeries]).
  Future<void> cancelAllPrayerCheckins() async {
    for (var slot = 0; slot < _kCheckinMaxSlots; slot++) {
      for (var i = 0; i < _kCheckinMaxRepeatsPerSlot; i++) {
        await _plugin.cancel(id: _kCheckinIdBase + slot * 10 + i);
      }
    }
  }

  /// يلغي كل تنبيهات "أذكار بعد الصلاة" المجدولة — نفس نمط
  /// [cancelAllPrayerCheckins] (واحد لكل صلاة قادمة، لا سلسلة متكررة).
  Future<void> cancelAllPostPrayerAzkarReminders() async {
    for (var slot = 0; slot < _kPostPrayerAzkarMaxSlots; slot++) {
      await _plugin.cancel(id: _kPostPrayerAzkarIdBase + slot);
    }
  }

  /// يلغي كل تذكيرات "السنن الرواتب" المجدولة — نفس نمط
  /// [cancelAllPostPrayerAzkarReminders] بالضبط.
  Future<void> cancelAllRawatibReminders() async {
    for (var slot = 0; slot < _kRawatibMaxSlots; slot++) {
      await _plugin.cancel(id: _kRawatibIdBase + slot);
    }
  }

  /// يلغي تذكيرَي الإمساك المجدولَين (يومان بحدّ أقصى) — راجع
  /// [_scheduleImsakIfRamadan].
  Future<void> cancelAllImsakReminders() async {
    for (var i = 0; i < 2; i++) {
      await _plugin.cancel(id: _kImsakIdBase + i);
    }
  }

  /// يلغي كل إشعارات أذكار كل ساعة المجدولة
  Future<void> cancelAllHourlyDhikr() async {
    for (var i = 0; i < _kMaxHourlySlots; i++) {
      await _plugin.cancel(id: _kHourlyDhikrNotifIdBase + i);
    }
  }

  /// يجدول إشعارات أذكار وأدعية كل ساعة في الفترات النشطة — `intervalHours`
  /// يحدّد كل كم ساعة يتكرر الإشعار ضمن الفترة (١ = كل ساعة، الافتراضي
  /// القديم؛ بطلب صاحب المشروع "خلي المستخدم يقرر... كل كم يبعث ذكر او
  /// اشعار" صار قابلاً للتغيير، لا ثابتاً).
  Future<void> rescheduleHourlyDhikr({
    bool isEnabled = true,
    int startHour = 8,
    int endHour = 23,
    int? intervalMinutes,
    int intervalHours = 1,
  }) async {
    if (!_initialized) await initialize();
    await cancelAllHourlyDhikr();
    if (!isEnabled) return;
    final stepMin = (intervalMinutes != null && intervalMinutes > 0)
        ? intervalMinutes
        : (intervalHours < 1 ? 60 : intervalHours * 60);
    final step = stepMin < 15 ? 15 : stepMin;

    final now = DateTime.now();
    final quietHours = await loadQuietHoursConfig();
    unawaited(NotificationHistoryStore.removeFutureByPrefix('dhikr_', now));
    var slotIndex = 0;

    for (var dayOffset = 0; dayOffset <= 1; dayOffset++) {
      final baseDate = now.add(Duration(days: dayOffset));
      var currentMinuteOfDay = startHour * 60;
      final endMinuteOfDay = endHour * 60 + 59;

      while (currentMinuteOfDay <= endMinuteOfDay) {
        final hour = currentMinuteOfDay ~/ 60;
        final minute = currentMinuteOfDay % 60;
        final targetTime = DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          hour,
          minute,
        );
        currentMinuteOfDay += step;
        if (targetTime.isBefore(now.add(const Duration(minutes: 2)))) continue;
        if (quietHours.containsHour(hour)) continue;
        if (slotIndex >= _kMaxHourlySlots) break;

        final notifId = _kHourlyDhikrNotifIdBase + slotIndex;
        final item =
            kHourlyDhikrPool[(targetTime.day * 24 + hour + minute) %
                kHourlyDhikrPool.length];

        try {
          final tzTarget = tz.TZDateTime.from(targetTime, tz.local);
          await _plugin.zonedSchedule(
            id: notifId,
            title: item.title,
            body: item.body,
            scheduledDate: tzTarget,
            notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                _kHourlyDhikrChannelId,
                _kHourlyDhikrChannelName,
                channelDescription: 'إشعار لطيف دوري بذكر ودعاء مأثور',
                importance: Importance.defaultImportance,
                priority: Priority.defaultPriority,
                styleInformation: BigTextStyleInformation(''),
              ),
              iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBadge: false,
                presentSound: true,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
          unawaited(
            NotificationHistoryStore.record(
              id: 'dhikr_${targetTime.year}_${targetTime.month}_${targetTime.day}_${hour}_$minute',
              title: item.title,
              body: item.body,
              category: 'azkar',
              timestamp: targetTime,
              payload: 'azkar',
            ),
          );
          slotIndex++;
        } catch (e) {
          debugPrint('خطأ في جدولة تذكير الذكر الدوري ($hour:$minute): $e');
        }
      }
    }
  }

  /// معرّف الإشعار الأساسي المخصَّص لتكرار فئة معيّنة — `null` لو الفئة
  /// لا تدعم التكرار العام (راجع [_kRepeatingReminderIdBases]).
  static int? repeatingReminderIdBaseFor(String category) =>
      _kRepeatingReminderIdBases[category];

  /// يجدول تذكيراً يتكرر كل [intervalMinutes] دقيقة بدءاً من [startHour]:
  /// [startMinute] وحتى [endHour]:[endMinute] لنفس اليوم — بطلب صاحب
  /// المشروع "بقدر اضيف التكرارات على كل التذكيرات... الصلاة على النبي
  /// وغيرها" (كان التكرار الدقيق بالدقائق حكراً على أذكار الساعة فقط).
  ///
  /// نافذة يومين قادمين فقط (`onlyWeekday` يوسّعها لأسبوع بحثاً عن أول
  /// يوم مطابق — الجمعة مثلاً)، تُعاد جدولتها تلقائياً عند فتح التطبيق أو
  /// تغيير الإعداد — نفس نمط [rescheduleHourlyDhikr] العام. محتوى واحد
  /// ثابت لكل التكرارات (`body`) عمداً — لا رسائل دوّارة هون، تبسيطاً؛
  /// المحتوى الدوّار (حديث/اسم مختلف يومياً) يبقى محصوراً بوضع "مرة واحدة"
  /// (الدوال المخصَّصة كـ[scheduleQiyamReminder]).
  Future<void> scheduleRepeatingReminder({
    required String category,
    required String body,
    required int startHour,
    required int startMinute,
    required int intervalMinutes,
    int endHour = 23,
    int endMinute = 59,
    int? onlyWeekday,
  }) async {
    final idBase = _kRepeatingReminderIdBases[category];
    final meta = _kRepeatingReminderMeta[category];
    if (idBase == null || meta == null) return;
    if (!_initialized) await initialize();
    await cancelRepeatingReminder(category);

    final now = DateTime.now();
    unawaited(NotificationHistoryStore.removeFutureByPrefix('rem_${category}_', now));
    var slotIndex = 0;
    final step = intervalMinutes < 1 ? 1 : intervalMinutes;

    for (var dayOffset = 0; dayOffset <= 7; dayOffset++) {
      if (slotIndex >= _kMaxRepeatingSlots) break;
      final day = now.add(Duration(days: dayOffset));
      if (onlyWeekday != null && day.weekday != onlyWeekday) continue;

      var t = DateTime(day.year, day.month, day.day, startHour, startMinute);
      final dayEnd = DateTime(day.year, day.month, day.day, endHour, endMinute);
      while (!t.isAfter(dayEnd)) {
        if (slotIndex >= _kMaxRepeatingSlots) break;
        if (t.isAfter(now.add(const Duration(minutes: 1)))) {
          final id = idBase + slotIndex;
          try {
            final tzTarget = tz.TZDateTime.from(t, tz.local);
            await _plugin.zonedSchedule(
              id: id,
              title: meta.title,
              body: body,
              scheduledDate: tzTarget,
              notificationDetails: NotificationDetails(
                android: AndroidNotificationDetails(
                  meta.channelId,
                  meta.channelName,
                  channelDescription: 'تذكير متكرر — ${meta.title}',
                  importance: Importance.high,
                  priority: Priority.high,
                ),
                iOS: const DarwinNotificationDetails(),
              ),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            );
            final historyCategory = switch (category) {
              'khatma' || 'hifz' || 'kahf' => 'quran',
              'qiyam' || 'duha' || 'rawatib' || 'prayer' => 'prayer',
              'hadith' || 'name_of_allah' || 'fasting' => 'occasions',
              _ => 'azkar',
            };
            unawaited(
              NotificationHistoryStore.record(
                id: 'rem_${category}_${t.year}_${t.month}_${t.day}_${t.hour}_${t.minute}',
                title: meta.title,
                body: body,
                category: historyCategory,
                timestamp: t,
                payload: category,
              ),
            );
          } catch (e) {
            debugPrint(
              'جدولة تذكير متكرر ($category) فشلت لسلوت $slotIndex: $e',
            );
          }
          slotIndex++;
        }
        t = t.add(Duration(minutes: step));
      }
      // نافذة يومين فقط لو بلا قيد يوم أسبوع مُحدَّد — كافية لبقاء
      // التذكيرات مجدولة حتى فتح التطبيق التالي (نفس منطق أذكار الساعة).
      if (onlyWeekday == null && dayOffset >= 1) break;
      if (onlyWeekday != null) break; // أول يوم مطابق كافٍ (أسبوعي بطبيعته)
    }
  }

  Future<void> cancelRepeatingReminder(String category) async {
    final idBase = _kRepeatingReminderIdBases[category];
    if (idBase == null) return;
    for (var i = 0; i < _kMaxRepeatingSlots; i++) {
      await _plugin.cancel(id: idBase + i);
    }
  }

  /// يلغي كل الإشعارات المجدولة القديمة، ويعيد جدولة ما تبقّى من صلوات
  /// اليوم وكل صلوات الغد. يُستدعى عند إقلاع التطبيق وعند تغيير الموقع
  /// أو طريقة الحساب (راجع `prayer_location_controller.dart`).
  ///
  /// `checkinEnabled`/`checkinFirstDelayMinutes` (راجع `PrayerCheckinSettings`)
  /// يفعّلان جدولة سلسلة متابعة "هل صليت؟" **إضافية** بجانب إشعار الأذان
  /// نفسه لكل صلاة — إعداد مستقل عمداً (راجع توثيق [_scheduleCheckinSeries]).
  ///
  /// `postPrayerAzkarEnabled`/`postPrayerAzkarDelayMinutes` (راجع
  /// `UserRepository.postPrayerAzkarEnabled`) يفعّلان تنبيه "أذكار بعد
  /// الصلاة" — **مستقل تماماً** عن متابعة "هل صليت؟" أعلاه (لا يحتاجها ولا
  /// يتأثر بها)، واحد فقط لكل صلاة قادمة بعد دخول وقتها بالمدة المختارة.
  Future<void> rescheduleUpcoming({
    required double lat,
    required double lon,
    required String methodKey,
    required bool Function(PrayerMoment) isEnabled,
    String voiceId = 'system',
    String Function(PrayerMoment)? getVoiceIdFor,
    String Function(PrayerMoment)? getModeFor,
    int preAdhanMinutes = 0,
    bool checkinEnabled = false,
    int checkinFirstDelayMinutes = 15,
    bool postPrayerAzkarEnabled = false,
    int postPrayerAzkarDelayMinutes = 5,
    bool rawatibEnabled = false,
    bool suhoorReminderEnabled = true,
    int Function(PrayerMoment)? getIqamahMinutesFor,
    bool Function(PrayerMoment)? isIqamahEnabledFor,
    int Function(PrayerMoment)? getPreAdhanMinutesFor,
    int Function(PrayerMoment)? getOffsetMinutesFor,
  }) {
    // تسلسل استدعاءات إعادة الجدولة يمنع تداخل cancelAll و scheduleAlarms
    // الذي كان يترك منبّهات قديمة بصوت المؤذن السابق عند التبديل السريع.
    final next = _rescheduleChain.catchError((_) {}).then(
      (_) => _rescheduleUpcomingInternal(
        lat: lat,
        lon: lon,
        methodKey: methodKey,
        isEnabled: isEnabled,
        voiceId: voiceId,
        getVoiceIdFor: getVoiceIdFor,
        getModeFor: getModeFor,
        preAdhanMinutes: preAdhanMinutes,
        checkinEnabled: checkinEnabled,
        checkinFirstDelayMinutes: checkinFirstDelayMinutes,
        postPrayerAzkarEnabled: postPrayerAzkarEnabled,
        postPrayerAzkarDelayMinutes: postPrayerAzkarDelayMinutes,
        rawatibEnabled: rawatibEnabled,
        suhoorReminderEnabled: suhoorReminderEnabled,
        getIqamahMinutesFor: getIqamahMinutesFor,
        isIqamahEnabledFor: isIqamahEnabledFor,
        getPreAdhanMinutesFor: getPreAdhanMinutesFor,
        getOffsetMinutesFor: getOffsetMinutesFor,
      ),
    );
    _rescheduleChain = next;
    return next;
  }

  Future<void> _rescheduleUpcomingInternal({
    required double lat,
    required double lon,
    required String methodKey,
    required bool Function(PrayerMoment) isEnabled,
    String voiceId = 'system',
    String Function(PrayerMoment)? getVoiceIdFor,
    String Function(PrayerMoment)? getModeFor,
    int preAdhanMinutes = 0,
    bool checkinEnabled = false,
    int checkinFirstDelayMinutes = 15,
    bool postPrayerAzkarEnabled = false,
    int postPrayerAzkarDelayMinutes = 5,
    bool rawatibEnabled = false,
    bool suhoorReminderEnabled = true,
    int Function(PrayerMoment)? getIqamahMinutesFor,
    bool Function(PrayerMoment)? isIqamahEnabledFor,
    int Function(PrayerMoment)? getPreAdhanMinutesFor,
    int Function(PrayerMoment)? getOffsetMinutesFor,
  }) async {
    if (!_initialized) await initialize();
    await cancelAll();
    await cancelAllPreAdhanReminders();
    await cancelAllPrayerCheckins();
    await cancelAllPostPrayerAzkarReminders();
    await cancelAllRawatibReminders();
    await cancelAllImsakReminders();
    await cancelAllIqamahReminders();

    final now = DateTime.now();

    // نجمع كل مواقيت الصلاة (اليوم والغد) بشكل متسلسل لمعرفة نافذة كل صلاة
    final allPrayers =
        <
          ({
            PrayerMoment moment,
            DateTime time,
            DateTime boundary,
            DateTime date,
          })
        >[];
    final todayTimes = computeDayTimes(
      lat: lat,
      lon: lon,
      date: now,
      methodKey: methodKey,
    ).where((t) => t.moment.isPrayer).toList();

    final tomorrowTimes = computeDayTimes(
      lat: lat,
      lon: lon,
      date: now.add(const Duration(days: 1)),
      methodKey: methodKey,
    ).where((t) => t.moment.isPrayer).toList();

    final combined = [...todayTimes, ...tomorrowTimes];
    for (var i = 0; i < combined.length; i++) {
      final cur = combined[i];
      final offsetMins = getOffsetMinutesFor?.call(cur.moment) ?? 0;
      final adjustedTime = cur.time.add(Duration(minutes: offsetMins));
      final nextCur = i + 1 < combined.length ? combined[i + 1] : null;
      final nextOffset = nextCur != null
          ? (getOffsetMinutesFor?.call(nextCur.moment) ?? 0)
          : 0;
      final boundary = nextCur != null
          ? nextCur.time.add(Duration(minutes: nextOffset))
          : adjustedTime.add(const Duration(hours: 3));
      allPrayers.add((
        moment: cur.moment,
        time: adjustedTime,
        boundary: boundary,
        date: i >= 5 ? now.add(const Duration(days: 1)) : now,
      ));
    }

    // تذكير السحور في رمضان
    for (final dayOffset in [0, 1]) {
      final date = now.add(Duration(days: dayOffset));
      if (suhoorReminderEnabled && isRamadan(date)) {
        final list = dayOffset == 0 ? todayTimes : tomorrowTimes;
        final fajrRaw = list
            .firstWhere((t) => t.moment == PrayerMoment.fajr)
            .time;
        final fajrOffset = getOffsetMinutesFor?.call(PrayerMoment.fajr) ?? 0;
        await _scheduleImsakReminder(
          dayOffset,
          fajrRaw.add(Duration(minutes: fajrOffset)),
        );
      }
    }

    var id = _kNotifIdBase;
    final nativeAlarms = <Map<String, dynamic>>[];
    for (var i = 0; i < allPrayers.length; i++) {
      final p = allPrayers[i];

      final prayerVoice = getVoiceIdFor?.call(p.moment) ?? voiceId;
      final mode = getModeFor?.call(p.moment) ?? 'adhan';

      // 1. إشعار الأذان: على أندرويد نُجدوله عبر الخدمة الأصلية (AlarmManager.setAlarmClock + MediaPlayer)
      // لضمان وصول الإشعار وتشغيل صوت المؤذن كاملاً حتى عند قفل الشاشة.
      if (p.time.isAfter(now) && isEnabled(p.moment) && mode != 'off') {
        final notifId = id++;
        if (!kIsWeb && Platform.isAndroid) {
          nativeAlarms.add({
            'id': notifId,
            'triggerAtMillis': p.time.millisecondsSinceEpoch,
            'prayerKey': p.moment.name,
            'prayerNameAr': p.moment.nameAr,
            'voiceId': prayerVoice,
            'mode': mode,
          });
        } else {
          await _scheduleOne(notifId, p.moment, p.time, prayerVoice, mode: mode);
        }
        unawaited(
          NotificationHistoryStore.record(
            id: 'adhan_${p.time.year}_${p.time.month}_${p.time.day}_${p.moment.name}',
            title: 'حان وقت صلاة ${p.moment.nameAr}',
            body: mode == 'adhan'
                ? 'دخل وقت صلاة ${p.moment.nameAr} — حيّ على الصلاة'
                : 'تذكير بدخول وقت صلاة ${p.moment.nameAr}',
            category: 'prayer',
            timestamp: p.time,
            payload: 'prayer:${p.moment.name}',
          ),
        );
      }

      // 2. تذكير قبل الأذان (الاستعداد والوضوء)
      final effectivePreMins =
          getPreAdhanMinutesFor?.call(p.moment) ?? preAdhanMinutes;
      if (effectivePreMins > 0 && isEnabled(p.moment) && mode != 'off') {
        final preTime = p.time.subtract(Duration(minutes: effectivePreMins));
        if (preTime.isAfter(now)) {
          await _schedulePreAdhanOne(
            _kPreAdhanIdBase + i,
            p.moment,
            preTime,
            effectivePreMins,
          );
        }
      }

      // 3. تذكير وقت الإقامة: إذا كان مفعلاً للصلاة
      final iqamahActive = isIqamahEnabledFor?.call(p.moment) ?? false;
      final iqamahMins = getIqamahMinutesFor?.call(p.moment) ?? 15;
      final iqamahTime = p.time.add(Duration(minutes: iqamahMins));
      if (iqamahActive && isEnabled(p.moment) && mode != 'off') {
        if (iqamahTime.isAfter(now)) {
          await _scheduleIqamahOne(
            _kIqamahIdBase + i,
            p.moment,
            iqamahTime,
            iqamahMins,
          );
        }
      }

      // 4. سلسلة متابعة "هل صليت؟": إذا كانت متابعة الصلاة مفعلة، ونافذة الصلاة ما تزال نشطة في المستقبل
      if (checkinEnabled && p.boundary.isAfter(now) && i < _kCheckinMaxSlots) {
        await _scheduleCheckinSeries(
          slotIndex: i,
          prayer: p.moment,
          prayerTime: p.time,
          boundary: p.boundary,
          firstDelayMinutes: checkinFirstDelayMinutes,
        );
      }

      // 5. تنبيه "أذكار بعد الصلاة": يبدأ حسابه بعد الإقامة (أو وقت الأذان + مدة الإقامة)
      // بطلب المستخدم صراحة ("بعد الاقامة مش الاذان").
      if (postPrayerAzkarEnabled &&
          isEnabled(p.moment) &&
          i < _kPostPrayerAzkarMaxSlots) {
        await _schedulePostPrayerAzkarOne(
          slotIndex: i,
          prayer: p.moment,
          prayerTime: iqamahTime,
          boundary: p.boundary,
          delayMinutes: postPrayerAzkarDelayMinutes,
        );
      }

      // 6. تذكير السنن الرواتب: لصلوات الظهر/المغرب/العشاء فقط (سنن مؤكَّدة
      // بعد الفرض)، بعد ١٠ دقائق ثابتة من دخول الوقت — راجع توثيق
      // [_schedulePostPrayerAzkarOne] لنفس آلية الجدولة والتحقق من الحدود.
      if (rawatibEnabled &&
          i < _kRawatibMaxSlots &&
          _kRawatibTexts.containsKey(p.moment)) {
        await _scheduleRawatibOne(
          slotIndex: i,
          prayer: p.moment,
          prayerTime: p.time,
          boundary: p.boundary,
        );
      }
    }

    if (!kIsWeb && Platform.isAndroid && nativeAlarms.isNotEmpty) {
      try {
        await _adhanAlarmChannel.invokeMethod<bool>('scheduleAlarms', {
          'alarms': nativeAlarms,
        });
      } catch (e) {
        debugPrint('Native scheduleAlarms failed, falling back to FLN: $e');
        for (final item in nativeAlarms) {
          final moment = PrayerMoment.values.firstWhere(
            (m) => m.name == item['prayerKey'],
            orElse: () => PrayerMoment.dhuhr,
          );
          await _scheduleOne(
            item['id'] as int,
            moment,
            DateTime.fromMillisecondsSinceEpoch(item['triggerAtMillis'] as int),
            item['voiceId'] as String,
            mode: item['mode'] as String,
          );
        }
      }
    }
  }

  /// يجدوِل سلسلة إشعارات متابعة "هل صليت؟" لصلاة واحدة: أول سؤال بعد
  /// `firstDelayMinutes` من دخول الوقت، ثم كل ١٠ دقائق حتى `boundary`
  /// (وقت الصلاة التالية عادة) أو [_kCheckinMaxRepeatsPerSlot] أيّهما أقرب.
  /// كل إشعار بزرّي إجراء مباشرين ("صليت ✓"/"لسا") — راجع
  /// [onPrayerCheckinNotificationResponse] لمعالجة الرد وإلغاء الباقي.
  Future<void> _scheduleCheckinSeries({
    required int slotIndex,
    required PrayerMoment prayer,
    required DateTime prayerTime,
    required DateTime boundary,
    required int firstDelayMinutes,
  }) async {
    final dateKey = '${prayerTime.year}-${prayerTime.month}-${prayerTime.day}';
    final payload = '$dateKey|${prayer.name}|$slotIndex';

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kCheckinChannelId,
        _kCheckinChannelName,
        channelDescription: 'سؤال متابعة بعد كل صلاة، بزرّي "صليت"/"لسا"',
        importance: Importance.high,
        priority: Priority.high,
        autoCancel: true,
        ongoing: false,
        actions: const [
          AndroidNotificationAction(
            _kCheckinYesAction,
            'صليت ✓',
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            _kCheckinNoAction,
            'لسا',
            cancelNotification: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(),
    );

    final now = DateTime.now();
    for (var repeat = 0; repeat < _kCheckinMaxRepeatsPerSlot; repeat++) {
      final fireTime = prayerTime.add(
        Duration(minutes: firstDelayMinutes + repeat * 10),
      );
      if (!fireTime.isBefore(boundary)) break;
      if (!fireTime.isAfter(now)) continue; // لا نجدول مواعيد مضت

      final scheduled = tz.TZDateTime.from(fireTime, tz.local);
      final id = _kCheckinIdBase + slotIndex * 10 + repeat;
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: 'متابعة صلاة ${prayer.nameAr}',
          body: '«أَحَبُّ الْأَعْمَالِ إِلَى اللَّهِ الصَّلَاةُ عَلَى وَقْتِهَا» — هل أتممت صلاة ${prayer.nameAr}؟',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          payload: payload,
        );
      } catch (e) {
        debugPrint(
          'جدولة دقيقة لمتابعة صلاة ${prayer.nameAr} فشلت، تراجع لجدولة تقريبية: $e',
        );
        await _plugin.zonedSchedule(
          id: id,
          title: 'متابعة صلاة ${prayer.nameAr}',
          body: '«أَحَبُّ الْأَعْمَالِ إِلَى اللَّهِ الصَّلَاةُ عَلَى وَقْتِهَا» — هل أتممت صلاة ${prayer.nameAr}؟',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      }
    }
  }

  /// الصلوات ذات السنن الرواتب المؤكَّدة
  static const _kRawatibTexts = {
    PrayerMoment.fajr: '«رَكْعَتَا الْفَجْرِ خَيْرٌ مِنَ الدُّنْيَا وَمَا فِيهَا» (صحيح مسلم) — سنة الفجر الراتبة',
    PrayerMoment.dhuhr: '«مَنْ صَلَّى قَبْلَ الظُّهْرِ أَرْبَعًا وَبَعْدَهَا أَرْبَعًا حَرَّمَهُ اللَّهُ عَلَى النَّارِ» (سنن الترمذي) — سنة الظهر الراتبة',
    PrayerMoment.maghrib: '«رَكْعَتَانِ بَعْدَ الْمَغْرِبِ» (متفق عليه) — من السنن الرواتب المؤكدة',
    PrayerMoment.isha: '«رَكْعَتَانِ بَعْدَ الْعِشَاءِ وَالوِتْرِ» (متفق عليه) — من السنن الرواتب المؤكدة',
  };

  /// يجدوِل تذكير "السنن الرواتب" الواحد لصلاة واحدة
  Future<void> _scheduleRawatibOne({
    required int slotIndex,
    required PrayerMoment prayer,
    required DateTime prayerTime,
    required DateTime boundary,
  }) async {
    final fireTime = prayer == PrayerMoment.fajr
        ? prayerTime.add(const Duration(minutes: 5))
        : prayerTime.add(const Duration(minutes: 15));
    final now = DateTime.now();
    if (!fireTime.isBefore(boundary)) return;
    if (!fireTime.isAfter(now)) return;

    final body = _kRawatibTexts[prayer];
    if (body == null) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kRawatibChannelId,
        _kRawatibChannelName,
        channelDescription: 'تذكير بأداء السنن الرواتب',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    final scheduled = tz.TZDateTime.from(fireTime, tz.local);
    final id = _kRawatibIdBase + slotIndex;
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: 'السنن الرواتب',
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('جدولة دقيقة لتذكير رواتب ${prayer.nameAr} فشلت، تراجع لجدولة تقريبية: $e');
      await _plugin.zonedSchedule(
        id: id,
        title: 'السنن الرواتب',
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  /// يجدوِل تنبيه "أذكار بعد الصلاة" الواحد لصلاة واحدة — بمدة
  /// [delayMinutes] بعد دخول وقتها (لا سلسلة متكررة، خلافاً لمتابعة "هل
  /// صليت؟"). بزرّي إجراء حقيقيين: "اقرأ الآن" يفتح شاشة الأذكار بعد
  /// الصلاة مباشرة (راجع [_handlePostPrayerAzkarResponse])، و"×" يغلق
  /// الإشعار بلا فتح ولا تسجيل أي شيء.
  Future<void> _schedulePostPrayerAzkarOne({
    required int slotIndex,
    required PrayerMoment prayer,
    required DateTime prayerTime,
    required DateTime boundary,
    required int delayMinutes,
  }) async {
    final fireTime = prayerTime.add(Duration(minutes: delayMinutes));
    final now = DateTime.now();
    if (!fireTime.isBefore(boundary)) return; // دخل وقت الصلاة التالية قبلها
    if (!fireTime.isAfter(now)) return; // لا نجدول مواعيد مضت

    final payload = '$_kPostPrayerAzkarPayloadPrefix$slotIndex';
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kPostPrayerAzkarChannelId,
        _kPostPrayerAzkarChannelName,
        channelDescription: 'تنبيه أذكار بعد الصلاة، بزرّي "اقرأ الآن"/"×"',
        importance: Importance.high,
        priority: Priority.high,
        autoCancel: true,
        actions: const [
          AndroidNotificationAction(
            _kPostPrayerAzkarReadAction,
            'اقرأ الآن',
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            _kPostPrayerAzkarDismissAction,
            '×',
            cancelNotification: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(),
    );

    final scheduled = tz.TZDateTime.from(fireTime, tz.local);
    final id = _kPostPrayerAzkarIdBase + slotIndex;
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: 'أذكار ما بعد صلاة ${prayer.nameAr}',
        body: 'تقبل الله طاعتكم — «أَسْتَغْفِرُ اللَّهَ، اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالإِكْرَامِ»',
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } catch (e) {
      debugPrint(
        'جدولة دقيقة لتنبيه أذكار ${prayer.nameAr} فشلت، تراجع لجدولة تقريبية: $e',
      );
      await _plugin.zonedSchedule(
        id: id,
        title: 'أذكار ما بعد صلاة ${prayer.nameAr}',
        body: 'تقبل الله طاعتكم — «أَسْتَغْفِرُ اللَّهَ، اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالإِكْرَامِ»',
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    }
  }

  /// إرسال إشعار فوري (لتشجيعات المجموعات وتنبيهات العبادات)
  Future<void> showInstantAlert({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_initialized) await initialize();
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'humam_instant_alerts',
            'تنبيهات وتشجيعات هُمَام',
            channelDescription: 'إشعارات تشجيع المجموعات والتذكيرات الفورية',
            importance: Importance.high,
            priority: Priority.high,
            autoCancel: true,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('showInstantAlert error: $e');
    }
  }

  /// تذكير قيام الليل — **جدولة دوّارة** (`_kReminderRotationDays` يوماً،
  /// إشعار مستقل بمعرّف مختلف لكل يوم) بدل التكرار الآلي القديم على مستوى
  /// النظام (`matchDateTimeComponents: DateTimeComponents.time`)، لأن ذاك
  /// النمط يُلزم كل التكرارات بنفس النص المُجدوَل أول مرة — لا يسمح بتنويع
  /// المحتوى يومياً. [messages] (راجع `reminder_messages.dart`) تُقرأ فهرسياً
  /// بالدوران (`day % messages.length`) — بطلب صاحب المشروع "خليهن متغيرات
  /// مش ثابتات كل يوم حديث او مقولة اسلامية". لا علاقة بحساب مواقيت الصلاة —
  /// وقت اختياري بحت يحدّده المستخدم بشاشة قيام الليل (`qiyam_screen.dart`).
  Future<void> scheduleQiyamReminder({
    required int hour,
    required int minute,
    List<String> messages = const [],
  }) async {
    if (!_initialized) await initialize();
    await cancelQiyamReminder();

    final body = messages.isEmpty
        ? const ['حان وقت التذكير الذي اخترته لقيام الليل']
        : messages;

    final now = tz.TZDateTime.now(tz.local);
    final todayAt = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    final startOffset = todayAt.isAfter(now) ? 0 : 1;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kQiyamChannelId,
        _kQiyamChannelName,
        channelDescription:
            'تذكير يومي بالساعة التي يختارها المستخدم لقيام الليل، بمحتوى متجدّد (حديث/مقولة مختلفة كل يوم)',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    for (var day = 0; day < _kReminderRotationDays; day++) {
      final scheduled = todayAt.add(Duration(days: startOffset + day));
      final id = _kQiyamNotifIdBase + day;
      final text = body[day % body.length];

      Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
        id: id,
        title: 'وقت قيام الليل',
        body: text,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: mode,
      );

      try {
        await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } catch (e) {
        debugPrint(
          'جدولة دقيقة لتذكير قيام الليل (يوم $day) فشلت، تراجع لجدولة تقريبية: $e',
        );
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    }
  }

  Future<void> cancelQiyamReminder() async {
    for (var day = 0; day < _kReminderRotationDays; day++) {
      await _plugin.cancel(id: _kQiyamNotifIdBase + day);
    }
  }

  /// راجع توثيق [scheduleQiyamReminder] أعلاه — نفس المبدأ بالضبط (جدولة
  /// دوّارة، محتوى متجدّد يومياً)، بقناة/مدى معرّفات مستقلَّين لتذكير الحفظ.
  Future<void> scheduleHifzReminder({
    required int hour,
    required int minute,
    List<String> messages = const [],
  }) async {
    if (!_initialized) await initialize();
    await cancelHifzReminder();

    final body = messages.isEmpty
        ? const ['حان وقت التذكير الذي اخترته لمتابعة حفظك']
        : messages;

    final now = tz.TZDateTime.now(tz.local);
    final todayAt = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    final startOffset = todayAt.isAfter(now) ? 0 : 1;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kHifzChannelId,
        _kHifzChannelName,
        channelDescription:
            'تذكير يومي بالساعة التي يختارها المستخدم لمتابعة الحفظ، بمحتوى متجدّد (حديث مختلف كل يوم)',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    for (var day = 0; day < _kReminderRotationDays; day++) {
      final scheduled = todayAt.add(Duration(days: startOffset + day));
      final id = _kHifzNotifIdBase + day;
      final text = body[day % body.length];

      Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
        id: id,
        title: 'وقت الحفظ',
        body: text,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: mode,
      );

      try {
        await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } catch (e) {
        debugPrint(
          'جدولة دقيقة لتذكير الحفظ (يوم $day) فشلت، تراجع لجدولة تقريبية: $e',
        );
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    }
  }

  Future<void> cancelHifzReminder() async {
    for (var day = 0; day < _kReminderRotationDays; day++) {
      await _plugin.cancel(id: _kHifzNotifIdBase + day);
    }
  }

  /// تذكير "حديث اليوم" — نفس مبدأ [scheduleQiyamReminder]/
  /// [scheduleHifzReminder] بالضبط (جدولة دوّارة، حديث مختلف كل يوم من
  /// `kCuratedDailyHadiths`)، بطلب صاحب المشروع "حديث اليوم بحب ينبعث
  /// كاشعار".
  Future<void> scheduleDailyHadithReminder({
    required int hour,
    required int minute,
    List<String> messages = const [],
  }) async {
    if (!_initialized) await initialize();
    await cancelDailyHadithReminder();

    final body = messages.isEmpty
        ? const ['حديث اليوم بانتظارك في التطبيق']
        : messages;

    final now = tz.TZDateTime.now(tz.local);
    final todayAt = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    final startOffset = todayAt.isAfter(now) ? 0 : 1;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kDailyHadithChannelId,
        _kDailyHadithChannelName,
        channelDescription:
            'تذكير يومي بحديث نبوي مختلف كل يوم بالساعة التي يختارها المستخدم',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    for (var day = 0; day < _kReminderRotationDays; day++) {
      final scheduled = todayAt.add(Duration(days: startOffset + day));
      final id = _kDailyHadithNotifIdBase + day;
      final text = body[day % body.length];

      Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
        id: id,
        title: 'حديث اليوم',
        body: text,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: mode,
      );

      try {
        await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } catch (e) {
        debugPrint(
          'جدولة دقيقة لتذكير حديث اليوم (يوم $day) فشلت، تراجع لجدولة تقريبية: $e',
        );
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    }
  }

  Future<void> cancelDailyHadithReminder() async {
    for (var day = 0; day < _kReminderRotationDays; day++) {
      await _plugin.cancel(id: _kDailyHadithNotifIdBase + day);
    }
  }

  /// تذكير "اسم من أسماء الله الحسنى" — نفس المبدأ تماماً، اسم مختلف كل
  /// يوم من الـ٩٩ اسماً (`NamesOfAllahData.items`).
  Future<void> scheduleDailyNameOfAllahReminder({
    required int hour,
    required int minute,
    List<String> messages = const [],
  }) async {
    if (!_initialized) await initialize();
    await cancelDailyNameOfAllahReminder();

    final body = messages.isEmpty
        ? const ['اسم من أسماء الله الحسنى بانتظارك في التطبيق']
        : messages;

    final now = tz.TZDateTime.now(tz.local);
    final todayAt = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    final startOffset = todayAt.isAfter(now) ? 0 : 1;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kDailyNameOfAllahChannelId,
        _kDailyNameOfAllahChannelName,
        channelDescription:
            'تذكير يومي باسم مختلف من أسماء الله الحسنى بالساعة التي يختارها المستخدم',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    for (var day = 0; day < _kReminderRotationDays; day++) {
      final scheduled = todayAt.add(Duration(days: startOffset + day));
      final id = _kDailyNameOfAllahNotifIdBase + day;
      final text = body[day % body.length];

      Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
        id: id,
        title: 'اسم من أسماء الله الحسنى',
        body: text,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: mode,
      );

      try {
        await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } catch (e) {
        debugPrint(
          'جدولة دقيقة لتذكير اسم من أسماء الله (يوم $day) فشلت، تراجع لجدولة تقريبية: $e',
        );
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    }
  }

  Future<void> cancelDailyNameOfAllahReminder() async {
    for (var day = 0; day < _kReminderRotationDays; day++) {
      await _plugin.cancel(id: _kDailyNameOfAllahNotifIdBase + day);
    }
  }

  /// تذكير يومي عام بمفتاح `category` (أذكار الصباح/المساء، الورد اليومي)
  /// — راجع [_kActivityReminderMeta]. لا شيء لو `category` غير مسجَّلة
  /// بالخريطة (دفاعي، لا يجب أن يحصل).
  Future<void> scheduleActivityReminder(
    String category, {
    required int hour,
    required int minute,
  }) async {
    final meta = _kActivityReminderMeta[category];
    if (meta == null) return;
    if (!_initialized) await initialize();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        meta.channelId,
        meta.channelName,
        channelDescription: meta.channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: meta.notifId,
      title: meta.title,
      body: meta.body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: mode,
      matchDateTimeComponents: DateTimeComponents.time,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint('جدولة دقيقة لتذكير $category فشلت، تراجع لجدولة تقريبية: $e');
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> cancelActivityReminder(String category) async {
    final meta = _kActivityReminderMeta[category];
    if (meta == null) return;
    await _plugin.cancel(id: meta.notifId);
  }

  /// الملخّص المسائي — **مختلف جوهرياً عن [scheduleActivityReminder]**: نص
  /// [body] هون **محسوب فعلياً وقت الاستدعاء** (صفحات/دقائق/أذكار/صلوات
  /// اليوم الحقيقية، راجع `UserRepository.eveningSummaryStatsToday`) لا
  /// نص ثابت من خريطة — فلا نستخدم `matchDateTimeComponents: .time`
  /// (يعني "كرّر نفس هذا الإشعار كل يوم بنفس المحتوى")، بل جدولة **مرّة
  /// واحدة فقط** لأقرب موعد `hour:minute` قادم. **الحل الوحيد المتاح
  /// لمحتوى "حيّ" بلا حزمة مهام خلفية جديدة**: يُعاد استدعاء هذه الدالة
  /// (تُلغي القديمة وتُجدوِل بمحتوى مُحدَّث) عند كل إقلاع تطبيق **وكل مرّة
  /// يُفتح فيها التطبيق** (راجع `main.dart`) — فالمحتوى يعكس نشاط المستخدم
  /// حتى آخر مرّة فتح التطبيق قبل الموعد، لا اللحظة الفعلية للإشعار (نفس
  /// قيد "يحتاج فتح التطبيق لتحديث المحتوى" الموثَّق لتذكيرَي القيام/الحفظ).
  Future<void> scheduleEveningSummary({
    required int hour,
    required int minute,
    required String body,
  }) async {
    if (!_initialized) await initialize();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kEveningSummaryChannelId,
        _kEveningSummaryChannelName,
        channelDescription:
            'ملخّص يومي محفّز لصفحات القراءة/دقائق التلاوة/الأذكار/الصلوات',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: _kEveningSummaryNotifId,
      title: 'ملخّص يومك',
      body: body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: mode,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint('جدولة دقيقة للملخّص المسائي فشلت، تراجع لجدولة تقريبية: $e');
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> cancelEveningSummary() async {
    await _plugin.cancel(id: _kEveningSummaryNotifId);
  }

  /// ملخّص نهاية الأسبوع — نفس فكرة [scheduleEveningSummary] بالضبط
  /// (محتوى محسوب فعلياً وقت الاستدعاء، لا نص ثابت، فلا `matchDateTimeComponents:
  /// .time`؛ جدولة **مرّة واحدة فقط** لأقرب [weekday] قادم، ويُعاد استدعاؤها
  /// بكل إقلاع من `main.dart` لتحديث المحتوى — راجع نفس القيد الموثَّق هناك).
  /// [weekday] يطابق ثوابت `DateTime.friday` وغيرها؛ الافتراضي الجمعة لأنها
  /// نهاية الأسبوع الثابت المستخدَم بـ`weekly_report_screen.dart`
  /// (السبت..الجمعة).
  Future<void> scheduleWeeklySummary({
    required int hour,
    required int minute,
    required String body,
    int weekday = DateTime.friday,
  }) async {
    if (!_initialized) await initialize();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kWeeklySummaryChannelId,
        _kWeeklySummaryChannelName,
        channelDescription: 'ملخّص أسبوعي للدرجة الإيمانية الموحَّدة (فرائض/حفظ/أذكار/قيام/ختمة)',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: _kWeeklySummaryNotifId,
      title: 'ملخّص أسبوعك',
      body: body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: mode,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint('جدولة دقيقة لملخّص الأسبوع فشلت، تراجع لجدولة تقريبية: $e');
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> cancelWeeklySummary() async {
    await _plugin.cancel(id: _kWeeklySummaryNotifId);
  }

  /// تذكير يومي لعادة مخصّصة واحدة (`habitId`) — راجع توثيق
  /// [_kCustomHabitNotifIdBase]. نفس بنية [scheduleActivityReminder] حرفياً،
  /// بمعرّف/عنوان مُشتقَّين من العادة نفسها بدل خريطة ثابتة.
  Future<void> scheduleCustomHabitReminder(
    int habitId, {
    required String title,
    required int hour,
    required int minute,
  }) async {
    if (!_initialized) await initialize();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kCustomHabitChannelId,
        _kCustomHabitChannelName,
        channelDescription:
            'تذكير يومي بالساعة التي يختارها المستخدم لعاداته المخصّصة',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: _kCustomHabitNotifIdBase + habitId,
      title: title,
      body: 'حان وقت التذكير الذي اخترته لعادة "$title"',
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: mode,
      matchDateTimeComponents: DateTimeComponents.time,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint(
        'جدولة دقيقة لتذكير عادة "$title" فشلت، تراجع لجدولة تقريبية: $e',
      );
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> cancelCustomHabitReminder(int habitId) async {
    await _plugin.cancel(id: _kCustomHabitNotifIdBase + habitId);
  }

  /// معرّف إشعار مستقر (خانة ثابتة ١-١٠٠) لتحدٍ جماعي معيّن — نفس `challengeId`
  /// يُنتج دائماً نفس المعرّف على نفس الجهاز، فتُلغي إعادة الجدولة (لو تغيّر
  /// الموعد النهائي) الإشعار القديم تلقائياً بدل تكديس نسخ متعددة.
  int _groupChallengeReminderId(String challengeId) =>
      _kGroupChallengeReminderIdBase +
      (challengeId.hashCode.abs() % _kGroupChallengeReminderSlots);

  /// تذكير محلي واحد قبل يوم كامل من الموعد النهائي لتحدٍ جماعي نشط —
  /// يُجدوَل على جهاز كل عضو عند الانضمام لتحدٍ (أو عرض تفاصيله) بلا أي
  /// خادم دفع (Push) بهذا المشروع. لو الموعد المتبقي أقل من يوم أصلاً وقت
  /// الاستدعاء، لا نجدول شيئاً (فات الأوان لتذكير "باقي يوم"). **تبسيط
  /// متعمَّد**: النص عام يشجّع على الإنجاز بلا فحص تحقّق فعلي وقت الإطلاق
  /// (لا قدرة على استعلام Firestore من دالة استدعاء الإشعار بخلفية معزولة)
  /// — لا ضرر حقيقي بتذكير عضو أنجز هدفه أصلاً بأن "تحدياً ينتهي غداً".
  /// يجدول إشعاراً عبر `exactAllowWhileIdle` مع تراجع آمن لـ
  /// `inexactAllowWhileIdle` عند رفض إذن المنبّهات الدقيقة (Android 14+)،
  /// وحراسة ضد فصل الـ`Activity` أو أخطاء القناة.
  Future<void> _zonedScheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    DateTimeComponents? matchDateTimeComponents,
    String label = 'إشعار',
    bool respectQuietHours = false,
  }) async {
    if (respectQuietHours) {
      final quiet = await loadQuietHoursConfig();
      if (quiet.containsHour(scheduledDate.hour)) {
        debugPrint('تخطّي "$label" لوقوعه ضمن أوقات الهدوء');
        return;
      }
    }
    Future<void> run(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: notificationDetails,
          androidScheduleMode: mode,
          matchDateTimeComponents: matchDateTimeComponents,
        );

    try {
      await run(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint('جدولة دقيقة لـ"$label" فشلت، تراجع لجدولة تقريبية: $e');
      try {
        await run(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (inner) {
        debugPrint('جدولة تقريبية لـ"$label" فشلت: $inner');
      }
    }
  }

  Future<void> scheduleGroupChallengeDeadlineReminder({
    required String challengeId,
    required String challengeTitle,
    required DateTime endDate,
  }) async {
    if (!_initialized) await initialize();

    final reminderAt = tz.TZDateTime.from(
      endDate.subtract(const Duration(days: 1)),
      tz.local,
    );
    final now = tz.TZDateTime.now(tz.local);
    if (!reminderAt.isAfter(now)) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kGroupChallengeReminderChannelId,
        _kGroupChallengeReminderChannelName,
        channelDescription: 'تذكير قبل يوم من انتهاء تحدٍ جماعي بمجموعة الصحبة',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _zonedScheduleWithFallback(
      id: _groupChallengeReminderId(challengeId),
      title: 'باقي يوم على انتهاء تحدي "$challengeTitle"',
      body: 'أكمل هدفك الآن قبل انتهاء المهلة — بادر بمزيد من التقدّم مع مجموعتك',
      scheduledDate: reminderAt,
      notificationDetails: details,
      label: 'تذكير التحدي الجماعي "$challengeTitle"',
      respectQuietHours: true,
    );
  }

  Future<void> cancelGroupChallengeDeadlineReminder(String challengeId) async {
    await _plugin.cancel(id: _groupChallengeReminderId(challengeId));
  }

  /// جدولة تذكير يومي عام بمعرّف ومحتوى ووقت محدّد
  Future<void> scheduleDailyReminder({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {
    if (!_initialized) await initialize();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kCustomHabitChannelId,
        _kCustomHabitChannelName,
        channelDescription: 'تذكيرات يومية مخصّصة يضبطها المستخدم داخل التطبيق',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: mode,
      matchDateTimeComponents: DateTimeComponents.time,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint('جدولة التذكير اليومي "$title" فشلت، تراجع لجدولة تقريبية: $e');
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  /// جدولة تذكير لمجموعة الصحبة (تذكير موقوت أو يومي متكرر في ساعة معيّنة).
  Future<void> scheduleGroupMemberReminder({
    required String key,
    required String title,
    required String body,
    required int hour,
    required int minute,
    bool daily = false,
  }) async {
    if (!_initialized) await initialize();

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kGroupChallengeReminderChannelId,
        _kGroupChallengeReminderChannelName,
        channelDescription: 'تنبيهات وتذكيرات مرسلة ومجدولة ضمن مجموعة الصحبة',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    final id = 895000 + (key.hashCode.abs() % 4000);
    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: mode,
      matchDateTimeComponents: daily ? DateTimeComponents.time : null,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint('جدولة تذكير الصحبة "$title" فشلت، تراجع لجدولة تقريبية: $e');
      try {
        await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (inner) {
        debugPrint('فشلت الجدولة التقريبية لتذكير الصحبة: $inner');
      }
    }
  }

  /// راجع توثيق [_kImsakChannelId] بالأعلى وموقع الاستدعاء بـ[rescheduleUpcoming]
  /// — إشعار عادي بلا صوت أذان (قناة/أهمية منفصلتان)، `_kImsakMinutesBeforeFajr`
  /// دقيقة قبل وقت الفجر المحسوب فعلياً.
  Future<void> _scheduleImsakReminder(int dayOffset, DateTime fajrTime) async {
    final fireTime = fajrTime.subtract(
      const Duration(minutes: _kImsakMinutesBeforeFajr),
    );
    if (!fireTime.isAfter(DateTime.now())) return;

    final scheduled = tz.TZDateTime.from(fireTime, tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kImsakChannelId,
        _kImsakChannelName,
        channelDescription:
            'تذكير قرب الإمساك خلال شهر رمضان فقط، تلقائياً بلا إعداد',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: _kImsakIdBase + dayOffset,
      title: 'تذكير بالسحور والإمساك',
      body:
          '«تَسَحَّرُوا فَإِنَّ فِي السَّحُورِ بَرَكَةً» — اقترب وقت أذان الفجر ($_kImsakMinutesBeforeFajr دقائق)',
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: mode,
    );

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (e) {
      debugPrint('جدولة دقيقة لتذكير الإمساك فشلت، تراجع لجدولة تقريبية: $e');
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> _schedulePreAdhanOne(
    int id,
    PrayerMoment moment,
    DateTime preTime,
    int minutesBefore,
  ) async {
    final scheduled = tz.TZDateTime.from(preTime, tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kSunnahChannelId,
        _kSunnahChannelName,
        channelDescription: 'تذكير قبل أذان الصلاة للاستعداد والوضوء',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _zonedScheduleWithFallback(
      id: id,
      title: 'الاستعداد لصلاة ${moment.nameAr}',
      body:
          'اقترب موعد أذان ${moment.nameAr} ($minutesBefore دقائق) — أسبغ الوضوء وتأهب للقاء ربك',
      scheduledDate: scheduled,
      notificationDetails: details,
      label: 'تذكير قبل الأذان (${moment.nameAr})',
    );
  }

  Future<void> cancelAllIqamahReminders() async {
    for (var i = 0; i < 20; i++) {
      await _plugin.cancel(id: _kIqamahIdBase + i);
    }
  }

  Future<void> _scheduleIqamahOne(
    int id,
    PrayerMoment moment,
    DateTime iqamahTime,
    int minutesAfter,
  ) async {
    final scheduled = tz.TZDateTime.from(iqamahTime, tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kIqamahChannelId,
        _kIqamahChannelName,
        channelDescription: 'تنبيه عند حلول موعد إقامة الصلاة',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _zonedScheduleWithFallback(
      id: id,
      title: 'إقامة صلاة ${moment.nameAr}',
      body: 'حان موعد الإقامة — «أَقِيمُوا صُفُوفَكُمْ وَتَرَاصُّوا»، تقبل الله طاعتكم',
      scheduledDate: scheduled,
      notificationDetails: details,
      label: 'إشعار الإقامة (${moment.nameAr})',
    );
  }

  Future<void> _scheduleOne(
    int id,
    PrayerMoment moment,
    DateTime time,
    String voiceId, {
    String mode = 'adhan',
  }) async {
    final scheduled = tz.TZDateTime.from(time, tz.local);
    final voice = adhanVoiceById(voiceId);

    final adhanPayload = '$_kAdhanPayloadPrefix${moment.nameAr}|${moment.name}|$id';
    const adhanActions = [
      AndroidNotificationAction(
        _kAdhanAzkarAction,
        'أذكار بعد الصلاة',
        cancelNotification: true,
      ),
      AndroidNotificationAction(
        _kAdhanSnoozeAction,
        'تأجيل ١٠ دقائق',
        cancelNotification: true,
      ),
    ];

    NotificationDetails details;
    if (mode == 'silent') {
      details = const NotificationDetails(
        android: AndroidNotificationDetails(
          'adhan_silent_ch',
          'إشعارات صامتة للصلاة',
          channelDescription: 'تنبيه صامت عند دخول وقت الصلاة',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: false,
          actions: adhanActions,
        ),
        iOS: DarwinNotificationDetails(presentSound: false),
      );
    } else if (mode == 'tone') {
      details = const NotificationDetails(
        android: AndroidNotificationDetails(
          'adhan_tone_ch',
          'تنبيهات قصيرة للصلاة',
          channelDescription: 'نغمة إشعار قصيرة عند دخول وقت الصلاة',
          importance: Importance.high,
          priority: Priority.high,
          actions: adhanActions,
        ),
        iOS: DarwinNotificationDetails(),
      );
    } else {
      details = NotificationDetails(
        android: AndroidNotificationDetails(
          _adhanChannelId(voiceId),
          _adhanChannelName(voiceId),
          channelDescription: 'تنبيه عند دخول وقت كل صلاة',
          importance: Importance.max,
          priority: Priority.max,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          sound:
              (voice.isSystemDefault || voice.notificationSoundResource == null)
              ? null
              : RawResourceAndroidNotificationSound(
                  voice.notificationSoundResource!,
                ),
          actions: adhanActions,
        ),
        iOS: const DarwinNotificationDetails(),
      );
    }

    try {
      await _plugin.zonedSchedule(
        id: id,
        title: 'أذان صلاة ${moment.nameAr}',
        body: 'الله أكبر، الله أكبر — حان موعد صلاة ${moment.nameAr}',
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        payload: adhanPayload,
      );
    } catch (e) {
      debugPrint(
        'جدولة alarmClock لإشعار ${moment.nameAr} فشلت، تراجع لـ exactAllowWhileIdle: $e',
      );
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: 'أذان صلاة ${moment.nameAr}',
          body: 'الله أكبر، الله أكبر — حان موعد صلاة ${moment.nameAr}',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          payload: adhanPayload,
        );
      } catch (e2) {
        debugPrint(
          'جدولة دقيقة لإشعار ${moment.nameAr} فشلت، تراجع لجدولة تقريبية: $e2',
        );
        await _plugin.zonedSchedule(
          id: id,
          title: 'أذان صلاة ${moment.nameAr}',
          body: 'الله أكبر، الله أكبر — حان موعد صلاة ${moment.nameAr}',
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: adhanPayload,
        );
      }
    }
  }

  // =========================================================================
  // --- تنبيهات السنن والأيام الفاضلة (الكهف، الصلاة على النبي، الصيام) ---
  // =========================================================================

  /// تذكير سورة الكهف صباح كل يوم جمعة (الساعة 09:00 صباحاً)
  Future<void> scheduleFridayKahfReminder({
    required bool enabled,
    int hour = 9,
    int minute = 0,
  }) async {
    if (!_initialized) await initialize();
    await _plugin.cancel(id: _kKahfNotifId);
    if (!enabled) return;

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (scheduled.weekday != DateTime.friday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kSunnahChannelId,
        _kSunnahChannelName,
        channelDescription: 'تذكير بقراءة سورة الكهف يوم الجمعة',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    try {
      await _plugin.zonedSchedule(
        id: _kKahfNotifId,
        title: 'سورة الكهف',
        body: 'نورٌ ما بين الجمعتين — لا تنسَ قراءة سورة الكهف اليوم',
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (e) {
      debugPrint('جدولة تذكير سورة الكهف: $e');
      await _plugin.zonedSchedule(
        id: _kKahfNotifId,
        title: 'سورة الكهف',
        body: 'نورٌ ما بين الجمعتين — لا تنسَ قراءة سورة الكهف اليوم',
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  /// تذكير الصلاة على النبي ﷺ: ليلة الجمعة (الخميس 08:30 م) وصباح الجمعة
  /// (10:00 ص). `scheduleEve`/`scheduleFriday` يسمحان بتعطيل أحد الوقتين
  /// فقط بينما يبقى الآخر — تُستخدَم لو أحد الوقتين تحوّل لتكرار عام
  /// (راجع [scheduleRepeatingReminder]) والآخر بقي "مرة واحدة".
  Future<void> scheduleFridaySalawatReminder({
    required bool enabled,
    int fridayHour = 10,
    int fridayMinute = 0,
    int eveHour = 20,
    int eveMinute = 30,
    bool scheduleEve = true,
    bool scheduleFriday = true,
  }) async {
    if (!_initialized) await initialize();
    await _plugin.cancel(id: _kThursdaySalawatNotifId);
    await _plugin.cancel(id: _kFridaySalawatNotifId);
    if (!enabled) return;

    final now = tz.TZDateTime.now(tz.local);

    // 1. تذكير ليلة الجمعة (مساء الخميس)
    var thursdayNight = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      eveHour,
      eveMinute,
    );
    while (thursdayNight.weekday != DateTime.thursday ||
        !thursdayNight.isAfter(now)) {
      thursdayNight = thursdayNight.add(const Duration(days: 1));
    }

    // 2. تذكير يوم الجمعة (صباح الجمعة)
    var friday = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      fridayHour,
      fridayMinute,
    );
    while (friday.weekday != DateTime.friday || !friday.isAfter(now)) {
      friday = friday.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kSunnahChannelId,
        _kSunnahChannelName,
        channelDescription: 'تذكير بالصلاة على النبي ﷺ ليلة الجمعة ويوم الجمعة',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    try {
      // جدولة ليلة الجمعة
      if (scheduleEve) {
        await _plugin.zonedSchedule(
          id: _kThursdaySalawatNotifId,
          title: 'ليلة الجمعة المباركة — الصلاة على النبي ﷺ',
          body:
              'إن من أفضل أيامكم يوم الجمعة، فأكثروا عليّ من الصلاة فيه فإن صلاتكم معروضة عليّ',
          scheduledDate: thursdayNight,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }

      // جدولة يوم الجمعة صباحاً
      if (scheduleFriday) {
        await _plugin.zonedSchedule(
          id: _kFridaySalawatNotifId,
          title: 'يوم الجمعة — الصلاة على النبي ﷺ',
          body:
              'أكثروا من الصلاة والسلام على نبينا محمد ﷺ في هذا اليوم المبارك',
          scheduledDate: friday,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } catch (e) {
      debugPrint('جدولة تذكير الصلاة على النبي: $e');
      if (scheduleEve) {
        await _plugin.zonedSchedule(
          id: _kThursdaySalawatNotifId,
          title: 'ليلة الجمعة المباركة — الصلاة على النبي ﷺ',
          body:
              'إن من أفضل أيامكم يوم الجمعة، فأكثروا عليّ من الصلاة فيه فإن صلاتكم معروضة عليّ',
          scheduledDate: thursdayNight,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
      if (scheduleFriday) {
        await _plugin.zonedSchedule(
          id: _kFridaySalawatNotifId,
          title: 'يوم الجمعة — الصلاة على النبي ﷺ',
          body:
              'أكثروا من الصلاة والسلام على نبينا محمد ﷺ في هذا اليوم المبارك',
          scheduledDate: friday,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
  }

  /// تذكير صيام الإثنين والخميس (مساء الأحد والأربعاء الساعة 20:30)
  Future<void> scheduleFastingReminders({
    required bool enabled,
    int hour = 20,
    int minute = 30,
  }) async {
    if (!_initialized) await initialize();
    await _plugin.cancel(id: _kMondayFastingNotifId);
    await _plugin.cancel(id: _kThursdayFastingNotifId);
    if (!enabled) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kSunnahChannelId,
        _kSunnahChannelName,
        channelDescription: 'تذكير بصيام الإثنين والخميس',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    final now = tz.TZDateTime.now(tz.local);

    // تذكير الإثنين (يُجدوَل مساء الأحد)
    var sunday = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (sunday.weekday != DateTime.sunday || !sunday.isAfter(now)) {
      sunday = sunday.add(const Duration(days: 1));
    }

    // تذكير الخميس (يُجدوَل مساء الأربعاء)
    var wednesday = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (wednesday.weekday != DateTime.wednesday || !wednesday.isAfter(now)) {
      wednesday = wednesday.add(const Duration(days: 1));
    }

    await _zonedScheduleWithFallback(
      id: _kMondayFastingNotifId,
      title: 'تذكير بصيام غداً الإثنين',
      body:
          'تُعرض الأعمال يوم الإثنين والخميس، فأحب أن يُعرض عملي وأنا صائم — نوِّ الصيام',
      scheduledDate: sunday,
      notificationDetails: details,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      label: 'تذكير صيام الإثنين',
    );
    await _zonedScheduleWithFallback(
      id: _kThursdayFastingNotifId,
      title: 'تذكير بصيام غداً الخميس',
      body: 'سنة نبوية مباركة — تذكير بصيام يوم الخميس غداً',
      scheduledDate: wednesday,
      notificationDetails: details,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      label: 'تذكير صيام الخميس',
    );
  }

  /// تذكير صيام الأيام البيض (١٣، ١٤، ١٥ من كل شهر هجري)
  Future<void> scheduleWhiteDaysReminder({
    required bool enabled,
    int hour = 20,
    int minute = 30,
  }) async {
    if (!_initialized) await initialize();
    await _plugin.cancel(id: _kWhiteDaysNotifId);
    if (!enabled) return;

    final now = DateTime.now();
    final tzNow = tz.TZDateTime.now(tz.local);
    tz.TZDateTime? scheduled;

    // نبحث عن اليوم الـ ١٢ الهجري القادم الذي يقع وقت تنبيهه في المستقبل (حتى 65 يوماً للأمام لتغطية رمضان أو فوات موعد اليوم)
    for (var dayOffset = 0; dayOffset < 65; dayOffset++) {
      final d = now.add(Duration(days: dayOffset));
      final h = HijriCalendar.fromDate(d);
      // نستثني رمضان (الصيام فريضة كاملة) وليلة 13 ذي الحجة (13 ذو الحجة من أيام التشريق المحرم صيامها)
      if (h.hMonth == 9 || (h.hMonth == 12 && h.hDay == 12)) continue;

      if (h.hDay == 12) {
        final candidate = tz.TZDateTime(
          tz.local,
          d.year,
          d.month,
          d.day,
          hour,
          minute,
        );
        if (candidate.isAfter(tzNow)) {
          scheduled = candidate;
          break;
        }
      }
    }

    if (scheduled == null) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kSunnahChannelId,
        _kSunnahChannelName,
        channelDescription: 'تذكير بصيام الأيام البيض (١٣، ١٤، ١٥ هجري)',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _zonedScheduleWithFallback(
      id: _kWhiteDaysNotifId,
      title: 'تذكير بصيام الأيام البيض',
      body:
          'صيام ثلاثة أيام من كل شهر صيام الدهر كله (١٣، ١٤، ١٥) — تبدأ غداً بإذن الله',
      scheduledDate: scheduled,
      notificationDetails: details,
      label: 'تذكير الأيام البيض',
    );
  }
}
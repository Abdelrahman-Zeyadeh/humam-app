/// نماذج بيانات المستخدم المستخدمة مع [UserRepository] — مفكّكة من
/// `user_repository.dart` الأصلي لتقليل حجم الملف، مع إعادة تصديرها
/// من `user_repository.dart` نفسها حتى لا ينكسر أي مستهلك قديم.
library;

/// خطة ختمة — **أكثر من خطة ممكنة بنفس الوقت** (`id` يميّز كل واحدة)، نفس
/// مبدأ [HifzPlan] بالضبط. **تقدّم مستقل لكل خطة** (`currentPage`) عن
/// `ReadingProgress.lastPage` العام — بطلب صاحب المشروع صراحة: خطة الختمة
/// تبدأ من نقطة يختارها المستخدم بنفسه ([startPage]، ليست بالضرورة
/// صفحة ١)، و"التقدّم يكون مختلف عن التقدّم الحالي" — نفس مبدأ
/// [HifzPlan.currentAyahId] بالضبط، يُحدَّث فقط أثناء "تابع القراءة" لهذه
/// الخطة تحديداً (`MushafScreen.khatmaPracticeMode`/`khatmaPlanId`)، لا
/// أي تصفّح عادي آخر.
class KhatmaPlan {
  const KhatmaPlan({
    required this.id,
    required this.startDate,
    required this.targetDays,
    required this.startPage,
    required this.currentPage,
    this.lastPositionPage,
    int? baselinePage,
    this.pagesReadCount = 0,
    this.todayPagesRead = 0,
    this.compensationPagesPerDay,
    this.compensationStartDate,
  }) : baselinePage = baselinePage ?? (startPage - 1);
  final int id;
  final DateTime startDate;
  final int targetDays;
  final int startPage;

  /// أبعد صفحة وصل إليها التقدّم — **للعرض/المشاركة فقط**؛ حساب
  /// `pagesRead` صار من سجل القراءة الفعلي ([pagesReadCount]) لا من هذا
  /// الحقل، كي لا تحتسب قفزة «انتقال فقط» قراءةً.
  final int currentPage;

  /// آخر صفحة فُتحت فعلاً بالخطة (زر «متابعة» يفتحها) — لا تتأثّر بالرجوع
  /// للخلف ولا بالقفزات غير المحتسبة.
  final int? lastPositionPage;

  /// آخر صفحة محسوبة ضمن التقدّم قبل بدء سجل `KhatmaReadingLog` (ترقية/
  /// استعادة سحابية/تعديل يدوي). الخطط الجديدة = `startPage - 1`.
  final int baselinePage;

  /// عدد الصفحات الفريدة المسجَّلة فعلاً بعد [baselinePage].
  final int pagesReadCount;

  /// عدد الصفحات الفريدة المسجَّلة اليوم (من سجل الختمة، لا من الجدول).
  final int todayPagesRead;

  /// خطة تعويض اختيارية: عدد الصفحات اليومي الذي اختاره المستخدم (٢/٤/٦)
  /// بعد تأخّره عن الجدول الأصلي. `null` = لا تعويض، نعود للجدول.
  final int? compensationPagesPerDay;

  /// أول يوم لخطة التعويض — يُحسب منه تاريخ الانتهاء الجديد.
  final DateTime? compensationStartDate;

  /// عدد الصفحات المتبقّية للختمة كاملة من نقطة البداية المختارة —
  /// ٦٠٤ لو بدأت من الصفحة ١.
  int get totalPagesToRead => (604 - startPage + 1).clamp(0, 604);

  /// متوسط الوتيرة الاسمية (للعرض التقريبي فقط) — الورد الفعلي هو
  /// [todayTarget] الموزَّع بالعدل، أو [compensationPagesPerDay] أثناء
  /// خطة التعويض.
  int get dailyPages {
    final compensation = compensationPagesPerDay;
    if (isCompensating && compensation != null) return compensation;
    return targetDays <= 0
        ? totalPagesToRead
        : (totalPagesToRead / targetDays).ceil();
  }

  /// آخر يوم في الخطة نفسها (وليس اليوم الذي يليها) — يتغيّر تلقائياً
  /// أثناء خطة التعويض ليعكس الوتيرة الجديدة.
  DateTime get expectedEndDate {
    if (isCompensating && compensationStartDate != null) {
      return compensationEndDate;
    }
    return startDate.add(Duration(days: targetDays > 0 ? targetDays - 1 : 0));
  }

  /// هل خطة التعويض نشطة الآن؟
  bool get isCompensating =>
      compensationPagesPerDay != null &&
      compensationPagesPerDay! > 0 &&
      !isCompleted;

  /// عدد الأيام اللازمة لإتمام المتبقّي بالوتيرة المختارة.
  int get compensationDaysNeeded {
    final perDay = compensationPagesPerDay;
    if (perDay == null || perDay <= 0) return 0;
    final remaining = remainingPages;
    if (remaining <= 0) return 0;
    return (remaining / perDay).ceil().clamp(1, 604);
  }

  /// تاريخ الانتهاء الجديد بعد اعتماد وتيرة التعويض.
  DateTime get compensationEndDate {
    final start = compensationStartDate ?? startDate;
    final base = DateTime(start.year, start.month, start.day);
    final days = compensationDaysNeeded;
    return base.add(Duration(days: days > 0 ? days - 1 : 0));
  }

  int get daysElapsed {
    final days = targetDays < 1 ? 1 : targetDays;
    return rawDaysElapsed.clamp(1, days);
  }

  /// عدد الأيام التقويمية المنقضية الفعلي بلا تقييد بـ targetDays
  int get rawDaysElapsed {
    final now = DateTime.now();
    final startCal = DateTime.utc(
      startDate.year,
      startDate.month,
      startDate.day,
    );
    final todayCal = DateTime.utc(now.year, now.month, now.day);
    return todayCal.difference(startCal).inDays + 1;
  }

  /// الصفحات التي يجب أن تكون مقروءة بنهاية اليوم رقم [day] (من ١) —
  /// توزيع عادل يصل بالضبط إلى [totalPagesToRead] بنهاية الخطة.
  int pagesByEndOfDay(int day) {
    final total = totalPagesToRead;
    if (total <= 0) return 0;
    final days = targetDays < 1 ? 1 : targetDays;
    final d = day.clamp(0, days);
    return (total * d / days).ceil().clamp(0, total);
  }

  /// آخر صفحة يجب أن يكون المستخدم قد قرأها بنهاية الأمس.
  int get pageAtStartOfToday =>
      startPage - 1 + pagesByEndOfDay(daysElapsed - 1);

  /// آخر صفحة يجب الوصول إليها بنهاية اليوم الحالي — **للعرض فقط**
  /// («متأخر/على الخطة»)، لا تُستخدم للتنقّل ولا لاحتساب القراءة.
  int get expectedPageByNow => startPage - 1 + pagesByEndOfDay(daysElapsed);

  /// مقدار ورد اليوم الحالي — ثابت خلال اليوم ولا يتغيّر بتقدّم المستخدم.
  /// أثناء التعويض يساوي الوتيرة المختارة (أو المتبقّي إن كان أقل).
  int get todayTarget {
    if (isCompensating) {
      final perDay = compensationPagesPerDay!;
      final remaining = remainingPages;
      return remaining < perDay ? remaining : perDay;
    }
    return expectedPageByNow - pageAtStartOfToday;
  }

  int get _baselinePages =>
      (baselinePage - startPage + 1).clamp(0, totalPagesToRead);

  /// الصفحات المقروءة فعلاً (الأساس المحسوب مسبقاً + الصفحات المسجَّلة
  /// الفريدة). لا تتأثّر بقفزات «انتقال فقط» ولا بالرجوع للخلف.
  int get pagesRead =>
      (_baselinePages + pagesReadCount).clamp(0, totalPagesToRead);

  /// نسبة تقدّم **هذه الخطة تحديداً** (لا القراءة العامة) — من [startPage]
  /// إلى [currentPage] مقارنة بـ[totalPagesToRead].
  double get progress =>
      totalPagesToRead <= 0 ? 0 : pagesRead / totalPagesToRead;

  int get remainingPages => totalPagesToRead - pagesRead;

  /// ما قرأه المستخدم اليوم من ورد اليوم (مقيَّد بحجم الورد).
  int get readToday => todayPagesRead.clamp(0, todayTarget);

  /// المتبقّي فعلاً لإتمام ورد اليوم (٠ لو أُتمّ أو اكتملت الختمة).
  int get remainingToday =>
      isCompleted ? 0 : (todayTarget - todayPagesRead).clamp(0, todayTarget);

  bool get isTodayDone =>
      isCompleted || (todayTarget > 0 && todayPagesRead >= todayTarget);

  bool get isCompleted =>
      totalPagesToRead > 0 && pagesRead >= totalPagesToRead;

  /// الصفحة التي يفتحها «متابعة»: آخر موضع فعلي، لا `expectedPageByNow`.
  int get resumePage {
    final last = lastPositionPage;
    if (last != null && last >= startPage) return last.clamp(1, 604);
    if (currentPage >= startPage) return currentPage.clamp(1, 604);
    return startPage.clamp(1, 604);
  }

  /// الصفحة المعروضة/التي يفتحها المصحف — لا تُظهر «صفحة ٠».
  int get displayPage {
    final p = currentPage > resumePage ? currentPage : resumePage;
    return p < startPage ? startPage : p.clamp(1, 604);
  }

  /// أول صفحة لم تُقرأ بعد في هذه الخطة — نقطة فتح «متابعة/التالي».
  int get nextReadPage => resumePage;

  /// آخر صفحة في أول يوم بالجدول لم يُنجَز بعد — أساس زر «التالي» بعد إتمام
  /// ورد اليوم. يدعم القراءة المتقدّمة: يتخطّى كل الأيام المنتهية سابقاً
  /// (لو قرأ المستخدم أكثر من ورد يومه) بلا حاجة لحفظ تاريخ الإتمام.
  int get nextScheduledEndPage {
    final days = targetDays < 1 ? 1 : targetDays;
    for (var day = 1; day <= days; day++) {
      final end = startPage - 1 + pagesByEndOfDay(day);
      if (end > currentPage) return end.clamp(0, 604);
    }
    return 604;
  }

  /// نهاية الورد الذي يجب فتحه الآن: من [resumePage] (آخر موضع فعلي) وليس
  /// من `expectedPageByNow`. بعد إتمام اليوم يفتح ورداً جديداً بمقدار
  /// [todayTarget]، وقبل إتمامه يفتح فقط المتبقّي فعلاً من ورد اليوم.
  int get activePortionEndPage {
    if (isCompleted) return 604;
    final portionSize = todayTarget > 0 ? todayTarget : dailyPages;
    final start = resumePage;
    if (isTodayDone) {
      // بعد إتمام اليوم: نتبع الجدول (نهاية الورد التالي) بدل إضافة حجم
      // ثابت قد يسبق الجدول بيوم.
      return nextScheduledEndPage.clamp(start, 604);
    }
    final remaining = remainingToday > 0 ? remainingToday : portionSize;
    return (start + remaining - 1).clamp(start, 604);
  }

  KhatmaPlan copyWith({
    int? currentPage,
    int? lastPositionPage,
    int? baselinePage,
    int? pagesReadCount,
    int? todayPagesRead,
    int? compensationPagesPerDay,
    DateTime? compensationStartDate,
    bool clearCompensation = false,
  }) => KhatmaPlan(
    id: id,
    startDate: startDate,
    targetDays: targetDays,
    startPage: startPage,
    currentPage: currentPage ?? this.currentPage,
    lastPositionPage: lastPositionPage ?? this.lastPositionPage,
    baselinePage: baselinePage ?? this.baselinePage,
    pagesReadCount: pagesReadCount ?? this.pagesReadCount,
    todayPagesRead: todayPagesRead ?? this.todayPagesRead,
    compensationPagesPerDay: clearCompensation
        ? null
        : (compensationPagesPerDay ?? this.compensationPagesPerDay),
    compensationStartDate: clearCompensation
        ? null
        : (compensationStartDate ?? this.compensationStartDate),
  );
}

/// خطة حفظ — نطاق آيات (`ayah_id` عام) ضمن سورة واحدة، ومؤشر تقدّم
/// (`currentAyahId`) مستقل تماماً عن `ReadingProgress.lastPage` (راجع
/// `HifzPlans` بـ`user_tables.dart`). **أكثر من خطة ممكنة بنفس الوقت**
/// (`id` يميّز كل واحدة) — بطلب صاحب المشروع الصريح: بدء خطة جديدة لا
/// يحذف أو يُعطِّل خططاً سابقة، كل خطة تبقى بتقدّمها وتاريخها الخاص حتى
/// يحذفها المستخدم صراحة (`UserRepository.cancelHifzPlan`).
class HifzPlan {
  const HifzPlan({
    required this.id,
    required this.fromAyahId,
    required this.toAyahId,
    required this.currentAyahId,
    required this.createdAt,
  });
  final int id;
  final int fromAyahId;
  final int toAyahId;
  final int currentAyahId;
  final DateTime createdAt;

  int get totalAyahs => toAyahId - fromAyahId + 1;

  double get progress {
    if (totalAyahs <= 0) return 0;
    return ((currentAyahId - fromAyahId + 1) / totalAyahs).clamp(0.0, 1.0);
  }

  bool get isCompleted => totalAyahs > 0 && currentAyahId >= toAyahId;
}

/// مفاتيح فئات سلاسل الاستمرار المستقلة (`CategoryStreaks.category`) —
/// ثابتة هون بدل تكرار النصوص الحرفية عبر الملفات. **`dailyWird` استثناء
/// عمداً**: لا صف له بـ`CategoryStreaks` أصلاً، يبقى مخزَّناً بعمود
/// `ReadingProgress.streakDays`/`streakLastDay` القديم (`streakDays`/
/// `bumpStreakIfNewDay` أسفله) — كان موجوداً قبل تقسيم الفئات ولا داعي
/// لهجرته لتفادي فقد سلسلة المستخدم الحالية.
class UserCategories {
  UserCategories._();
  static const morningAzkar = 'morning_azkar';
  static const eveningAzkar = 'evening_azkar';
  static const dailyWird = 'daily_wird';
  static const hifz = 'hifz';
  static const nightAzkar = 'night_azkar';
  static const qiyam = 'qiyam';

  // تذكيرا "حديث اليوم" و"اسم من أسماء الله الحسنى" — يستخدمان نظام
  // [ActivityReminders] العام نفسه (بلا عمود قاعدة بيانات جديد)، راجع
  // `reminders_screen.dart` و`adhan_notification_service.dart`
  // (`scheduleDailyHadithReminder`/`scheduleDailyNameOfAllahReminder`).
  static const dailyHadith = 'daily_hadith';
  static const dailyNameOfAllah = 'daily_name_of_allah';

  /// سلسلة استمرار **مجمَّعة**: "هل أُتمَّت أي عادة مخصّصة اليوم؟" — تخصّ
  /// بطاقة الداشبورد العامة "عاداتي" فقط (راجع `_StreaksRow`)، لا كل عادة
  /// بمفردها (لكل عادة مخصّصة سلسلتها الخاصة عبر `CustomHabitLogs.count`،
  /// راجع `UserRepository.customHabitStreakDays`). تُستدعى من
  /// `addCustomHabitProgress` عند وصول **أي** عادة لهدفها اليومي — يعيد
  /// استخدام آلية [CategoryStreaks]/[CategoryDailyLog] المختبَرة أصلاً بدل
  /// بناء كاش مجمَّع جديد.
  static const customHabitsAny = 'custom_habits_any';

  // --- قسم الصلوات والعبادات (راجع `prayer_screen.dart`) — سلسلة استمرار
  // مستقلة لكل صلاة فرض على حدة (بطلب صاحب المشروع صراحة: "كل صلاة
  // منفصلة إذا تمت أو لا").
  static const fajr = 'prayer_fajr';
  static const dhuhr = 'prayer_dhuhr';
  static const asr = 'prayer_asr';
  static const maghrib = 'prayer_maghrib';
  static const isha = 'prayer_isha';

  /// **مُستبدَلة** بسبع فئات السنن الفردية أدناه (بطلب صاحب المشروع
  /// "ضيف كل سنة صلاة... ولا تهبد كم راسك" — تفصيل السنن الرواتب بدل
  /// خانة واحدة مجمَّعة). أُبقيت الثابتة نفسها كي لا ينكسر أي كود قديم
  /// يشير إليها، لكن `_PrayersChecklist` لم يعد يستخدمها؛ بيانات
  /// المستخدمين السابقة تحتها (إن وُجدت) تبقى باسمها بلا هجرة، غير
  /// معروضة بالواجهة فقط.
  static const rawatib = 'prayer_rawatib';

  // السبع سنن الفردية (قبلية/بعدية) — راجع تعليق `_PrayersChecklist` بـ
  // `prayer_screen.dart` لتصنيف كل واحدة (مؤكدة ضمن الاثنتي عشرة، أو
  // مستحبة غير مؤكدة من "السنن المهجورة") ومصدرها الحديثي.
  static const sunnahFajrQabliyah = 'sunnah_fajr_qabliyah';
  static const sunnahDhuhrQabliyah = 'sunnah_dhuhr_qabliyah';
  static const sunnahDhuhrBadiyah = 'sunnah_dhuhr_badiyah';
  static const sunnahAsrQabliyah = 'sunnah_asr_qabliyah';
  static const sunnahMaghribQabliyah = 'sunnah_maghrib_qabliyah';
  static const sunnahMaghribBadiyah = 'sunnah_maghrib_badiyah';
  static const sunnahIshaBadiyah = 'sunnah_isha_badiyah';
  static const sunnahDuha = 'sunnah_duha';
}

/// عادة مخصّصة يعرّفها المستخدم بنفسه — راجع توثيق [CustomHabits] بـ
/// `user_tables.dart`. **قابلة للتعدّد** (`id` مستقل)، نفس مبدأ [HifzPlan]/
/// [KhatmaPlan] بالضبط.
class CustomHabit {
  const CustomHabit({
    required this.id,
    required this.title,
    required this.targetDaily,
    required this.reminderHour,
    required this.reminderMinute,
    required this.remindersEnabled,
    required this.createdAt,
  });
  final int id;
  final String title;
  final int targetDaily;
  final int? reminderHour;
  final int reminderMinute;
  final bool remindersEnabled;
  final DateTime createdAt;
}

/// مفاتيح أنواع "الفواصل" (`ActivityBookmarks.type`) — فاصلة واحدة فقط
/// لكل نوع بأي لحظة، بخلاف [UserCategories] (سلاسل استمرار) أو خطط الحفظ
/// (`HifzPlan`، نطاق كامل بتقدّم). راجع توثيق `ActivityBookmarks`
/// بـ`user_tables.dart`.
class BookmarkTypes {
  BookmarkTypes._();
  static const reading = 'reading';
  static const hifz = 'hifz';
  static const review = 'review';
  static const tadabbur = 'tadabbur';
  static const all = [reading, hifz, review, tadabbur];
}

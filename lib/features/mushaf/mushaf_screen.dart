import 'dart:async' show Timer, unawaited;

import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_providers.dart';
import '../../core/data/user/hifz_prefs.dart';
import '../../core/data/user/khatma_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/platform/dnd_service.dart';
import '../../core/data/user/user_repository.dart'
    show BookmarkTypes, UserCategories, UserRepository;
import '../../core/platform/screen_wakelock_service.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/mushaf_palettes.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import '../audio/quran_audio_controller.dart';
import '../notifications/smart_reminder_sync.dart';
import '../tajweed/ui/tajweed_color_legend_sheet.dart';

import 'font_download_service.dart';
import 'mushaf_page_widget.dart';
import 'mushaf_search_screen.dart';
import 'mushaf_settings.dart';
import 'mushaf_surah_index_sheet.dart';
import 'tafsir_reading_screen.dart';

import 'widgets/ayah_share_format.dart' show toArabicDigits;
import 'widgets/mushaf_chrome_bars.dart';

const int kMushafPageCount = 604;

/// فيزياء تقليب أخفّ مقاومة — بطلب صريح: "عند القلب من صفحة لأخرى السحب
/// لازم يكون بقوة". `PageScrollPhysics` الافتراضية تتطلّب إمّا سحباً
/// يتجاوز نصف عرض الصفحة (وإلا ترتدّ للصفحة الحالية) أو سرعة "رمي" كافية
/// عند رفع الإصبع — تجربة قراءة يومية سريعة (نقلة صفحة بسيطة، لا تصفّح
/// معرض صور) تستحق عتبة أقل بكثير من الافتراضي. `minFlingVelocity` أقل
/// يجعل حتى سحبة قصيرة سريعة (لا داعي لسرعة عالية فعلياً) كافية لإتمام
/// التقليب بدل الحاجة لسحب كامل العرض تقريباً.
class _EasySwipePageScrollPhysics extends PageScrollPhysics {
  const _EasySwipePageScrollPhysics({super.parent});

  @override
  _EasySwipePageScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _EasySwipePageScrollPhysics(parent: buildParent(ancestor));

  @override
  double get minFlingVelocity => kMinFlingVelocity / 2; // أقل من نصف الافتراضي — رمية أخفّ تكفي
}

/// شاشة عرض المصحف: تقليب أفقي بين الصفحات (٦٠٤ صفحة)، كل صفحة تُبنى
/// وتُحمَّل خطها عند زيارتها فقط. الاتجاه العام RTL (مضبوط بجذر التطبيق)
/// فيخلي السحب الطبيعي يقدّم للصفحة التالية بترتيب المصحف.
///
/// **قراءة غامرة:** لا `AppBar` تقليدياً — عناصر التحكّم (فهرس السور،
/// رقم الصفحة، وضع الحفظ، بحث، حجم الخط، الوضع الليلي، وشريط الصوت)
/// شريطان عائمان (`TopChromeBar`/`BottomChromeBar`) فوق الصفحة مباشرة،
/// تتبدّل رؤيتهما بلمسة في أي مكان بالصفحة (`_chromeVisible`) — راجع
/// `GestureDetector` المغلِّف لـ`PageView` أسفل.
///
/// حالياً: أول ٥٠ صفحة فقط لها خط مُضمَّن (راجع MushafFontService)، الباقي
/// يعرض رسالة "غير متوفر بعد" ريثما يُبنى مدير التنزيلات.
class MushafScreen extends ConsumerStatefulWidget {
  const MushafScreen({
    super.key,
    this.initialPage,
    this.pickingHifzRange = false,
    this.hifzPracticeMode = false,
    this.hifzPlanId,
    this.qiyamSessionMode = false,
    this.khatmaPracticeMode = false,
    this.khatmaPlanId,
    this.wirdTargetPage,
    this.embeddedInShell = false,
  });

  /// `true` عند عرض المصحف كتبويب داخل `RootShell` — يُبقي وضع `edgeToEdge`
  /// حتى لا ينزاح شريط التنقّل السفلي عند التبديل بين التبويبات.
  final bool embeddedInShell;

  /// null = ابدأ من آخر صفحة مقروءة محفوظة (أو ١ إن لم توجد). مرّر رقماً
  /// صريحاً فقط لفتح صفحة محدَّدة عمداً (قفز من فهرس/بحث مثلاً).
  final int? initialPage;

  /// `true` = وضع "اختيار نطاق حفظ من المصحف" (`HifzScreen`): الضغط على
  /// كلمة يختار طرف نطاق بدل فتح شيت الآية، وعند اكتمال الاختيار
  /// (طرفَين) تُغلَق الشاشة بـ`Navigator.pop((from: ..., to: ...))` —
  /// راجع `hifzPickerProvider` بـ`mushaf_settings.dart`.
  final bool pickingHifzRange;

  /// `true` = "تابع الحفظ" من `HifzScreen`: يفعِّل وضع تخفية/كشف الكلمات
  /// تلقائياً، و**تقدّم تصفّح الصفحات هون يُحدِّث خطة الحفظ [hifzPlanId]
  /// فقط** (`UserRepository.updateHifzCurrentAyah`) — لا يلمس `lastReadPage`/
  /// سلسلة القراءة اليومية العاديين إطلاقاً (`_onPageChanged` أسفل).
  final bool hifzPracticeMode;

  /// أي خطة (من عدّة خطط حفظ ممكنة الآن) يخصّها هذا التقدّم — **إلزامي
  /// فعلياً** حين [hifzPracticeMode]، `HifzScreen` تمرّره دوماً عند فتح
  /// "تابع الحفظ" (راجع تعليق `_updateHifzProgressForPage` أسفل لو غاب).
  final int? hifzPlanId;

  /// `true` = "ابدأ قيام" من `QiyamScreen`: تصفّح عادي بلا تخصيص (يبقى
  /// `lastReadPage`/سلسلة القراءة يُحدَّثان كالمعتاد، بخلاف [hifzPracticeMode])،
  /// لكن كل آية تُمرّ عليها بأي صفحة تُسجَّل بجلسة `qiyamSessionProvider`
  /// (`mushaf_settings.dart`) لعدّها عند إنهاء الجلسة — راجع شريط "إنهاء
  /// الجلسة" أسفل و`QiyamAyahLog` بـ`user_tables.dart`.
  final bool qiyamSessionMode;

  /// `true` = "تابع القراءة" من `KhatmaScreen` لخطة ختمة محدَّدة: نفس مبدأ
  /// [hifzPracticeMode] بالضبط — **تقدّم تصفّح الصفحات هون يُحدِّث خطة
  /// الختمة [khatmaPlanId] فقط** (`UserRepository.updateKhatmaCurrentPage`)،
  /// لا يلمس `lastReadPage`/سلسلة القراءة اليومية العاديين إطلاقاً. بطلب
  /// صاحب المشروع صراحة: تقدّم كل خطة ختمة "مختلف عن التقدّم الحالي"
  /// (القراءة العامة)، خصوصاً أن خطة الختمة قد تبدأ من نقطة غير الصفحة ١.
  final bool khatmaPracticeMode;

  /// أي خطة (من عدّة خطط ختمة ممكنة الآن) يخصّها هذا التقدّم — **إلزامي
  /// فعلياً** حين [khatmaPracticeMode]، `KhatmaScreen` تمرّره دوماً عند فتح
  /// "تابع القراءة" — راجع تعليق `_updateKhatmaProgressForPage` أسفل لو غاب.
  final int? khatmaPlanId;

  /// صفحة هدف "ورد اليوم" — بلوغها أثناء [khatmaPracticeMode] (فتح عبر زر
  /// "ابدأ وردي" بالرئيسية) يُظهر إشعار تهنئة داخلي مرّة واحدة بهذه
  /// الجلسة. `null` = لا احتفال (فتح الختمة من `KhatmaScreen` مباشرة مثلاً،
  /// بلا هدف يومي محدَّد لهذه الجلسة تحديداً).
  final int? wirdTargetPage;

  @override
  ConsumerState<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends ConsumerState<MushafScreen> {
  late PageController _controller;
  late int _currentPage;
  int? _pendingJumpPage;
  Timer? _highlightClearTimer;
  // --- تعقّب "جلسة قراءة" لـ`reading_log` (راجع UserRepository.logReadingSession)
  // — لا نكتب صفاً بكل تصفّح صفحة (بحث/قفز فهرس يقلّب عدة صفحات بسرعة)، بل
  // نجمع فرق الصفحات الموجب (تقدّم فعلي للأمام فقط) وننتظر خمولاً ٣٠ ثانية
  // (Timer يُعاد ضبطه بكل تصفّح جديد) قبل تفريغها كجلسة واحدة — أو نفرّغها
  // فوراً عند إغلاق الشاشة (`dispose`) لو ما وصل الخمول بعد.
  int _pendingReadingPages = 0;
  final Set<int> _sessionVisitedPages = <int>{};
  Timer? _readingLogIdleTimer;
  // تظهر إشعار "أتممت ورد اليوم" مرّة واحدة فقط لكل جلسة (راجع
  // [MushafScreen.wirdTargetPage]) — لا تتكرّر لو رجع المستخدم للصفحة
  // نفسها بتصفّح إضافي بعد بلوغها أول مرة.
  bool _wirdCelebrationShown = false;
  // حوار القفز الكبير بالختمة — يمنع فتحه أكثر من مرة إذا وصلت عدة نداءات
  // `onPageChanged` متتابعة، و`_khatmaSuppressNextChange` يمنع احتساب
  // رجوع «إلغاء» للصفحة السابقة.
  bool _khatmaChangeDialogOpen = false;
  bool _khatmaSuppressNextChange = false;
  // `true` لتصفّح واحد قادم فقط: يمنع `_onPageChanged` من مسح التظليل
  // المؤقت الذي *سيُضبط* حالاً بعد `_jumpTo` هون تحديداً — راجع
  // [_handleJumpRequest]. بقية استدعاءات `_jumpTo` (فهرس/بحث/صوت) تترك
  // القيمة `false` عمداً فيُمسَح أي تظليل مؤقت سابق طبيعياً بقفزها.
  bool _skipNextHighlightClear = false;
  int? _lastHandledJumpNonce;
  // كاش لـ`userPrefsProvider` وقيمة "لا تُزعجني" — Riverpod يمنع قراءة `ref`
  // بعد إزالة الودجت (`dispose`)، وكان هذا يرمي StateError أثناء الخروج من
  // المصحف فيمنع `DndService.setActive(false)` من التنفيذ ويترك وضع عدم
  // الإزعاج عالقاً. نقرأ القيمة مرة واحدة هنا ونستخدمها بأمان في `dispose`.
  late final UserPrefs _cachedUserPrefs;
  bool _dndWhileReadingEnabled = false;

  // --- القراءة التلقائية / التمرير التلقائي المستمر للصفحات عمودياً ---
  bool _autoScrollActive = false;
  bool _autoScrollPaused = false;
  bool _autoScrollBarHidden = false;
  bool _isPageZoomed = false;
  double _currentZoomScale = 1.0;
  int _zoomResetSignal = 0;
  ScrollController? _verticalScrollController;
  double _viewportHeight = 600.0;
  _AutoScrollSpeed _currentScrollSpeed = _availableScrollSpeeds[2]; // 1.0x معتدلة
  Timer? _autoScrollTimer;

  double _effectiveVerticalPageExtent(BoxConstraints constraints) {
    final isLandscape = constraints.maxHeight < constraints.maxWidth * 1.05;
    if (!isLandscape) return constraints.maxHeight;
    return (constraints.maxWidth * 1.32).clamp(constraints.maxHeight, 1400.0);
  }

  void _resetZoom() {
    if (!_isPageZoomed && _currentZoomScale == 1.0) return;
    setState(() {
      _isPageZoomed = false;
      _currentZoomScale = 1.0;
      _zoomResetSignal++;
    });
  }

  void _toggleAutoScroll() {
    if (_autoScrollActive) {
      _stopAutoScroll();
    } else {
      _startAutoScroll();
    }
  }

  void _startAutoScroll() {
    _resetZoom();
    final initialOffset = ((_currentPage - 1) * _viewportHeight).clamp(0.0, double.infinity);
    _verticalScrollController = ScrollController(
      initialScrollOffset: initialOffset,
    );

    setState(() {
      _autoScrollActive = true;
      _autoScrollPaused = false;
      _autoScrollBarHidden = false;
    });

    ref.read(mushafChromeVisibleProvider.notifier).hide();
    unawaited(ScreenWakelockService.setKeepScreenOn(true));

    _autoScrollTimer?.cancel();
    final stopwatch = Stopwatch()..start();
    var lastMs = 0;
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final nowMs = stopwatch.elapsedMilliseconds;
      final dtMs = (nowMs - lastMs).clamp(0, 64);
      lastMs = nowMs;
      if (_autoScrollPaused || dtMs == 0) return;
      if (_verticalScrollController == null || !_verticalScrollController!.hasClients) return;

      final currentOffset = _verticalScrollController!.offset;
      final maxOffset = _verticalScrollController!.position.maxScrollExtent;
      // تعويض زمني ناعم (60fps) يمنع التقطيع عند تغيّر معدل الإطارات
      final step = _currentScrollSpeed.pixelsPerTick * (dtMs / 32.0);
      final newOffset = currentOffset + step;

      if (newOffset < maxOffset) {
        _verticalScrollController!.jumpTo(newOffset);
        final page = (newOffset / _viewportHeight).round() + 1;
        if (page != _currentPage && page >= 1 && page <= kMushafPageCount) {
          _onPageChanged(page - 1);
        }
      } else {
        _stopAutoScroll();
      }
    });
  }

  void _toggleAutoScrollPause() {
    setState(() {
      _autoScrollPaused = !_autoScrollPaused;
    });
  }

  void _setAutoScrollSpeed(_AutoScrollSpeed speed) {
    setState(() {
      _currentScrollSpeed = speed;
    });
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;

    int targetPage = _currentPage;
    if (_verticalScrollController != null &&
        _verticalScrollController!.hasClients &&
        _viewportHeight > 0) {
      targetPage = ((_verticalScrollController!.offset / _viewportHeight).round() + 1)
          .clamp(1, kMushafPageCount);
    }

    _controller.dispose();
    _controller = PageController(initialPage: targetPage - 1);
    _pendingJumpPage = null;
    _currentPage = targetPage;
    _onPageChanged(targetPage - 1);

    _verticalScrollController?.dispose();
    _verticalScrollController = null;

    setState(() {
      _autoScrollActive = false;
      _autoScrollPaused = false;
      _autoScrollBarHidden = false;
    });

    if (!ref.read(keepScreenOnMushafProvider)) {
      unawaited(ScreenWakelockService.setKeepScreenOn(false));
    }
  }

  @override
  void initState() {
    super.initState();
    if (!widget.embeddedInShell) {
      // وضع التركيز الكامل في المصحف المستقل: إخفاء شريط إشعارات الموبايل
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    _cachedUserPrefs = ref.read(userPrefsProvider);
    _dndWhileReadingEnabled = _cachedUserPrefs.dndWhileReadingEnabled;
    final pendingJump = ref.read(mushafJumpRequestProvider);
    _currentPage = mushafInitialPageFor(
      initialPage: widget.initialPage,
      pendingJumpPage: pendingJump?.page,
      lastReadPage: ref.read(userPrefsProvider).lastReadPage,
    );
    _controller = PageController(initialPage: _currentPage - 1);
    if (pendingJump != null) {
      _lastHandledJumpNonce = pendingJump.nonce;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleJumpRequest(pendingJump);
      });
    }
    // **لا** تعديل حالة أي Notifier هون (`hifzPickerProvider.notifier.activate()`
    // كان هون سابقاً) — Riverpod يمنع صراحة تعديل حالة provider أثناء
    // `initState` (يرمي "Tried to modify a provider while the widget tree
    // was building"، راجع نفس الخطأ الفعلي الذي ظهر لـ`qiyamSessionProvider`
    // أسفل). التفعيل صار مسؤولية المستدعي: `HifzScreen._startNewPlan` تستدعي
    // `activate()` قبل `Navigator.push` مباشرة (معالِج زر عادي، لا قيد عليه).
    if (widget.hifzPracticeMode) {
      // **لا** نُفعِّل وضع تخفية الكلمات تلقائياً هون — كان يُظهر كل كلمات
      // الصفحة كمربّعات ■ فوراً بلا نص حقيقي ظاهر أصلاً (باج حقيقي: بدا
      // للمستخدم أن الصفحة "بلا نص"). تابع الحفظ يفتح النص الحقيقي أولاً؛
      // وضع التخفية يبقى اختيارياً بضغطة زر "وضع الحفظ" بالشريط العلوي
      // كالمعتاد.
      //
      // دخول ممارسة الحفظ يُحسَب "تدرّب اليوم" — نفس منطق تفعيل وضع الحفظ
      // يدوياً من الشريط العلوي (`TopChromeBar.onToggleMemorization`)، لكن
      // ذاك المسار لا يُستدعى هون لأن الدخول نفسه (لا الضغط) هو الإشارة هون.
      ref
          .read(userPrefsProvider)
          .bumpCategoryStreakIfNewDay(UserCategories.hifz);
    }
    if (widget.khatmaPracticeMode) {
      // فتح المصحف يحدّث **الموضع فقط** — لا يحتسب الصفحة الحالية قراءةً.
      unawaited(_recordKhatmaPosition(_currentPage));
    }
    if (widget.qiyamSessionMode) {
      // `qiyamSessionProvider.notifier.start()` **لا** يُستدعى هون — نفس
      // القيد أعلاه بالضبط. المستدعي (`QiyamScreen` أزرار "ابدأ قيام"/خطط
      // القيام بعدد آيات) يستدعيها قبل `Navigator.push`. `_recordQiyamAyahs`
      // أسفل آمنة كما هي: `unawaited` + تمرّ بـ`await` قبل أي تعديل حالة،
      // فتهرب من نافذة البناء المتزامنة تلقائياً (لا تُستدعى مباشرة من
      // `initState` بل مجدولة بعده).
      unawaited(_recordQiyamAyahs(_currentPage));
    }
    // تنزيل كسول بالأولوية لخط الصفحة الحالية وجيرانها — راجع
    // `font_download_service.dart.requestPageWithPriority`. لا ضرر لو
    // الصفحة مضمَّنة أصلاً (١-٥٠) أو مُنزَّلة سابقاً، الدالة تتجاهلها.
    ref
        .read(fontDownloadControllerProvider.notifier)
        .requestPageWithPriority(_currentPage);

    // وضع "لا تُزعجني وقت القراءة" — يفعّل الكتم فقط لو الإعداد مفعّل
    // **والتصريح ممنوح فعلاً** (`DndService` تتحقّق داخلياً وتفشل بصمت
    // بدونه). لا يُطبَّق بأوضاع اختيار نطاق حفظ فرعية (`pickingHifzRange`)
    // لأنها شاشة مؤقتة جداً تُفتح وتُغلَق بثوانٍ ضمن تدفّق آخر أصلاً.
    if (_dndWhileReadingEnabled && !widget.pickingHifzRange) {
      unawaited(DndService.setActive(true));
    }

    // إبقاء الشاشة مضاءة أثناء قراءة المصحف
    if (ref.read(keepScreenOnMushafProvider) && !widget.pickingHifzRange) {
      unawaited(ScreenWakelockService.setKeepScreenOn(true));
    }

    // تظليل الآية الحالية إذا كان الصوت يعمل مسبقاً عند فتح المصحف
    final audio = ref.read(quranAudioControllerProvider);
    if (audio.isActive && audio.isPlaying && audio.currentAyahId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(highlightedAyahProvider.notifier).set(audio.currentAyahId);
        }
      });
    }
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _verticalScrollController?.dispose();
    if (!widget.embeddedInShell) {
      // استعادة أشرطة النظام عند الخروج من المصحف المستقل
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _controller.dispose();
    _highlightClearTimer?.cancel();
    _readingLogIdleTimer?.cancel();
    _flushReadingLog();
    unawaited(ScreenWakelockService.setKeepScreenOn(false));
    if (_dndWhileReadingEnabled && !widget.pickingHifzRange) {
      unawaited(DndService.setActive(false));
    }
    if (widget.pickingHifzRange) {
      // نفس قيد Riverpod يشمل `dispose` أيضاً (مذكور صراحة برسالة الخطأ) —
      // لا يمكن نقل هذا لمعالِج زر (التخلّص يحصل أيضاً بزر رجوع النظام/سحبة
      // الرجوع، لا مسار واحد محدَّد). الحل الرسمي الثاني من نفس رسالة
      // الخطأ: اقرأ الـnotifier نفسه بشكل متزامن (قراءة، لا كتابة — مسموحة
      // دائماً) ثم أجِّل الكتابة الفعلية (`deactivate`) لِـ`Future` يعمل
      // بعد الخروج من نافذة البناء المحظورة.
      final hifzPicker = ref.read(hifzPickerProvider.notifier);
      Future(() => hifzPicker.deactivate());
    }
    super.dispose();
  }

  /// لمسة أي مكان بالصفحة تبدّل رؤية القوائم العائمة — **إلا** لو وقعت على
  /// كلمة (فتحت شيت آية/كشفت حفظاً/اختارت طرف نطاق حفظ)، حينها نتجاهلها هون
  /// بدل تبديل القوائم بنفس اللمسة. راجع توثيق [wordTapConsumedThisGesture]
  /// بـ`mushaf_page_widget.dart` لضمان ترتيب الاستدعاء (الكلمة أولاً دوماً).
  void _handlePageTap() {
    if (wordTapConsumedThisGesture) {
      wordTapConsumedThisGesture = false;
      return;
    }
    ref.read(mushafChromeVisibleProvider.notifier).toggle();
  }

  void _flushPendingJump() {
    final target = _pendingJumpPage;
    if (target == null || !mounted || _autoScrollActive) return;
    if (_controller.hasClients && _controller.positions.length == 1) {
      _pendingJumpPage = null;
      _controller.jumpToPage(target - 1);
    }
  }

  void _jumpTo(int page) {
    if (!mounted) return;
    final clamped = page.clamp(1, kMushafPageCount);
    if (_autoScrollActive) {
      _pendingJumpPage = null;
      setState(() => _currentPage = clamped);
      final vc = _verticalScrollController;
      if (vc != null && vc.hasClients && _viewportHeight > 0) {
        vc.jumpTo(
          ((clamped - 1) * _viewportHeight)
              .clamp(0.0, vc.position.maxScrollExtent),
        );
      }
      return;
    }
    setState(() => _currentPage = clamped);
    if (_controller.hasClients && _controller.positions.length == 1) {
      _pendingJumpPage = null;
      _controller.jumpToPage(clamped - 1);
    } else {
      _pendingJumpPage = clamped;
      WidgetsBinding.instance.addPostFrameCallback((_) => _flushPendingJump());
    }
  }

  /// استجابة لطلب قفز خارجي (متشابهات مثلاً — راجع توثيق
  /// [mushafJumpRequestProvider]): يقفز للصفحة، ويضبط تظليلاً مؤقتاً
  /// يُمسح تلقائياً بعد ٥ ثوانٍ أو عند أي تغيير صفحة يدوي لاحق
  /// (`_onPageChanged`)، أيّهما أسبق.
  void _handleJumpRequest(MushafJumpRequest req) {
    _lastHandledJumpNonce = req.nonce;
    if (req.page != _currentPage) {
      _skipNextHighlightClear = true;
      _jumpTo(req.page);
    }
    _highlightClearTimer?.cancel();
    ref.read(highlightedAyahProvider.notifier).set(req.ayahId);
    _highlightClearTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) ref.read(highlightedAyahProvider.notifier).set(null);
    });
  }

  Future<void> _openSurahIndex() async {
    final startPage = await MushafSurahIndexSheet.show(
      context,
      currentPage: _currentPage,
    );
    if (startPage != null) _jumpTo(startPage);
  }

  /// نفس الفهرس بس مفتوح على تبويب الأجزاء مباشرة، مع تمرير تلقائي للجزء
  /// الحالي وربعه — راجع توثيق [PageIdentityBar] لسبب فصل هذا عن
  /// [_openSurahIndex] (لمسة اسم السورة تفتح تبويب السور، لمسة الجزء/الحزب
  /// تفتح تبويب الأجزاء).
  Future<void> _openJuzIndex() async {
    final startPage = await MushafSurahIndexSheet.show(
      context,
      currentPage: _currentPage,
      openJuzTab: true,
    );
    if (startPage != null) _jumpTo(startPage);
  }

  /// يحفظ الصفحة الحالية كفاصلة "تلاوة" (`BookmarkTypes.reading`) — نفس
  /// فعل زر 🔖 ببطاقة "فاصل الصفحة" داخل الفهرس، لكن مباشرة من شريط هوية
  /// الصفحة بلا حاجة لفتح الفهرس أولاً (بطلب صاحب المشروع "شريط الحفظ
  /// ممكن تضيفه للشريط العلوي").
  ///
  /// **باج حقيقي مُصلَح هون:** `BookmarkTypes.reading` فتحة أحادية واحدة
  /// فقط (تُستبدَل بفاصلة جديدة عند كل ضغط، لا تبقى قابلة للعثور عليها لاحقاً
  /// بأي شاشة أخرى غير بطاقة "فاصل الصفحة" بأعلى الفهرس نفسه) — بطلب صاحب
  /// المشروع "فاصل الحفظ... ما بتخزن خزنه مثلاً بالعلامات المرجعية"، تُضاف
  /// الآن أيضاً للعلامات المرجعية العامة غير المحدودة (`toggleBookmark`،
  /// ظاهرة بشاشة `bookmarks_screen.dart`) فتبقى موجودة حتى لو حُفظت صفحة
  /// تالية كفاصلة "تلاوة" جديدة — وهذا أيضاً يحل "الفواصل... مسموح لآية
  /// وحدة خليه أكثر من آية": كل ضغطة تضيف آية جديدة للقائمة العامة، لا تستبدل
  /// سابقتها. لا إضافة مكرَّرة لو الآية محفوظة أصلاً (`isBookmarked`).
  Future<void> _saveCurrentPageBookmark() async {
    final ayahs = await ref
        .read(quranRepositoryProvider)
        .ayahsForPage(_currentPage);
    if (ayahs.isEmpty || !mounted) return;
    final ayahId = ayahs.first.id;
    final prefs = ref.read(userPrefsProvider);
    await prefs.setActivityBookmark(BookmarkTypes.reading, ayahId);
    ref.read(activityBookmarkVersionProvider.notifier).bump();
    if (!prefs.isBookmarked(ayahId)) {
      await prefs.toggleBookmark(ayahId);
      ref.read(bookmarkVersionProvider.notifier).bump();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتحفظت هذه الصفحة بالعلامات المرجعية')),
    );
  }



  /// يفتح شاشة "قراءة مع التفسير" على نفس صفحة المصحف المفتوحة حالياً —
  /// الشاشة الجديدة صفحة-بصفحة (`PageView`) بنفس ترقيم المصحف، فتمرير
  /// الصفحة الحالية مباشرة كافٍ بلا حاجة لحل سورة/آية أولاً.
  Future<void> _toggleDndWhileReading() async {
    final next = !_dndWhileReadingEnabled;
    if (next) {
      final granted = await DndService.isPolicyAccessGranted();
      if (!granted) {
        if (!mounted) return;
        final proceed = await AppConfirmationDialog.show(
          context,
          title: 'وضع الخشوع أثناء القراءة',
          message:
              'لكتم إشعارات الهاتف مؤقتاً طوال وجودك داخل المصحف الشريف وإعادتها فور خروجك تلقائياً، يحتاج أندرويد إذناً خاصاً يسمى "الوصول لسياسة الإشعارات".',
          icon: Icons.do_not_disturb_on_rounded,
          confirmLabel: 'الانتقال للإعدادات',
          cancelLabel: 'لاحقاً',
        );
        if (proceed == true) {
          await DndService.openPolicyAccessSettings();
        }
        return;
      }
    }
    await _cachedUserPrefs.setDndWhileReadingEnabled(next);
    if (!widget.pickingHifzRange) {
      unawaited(DndService.setActive(next));
    }
    if (!mounted) return;
    setState(() => _dndWhileReadingEnabled = next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          next
              ? 'تم تفعيل «لا تُزعجني وقت القراءة»'
              : 'تم إيقاف «لا تُزعجني وقت القراءة»',
        ),
      ),
    );
  }

  Future<void> _openTafsirReading() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TafsirReadingScreen(initialPage: _currentPage),
      ),
    );
  }

  void _toggleTajweedReading() {
    final current = ref.read(mushafFontEditionProvider);
    final notifier = ref.read(mushafFontEditionProvider.notifier);
    if (current == MushafFontEdition.v4Tajweed) {
      notifier.set(MushafFontEdition.v2);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم الرجوع للرسم العثماني الافتراضي'),
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      notifier.set(MushafFontEdition.v4Tajweed);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('تم تفعيل القراءة بأحكام التجويد الملوّنة'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'دليل الألوان',
            onPressed: () {
              if (mounted) TajweedColorLegendSheet.show(context);
            },
          ),
        ),
      );
    }
  }



  Future<void> _openSearch() async {
    final page = await MushafSearchScreen.showSheet(context);
    if (page != null) _jumpTo(page);
  }

  /// يفرّغ الصفحات المتراكمة منذ آخر تسجيل كجلسة قراءة واحدة بـ`reading_log`
  /// (راجع تعليق `_pendingReadingPages` أعلى) — لا شيء لو لا تراكم بعد.
  void _flushReadingLog() {
    if (_pendingReadingPages <= 0) return;
    final pages = _pendingReadingPages;
    _pendingReadingPages = 0;
    final userPrefs = _cachedUserPrefs;
    userPrefs.logReadingSession(pagesRead: pages).then((_) {
      // إلغاء فوري لتذكير "الورد اليومي" لو صار اليوم مقروءاً فعلاً — بدل
      // انتظار إعادة التقييم بالإقلاع التالي فقط (راجع توثيق
      // `syncDailyWirdReminder`).
      syncDailyWirdReminder(userPrefs);
    });
  }

  void _onPageChanged(int index) {
    final page = index + 1;
    final oldPage = _currentPage;
    setState(() => _currentPage = page);
    // تنزيل كسول بالأولوية للصفحة الجديدة وجيرانها — راجع توثيق الاستدعاء
    // المماثل بـ`initState` أعلى.
    ref
        .read(fontDownloadControllerProvider.notifier)
        .requestPageWithPriority(page);
    // أي تصفّح آخر (يدوي أو قفز فهرس/بحث/صوت) يُلغي التظليل المؤقت الموروث
    // من قفز متشابهات سابق — لا يبقى معلَّقاً بصفحة صار المستخدم غادرها
    // فعلياً. الاستثناء الوحيد: القفز الذي *سبَّب* هذا التظليل نفسه للتو
    // (راجع [_handleJumpRequest]/[_skipNextHighlightClear]).
    if (_skipNextHighlightClear) {
      _skipNextHighlightClear = false;
    } else {
      _highlightClearTimer?.cancel();
      ref.read(highlightedAyahProvider.notifier).set(null);
    }
    // تراكم "ورد اليوم" لـ`reading_log` — تقدّم فعلي للأمام فقط (لا فهرس/
    // بحث يرجع للخلف)، يُفرَّغ بخمول ٣٠ ثانية أو عند إغلاق الشاشة. يشمل وضع
    // "ابدأ وردي" (khatmaPracticeMode) عمداً — قراءة فعلية حقيقية أيضاً،
    // بطلب صاحب المشروع صراحة لهذه الميزة تحديداً. **يستثني** وضع الحفظ
    // (hifzPracticeMode) — مراجعة/تكرار آيات محدود لا "قراءة" بنفس المعنى.
    final diff = page - oldPage;
    if (diff > 0 && !widget.hifzPracticeMode) {
      int newlyRead = 0;
      if (diff <= 3) {
        // التصفح المتتابع للخلف والأمام لا يعيد احتساب نفس الصفحة أكثر من مرة.
        for (var p = oldPage + 1; p <= page; p++) {
          if (_sessionVisitedPages.add(p)) newlyRead++;
        }
      } else {
        // القفز البعيد (فهرس/بحث) يسجّل الصفحة المقصودة فقط بدون احتساب الصفحات المتخطاة.
        if (_sessionVisitedPages.add(page)) newlyRead = 1;
      }
      if (newlyRead > 0) {
        _pendingReadingPages += newlyRead;
        _readingLogIdleTimer?.cancel();
        _readingLogIdleTimer = Timer(
          const Duration(seconds: 30),
          _flushReadingLog,
        );
      }
    }

    if (widget.khatmaPracticeMode) {
      unawaited(_handleKhatmaPageChange(oldPage, page));
    }
    if (widget.qiyamSessionMode) {
      unawaited(_recordQiyamAyahs(page));
    }
    if (widget.hifzPracticeMode) {
      // تقدّم ممارسة الحفظ يُحدَّث بخطة الحفظ النشطة فقط — **بلا لمس**
      // `lastReadPage`/سلسلة القراءة اليومية العاديين، هذا صلب فصل تقدّم
      // الحفظ عن تقدّم القراءة (راجع توثيق `hifzPracticeMode` أعلى الودجت).
      unawaited(_updateHifzProgressForPage(page));
      return;
    }
    final prefs = ref.read(userPrefsProvider);
    prefs.setLastReadPage(page);
    prefs.bumpStreakIfNewDay();
  }

  /// يسجّل آيات صفحة بجلسة القيام الحالية — راجع توثيق [MushafScreen.qiyamSessionMode].
  Future<void> _recordQiyamAyahs(int page) async {
    final ayahs = await ref.read(quranRepositoryProvider).ayahsForPage(page);
    if (!mounted || ayahs.isEmpty) return;
    ref.read(qiyamSessionProvider.notifier).recordAyahs(ayahs.map((a) => a.id));
  }

  /// ينهي جلسة القيام: يحفظ عدد آياتها بـ`QiyamAyahLog` (تراكمي لليوم)،
  /// يسجّل "تمّ قيام الليل اليوم" (نفس زر "سجّل قيامك الليلة" اليدوي
  /// بـ`qiyam_screen.dart`)، ثم يعرض ملخّصاً ويعيد المستخدم للشاشة السابقة.
  Future<void> _endQiyamSession() async {
    final count = ref.read(qiyamSessionProvider.notifier).end();
    final prefs = ref.read(userPrefsProvider);
    final dateKey = UserRepository.dateKeyFor(DateTime.now());
    await prefs.addQiyamAyahCount(dateKey, count);
    await prefs.bumpCategoryStreakIfNewDay(UserCategories.qiyam);
    ref.read(qiyamSessionProvider.notifier).reset();
    ref.read(categoryStreakVersionProvider.notifier).bump();
    if (!mounted) return;
    await AppConfirmationDialog.show(
      context,
      title: 'انتهت جلسة القيام',
      message: count > 0
          ? 'قرأت $count آية هذه الليلة — تقبّل الله.'
          : 'أُنهيت الجلسة بلا آيات مسجَّلة.',
      icon: Icons.nights_stay_rounded,
      confirmLabel: 'حسناً',
      showCancel: false,
    );
    if (mounted) Navigator.of(context).pop();
  }

  /// **متابعة تلقائية أثناء الاستماع** — بطلب صاحب المشروع (كان لا يوجد
  /// أي تتبّع لموضع القارئ إطلاقاً: "عند انتقال القارئ لصفحة أخرى يبقى
  /// المؤشر في صفحة بداية القراءة"). تُستدعى من `ref.listen` بـ`build()`
  /// كل ما تغيّرت `currentAyahId` أثناء تشغيل فعلي — لو صفحة الآية الجديدة
  /// غير الصفحة المعروضة حالياً، نقفز إليها (نفس `_jumpTo` المستخدَم
  /// بفهرس السور/قفز الصفحة، فيُحدِّث `lastReadPage`/السلسلة كالمعتاد).
  Future<void> _followAudioToAyah(int ayahId) async {
    final ayah = await ref.read(quranRepositoryProvider).ayahById(ayahId);
    if (!mounted) return;
    if (ayah.page != _currentPage) {
      _skipNextHighlightClear = true;
      _jumpTo(ayah.page);
    }
  }

  Future<void> _updateHifzProgressForPage(int page) async {
    final planId = widget.hifzPlanId;
    // دفاعي فقط: `HifzScreen` تمرّر `hifzPlanId` دوماً مع `hifzPracticeMode`
    // (راجع `_HifzScreenState._continue`) — لا يجب أن يحصل هذا فعلياً.
    if (planId == null) return;
    final ayahs = await ref.read(quranRepositoryProvider).ayahsForPage(page);
    if (ayahs.isEmpty || !mounted) return;
    await ref.read(hifzPrefsProvider).updateCurrentAyah(planId, ayahs.first.id);
    ref.read(hifzVersionProvider.notifier).bump();
  }

  /// فتح/إغلاق صفحة: يحدّث موضع الخطة فقط، لا يسجّل قراءة.
  Future<void> _recordKhatmaPosition(int page) async {
    final planId = widget.khatmaPlanId;
    // دفاعي فقط: `KhatmaScreen` تمرّر `khatmaPlanId` دوماً مع
    // `khatmaPracticeMode` — لا يجب أن يحصل هذا فعلياً.
    if (planId == null) return;
    await ref.read(khatmaPrefsProvider).recordPosition(planId, page);
    if (!mounted) return;
    ref.read(khatmaVersionProvider.notifier).bump();
    _maybeCelebrateKhatma(page);
  }

  /// قلب صفحة/قفز مؤكَّد: يسجّل الصفحات المقروءة فعلاً في نطاق
  /// `[fromPage, toPage]` (الصفحة التي غادرها المستخدم وأي صفحات بينهما).
  Future<void> _recordKhatmaPagesRead(int fromPage, int toPage) async {
    final planId = widget.khatmaPlanId;
    if (planId == null) return;
    final position = toPage >= 604 ? 604 : toPage + 1;
    final logged = await ref
        .read(khatmaPrefsProvider)
        .recordPagesRead(planId, fromPage, toPage, positionPage: position);
    if (!mounted) return;
    if (logged > 0) ref.read(khatmaVersionProvider.notifier).bump();
    _maybeCelebrateKhatma(position);
  }

  /// يفرّق بين قلب الصفحة العادي (يُحتسب) والقفز الكبير (يسأل أولاً) —
  /// راجع خطة إصلاح «متابعة الختمة»: القفزة > ٣ صفحات لا تُحتسب قراءةً
  /// إلا بموافقة صريحة، و«إلغاء» يرجع للصفحة السابقة بلا أي تسجيل.
  Future<void> _handleKhatmaPageChange(int oldPage, int newPage) async {
    if (widget.khatmaPlanId == null || newPage == oldPage) return;
    if (_khatmaSuppressNextChange) {
      _khatmaSuppressNextChange = false;
      return;
    }
    if (newPage < oldPage) {
      // الرجوع للخلف يحدّث الموضع فقط، ولا يمحو تقدّماً ولا يحتسب صفحة.
      await _recordKhatmaPosition(newPage);
      return;
    }
    final diff = newPage - oldPage;
    if (diff <= 3) {
      await _recordKhatmaPagesRead(oldPage, newPage - 1);
      return;
    }
    if (_khatmaChangeDialogOpen) return;
    _khatmaChangeDialogOpen = true;
    final choice = await showDialog<_KhatmaJumpChoice>(
      context: context,
      builder: (ctx) => AppConfirmationDialog(
        title: 'انتقال كبير في الختمة',
        message:
            'أنت على صفحة $oldPage، والصفحة الجديدة $newPage. هل قرأت ما بينهما؟',
        icon: Icons.menu_book_rounded,
        confirmLabel: 'نعم، احتسبها',
        cancelLabel: 'إلغاء',
        onConfirm: () => Navigator.of(ctx).pop(_KhatmaJumpChoice.count),
        onCancel: () => Navigator.of(ctx).pop(_KhatmaJumpChoice.cancel),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () =>
                  Navigator.of(ctx).pop(_KhatmaJumpChoice.moveOnly),
              child: const Text('لا، انتقال فقط دون احتساب'),
            ),
          ),
        ),
      ),
    );
    _khatmaChangeDialogOpen = false;
    if (!mounted) return;
    switch (choice) {
      case _KhatmaJumpChoice.count:
        await _recordKhatmaPagesRead(oldPage, newPage - 1);
      case _KhatmaJumpChoice.moveOnly:
        await _recordKhatmaPosition(newPage);
      case _KhatmaJumpChoice.cancel:
      case null:
        // نرجع للصفحة السابقة بلا احتساب ولا تغيير موضع.
        _khatmaSuppressNextChange = true;
        _jumpTo(oldPage);
    }
  }

  void _maybeCelebrateKhatma(int page) {
    final target = widget.wirdTargetPage;
    if (target == null || _wirdCelebrationShown || page < target) return;
    _wirdCelebrationShown = true;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('أحسنت! أتممت ورد اليوم'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeDark = Theme.of(context).brightness == Brightness.dark;
    ref.watch(mushafPaletteVersionProvider);
    ref.watch(accentColorVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final isDark = userPrefs.mushafNightMode == 'on' ||
        (userPrefs.mushafNightMode == 'auto' && themeDark);
    final palette = mushafPaletteById(
      userPrefs.mushafPaletteId,
      accentId: userPrefs.accentColorId,
    );
    final bg = palette.bg(isDark);
    final fg = palette.fg(isDark);
    final textSize = ref.watch(mushafTextSizeProvider);
    final chromeVisible = ref.watch(mushafChromeVisibleProvider);

    // متابعة تلقائية وتظليل الآية المقروءة حالياً مع القارئ
    ref.listen<QuranAudioState>(quranAudioControllerProvider, (prev, next) {
      if (!next.isActive || !next.isPlaying) {
        if (prev?.isPlaying == true) {
          ref.read(highlightedAyahProvider.notifier).set(null);
        }
        return;
      }
      final ayahId = next.currentAyahId;
      if (ayahId == null || ayahId == prev?.currentAyahId) return;
      ref.read(highlightedAyahProvider.notifier).set(ayahId);
      unawaited(_followAudioToAyah(ayahId));
    });

    if (_pendingJumpPage != null && !_autoScrollActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _flushPendingJump());
    }

    // طلب قفز خارجي (متشابهات أو بحث مثلاً) — راجع توثيق [mushafJumpRequestProvider].
    ref.listen<MushafJumpRequest?>(mushafJumpRequestProvider, (prev, next) {
      if (next != null &&
          next.nonce != prev?.nonce &&
          next.nonce != _lastHandledJumpNonce) {
        _handleJumpRequest(next);
      }
    });

    // متابعة تغيير خيار إبقاء الشاشة مضاءة أثناء القراءة
    ref.listen<bool>(keepScreenOnMushafProvider, (prev, next) {
      if (!widget.pickingHifzRange) {
        unawaited(ScreenWakelockService.setKeepScreenOn(next));
      }
    });

    int? pickerPendingFrom;
    if (widget.pickingHifzRange) {
      // بمجرّد اكتمال طرفَي النطاق (`completedFrom`/`completedTo`) نُغلِق
      // الشاشة بالنتيجة — `HifzScreen` هي من تستدعي `startHifzPlan` بعدها.
      ref.listen<HifzPickerState>(hifzPickerProvider, (prev, next) {
        if (next.completedFrom != null && next.completedTo != null) {
          Navigator.of(
            context,
          ).pop((from: next.completedFrom!, to: next.completedTo!));
        }
      });
      pickerPendingFrom = ref.watch(
        hifzPickerProvider.select((s) => s.pendingFrom),
      );
    }
    return Scaffold(
      backgroundColor: bg,
      resizeToAvoidBottomInset: false,
      body: Column(
        children: [
          if (widget.pickingHifzRange)
            Container(
              width: double.infinity,
              color: AppColors.teal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        pickerPendingFrom == null
                            ? 'اختر آية البداية للحفظ'
                            : 'اختر آية النهاية',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'إلغاء',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.qiyamSessionMode)
            Container(
              width: double.infinity,
              color: AppColors.navy,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    Icon(
                      Icons.bedtime_outlined,
                      color: themeAccent(context),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'جلسة قيام جارية — ${ref.watch(qiyamSessionProvider.select((s) => s.ayahCount))} آية',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _endQiyamSession,
                      child: Text(
                        'إنهاء الجلسة',
                        style: TextStyle(color: themeAccent(context)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.hifzPracticeMode && widget.hifzPlanId != null)
            Consumer(
              builder: (context, ref, _) {
                ref.watch(hifzVersionProvider);
                final plans = ref.watch(hifzPrefsProvider).plans;
                final plan = plans.cast<HifzPlan?>().firstWhere(
                  (p) => p?.id == widget.hifzPlanId,
                  orElse: () => null,
                );
                final isMemorization = ref.watch(memorizationModeProvider);
                return Container(
                  width: double.infinity,
                  color: AppColors.greenDeep,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Row(
                      children: [
                        Icon(
                          Icons.psychology_rounded,
                          color: themeAccent(context),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            plan != null
                                ? 'متابعة الحفظ — تقدم الخطة ${(plan.progress * 100).round()}٪'
                                : 'وضع متابعة وتثبيت الحفظ',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => ref
                              .read(memorizationModeProvider.notifier)
                              .toggle(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isMemorization
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: Colors.white,
                                  size: 13,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isMemorization ? 'كشف' : 'إخفاء',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () async {
                            final ayahs = await ref
                                .read(quranRepositoryProvider)
                                .ayahsForPage(_currentPage);
                            if (ayahs.isEmpty || !context.mounted) return;
                            await ref
                                .read(hifzPrefsProvider)
                                .setMultipleAyahsMasteryStatus(
                                  ayahs.map((a) => a.id).toList(),
                                  'mastered',
                                );
                            ref.read(hifzVersionProvider.notifier).bump();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'تم تثبيت صفحة $_currentPage كاملة كمتقنة',
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: themeAccent(
                                context,
                              ).withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: themeAccent(
                                  context,
                                ).withValues(alpha: 0.5),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: Colors.amber,
                                  size: 14,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'تثبيت الصفحة',
                                  style: TextStyle(
                                    color: themeAccent(context),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (widget.khatmaPracticeMode && widget.khatmaPlanId != null)
            Consumer(
              builder: (context, ref, _) {
                ref.watch(khatmaVersionProvider);
                final plans = ref.watch(khatmaPrefsProvider).activePlans;
                final plan = plans.cast<KhatmaPlan?>().firstWhere(
                  (p) => p?.id == widget.khatmaPlanId,
                  orElse: () => null,
                );
                if (plan == null) return const SizedBox.shrink();

                final remainingToKhatma = plan.remainingPages;
                // نفس مصدر شاشة الختمة بالضبط — `readToday` الفعلي من سجل
                // القراءة، لا اشتقاق من `expectedPageByNow`/الجدول.
                final remainingToday = plan.remainingToday;
                final doneToday = plan.isTodayDone;

                return Container(
                  width: double.infinity,
                  color: AppColors.greenDeep,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Row(
                      children: [
                        Icon(
                          Icons.menu_book_rounded,
                          color: themeAccent(context),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            doneToday
                                ? 'أتممت ورد اليوم • باقي $remainingToKhatma صفحة لختمتك'
                                : 'باقي $remainingToday لورد اليوم • باقي $remainingToKhatma لختمتك',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: themeAccent(context).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: themeAccent(
                                context,
                              ).withValues(alpha: 0.5),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            '${(plan.progress * 100).round()}٪',
                            style: TextStyle(
                              color: themeAccent(context),
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          // أُزيل شريط/إطار التذكير العلوي المزعج لتنزيل صفحات المصحف أثناء القراءة؛
          // تبقى الصفحات تُنزَّل كسولاً تلقائياً عند فتحها ويمكن إدارة التنزيل من الإعدادات.
          PageIdentityBar(
            bg: bg,
            fg: fg,
            page: _currentPage,
            onSurahTap: _openSurahIndex,
            onJuzTap: _openJuzIndex,
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                _viewportHeight = _effectiveVerticalPageExtent(constraints);

                return Stack(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _handlePageTap,
                      onDoubleTap: _isPageZoomed ? _resetZoom : null,
                      child: _autoScrollActive
                          ? NotificationListener<ScrollNotification>(
                              onNotification: (notification) {
                                if (notification is ScrollUpdateNotification) {
                                  if (_verticalScrollController != null &&
                                      _verticalScrollController!.hasClients) {
                                    final page =
                                        (_verticalScrollController!.offset /
                                                _viewportHeight)
                                            .round() +
                                        1;
                                    if (page != _currentPage &&
                                        page >= 1 &&
                                        page <= kMushafPageCount) {
                                      _onPageChanged(page - 1);
                                    }
                                  }
                                }
                                return false;
                              },
                              child: ListView.builder(
                                controller: _verticalScrollController,
                                physics: const BouncingScrollPhysics(),
                                scrollDirection: Axis.vertical,
                                itemCount: kMushafPageCount,
                                itemBuilder: (context, index) {
                                  final page = index + 1;
                                  return SizedBox(
                                    height: _viewportHeight,
                                    child: RepaintBoundary(
                                      key: ValueKey(
                                        'mushaf_page_vert_${page}_${textSize.name}',
                                      ),
                                      child: MediaQuery.withNoTextScaling(
                                        child: MushafPageWidget(page: page),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            )
                          : PageView.builder(
                              controller: _controller,
                              physics: _isPageZoomed
                                  ? const NeverScrollableScrollPhysics()
                                  : const _EasySwipePageScrollPhysics(),
                              itemCount: kMushafPageCount,
                              onPageChanged: (index) {
                                if (_isPageZoomed) _resetZoom();
                                _onPageChanged(index);
                              },
                              itemBuilder: (context, index) {
                                final page = index + 1;
                                return RepaintBoundary(
                                  key: ValueKey(
                                    'mushaf_page_${page}_${textSize.name}',
                                  ),
                                  child: MediaQuery.withNoTextScaling(
                                    child: _ZoomableMushafPage(
                                      resetSignal: _zoomResetSignal,
                                      onZoomChanged: (scale) {
                                        final zoomed = scale > 1.02;
                                        if (zoomed != _isPageZoomed ||
                                            (scale - _currentZoomScale).abs() >
                                                0.05) {
                                          setState(() {
                                            _isPageZoomed = zoomed;
                                            _currentZoomScale = scale;
                                          });
                                        }
                                      },
                                      child: MushafPageWidget(page: page),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    // أشرطة عائمة فوق الصفحة حتى لا تنضغط الآيات أو تتغيّر مواقعها عند اللمس
                    Positioned(
                      top: 0,
                      right: 0,
                      left: 0,
                      child: ChromeSlide(
                        visible: chromeVisible,
                        fromTop: true,
                        child: TopChromeBar(
                          bg: bg,
                          fg: fg,
                          currentPage: _currentPage,
                          onSurahIndex: _openSurahIndex,
                          onSearch: _openSearch,
                          onSave: _saveCurrentPageBookmark,
                          onReadWithTafsir: _openTafsirReading,
                          onReadWithTajweed: _toggleTajweedReading,
                          onAutoScroll: _toggleAutoScroll,
                          isAutoScrollActive: _autoScrollActive,
                          onToggleDnd: _toggleDndWhileReading,
                          isDndEnabled: _dndWhileReadingEnabled,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom:
                          MediaQuery.orientationOf(context) ==
                              Orientation.landscape
                          ? 12
                          : (widget.embeddedInShell ? 52 : 8),
                      right: 0,
                      left: 0,
                      child: ChromeSlide(
                        visible: chromeVisible,
                        fromTop: false,
                        child: BottomChromeBar(
                          bg: bg,
                          fg: fg,
                          currentPage: _currentPage,
                          onJump: _jumpTo,
                        ),
                      ),
                    ),
                    if (_isPageZoomed && !_autoScrollActive)
                      Positioned(
                        top: 10,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: _resetZoom,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppCard.surface(context).withValues(
                                    alpha: 0.92,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: themeAccent(
                                      context,
                                    ).withValues(alpha: 0.45),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.14,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.zoom_in_map_rounded,
                                      size: 14,
                                      color: themeAccent(context),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${_currentZoomScale.toStringAsFixed(1)}×  •  إعادة الضبط',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: fg,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_autoScrollActive && !_autoScrollBarHidden)
                      Positioned(
                        bottom: 14,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: GestureDetector(
                            onVerticalDragEnd: (details) {
                              if ((details.primaryVelocity ?? 0) > 150) {
                                setState(() => _autoScrollBarHidden = true);
                              }
                            },
                            child: _AutoScrollControlBar(
                              currentSpeed: _currentScrollSpeed,
                              isPaused: _autoScrollPaused,
                              onTogglePause: _toggleAutoScrollPause,
                              onSpeedSelected: _setAutoScrollSpeed,
                              onHide: () =>
                                  setState(() => _autoScrollBarHidden = true),
                              onClose: _stopAutoScroll,
                            ),
                          ),
                        ),
                      ),
                    if (_autoScrollActive && _autoScrollBarHidden)
                      Positioned(
                        bottom: 10,
                        left: 14,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () =>
                                setState(() => _autoScrollBarHidden = false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppCard.surface(context).withValues(
                                  alpha: 0.72,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: themeAccent(
                                    context,
                                  ).withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: 16,
                                    color: themeAccent(context),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    _currentScrollSpeed.multiplier,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: fg.withValues(alpha: 0.85),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.orientationOf(context) == Orientation.landscape
                  ? 1
                  : 2,
              bottom: (MediaQuery.orientationOf(context) ==
                          Orientation.landscape
                      ? 2
                      : 4) +
                  MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Center(
              child: Text(
                toArabicDigits(_currentPage),
                style: TextStyle(
                  color: fg.withValues(alpha: 0.65),
                  fontSize:
                      MediaQuery.orientationOf(context) == Orientation.landscape
                      ? 12
                      : 13,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'IBMPlexSansArabic',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// سرعات التمرير التلقائي المستمر عمودياً
class _AutoScrollSpeed {
  final String label;
  final String multiplier;
  final double pixelsPerTick;
  const _AutoScrollSpeed(this.label, this.multiplier, this.pixelsPerTick);
}

const List<_AutoScrollSpeed> _availableScrollSpeeds = [
  _AutoScrollSpeed('تدبّر وتأنٍّ', '0.5x', 0.22),
  _AutoScrollSpeed('قراءة متأنية', '0.75x', 0.33),
  _AutoScrollSpeed('سرعة معتدلة', '1.0x', 0.45),
  _AutoScrollSpeed('سرعة متوسطة', '1.25x', 0.58),
  _AutoScrollSpeed('مراجعة سريعة', '1.5x', 0.72),
  _AutoScrollSpeed('قراءة حدر', '2.0x', 0.95),
];

class _AutoScrollControlBar extends StatelessWidget {
  const _AutoScrollControlBar({
    required this.currentSpeed,
    required this.isPaused,
    required this.onTogglePause,
    required this.onSpeedSelected,
    required this.onHide,
    required this.onClose,
  });

  final _AutoScrollSpeed currentSpeed;
  final bool isPaused;
  final VoidCallback onTogglePause;
  final ValueChanged<_AutoScrollSpeed> onSpeedSelected;
  final VoidCallback onHide;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);

    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppCard.surface(context).withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: accent.withValues(alpha: 0.38),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                color: accent,
                size: 22,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              tooltip: isPaused ? 'استئناف التمرير' : 'إيقاف مؤقت',
              onPressed: onTogglePause,
            ),
            const SizedBox(width: 4),
            PopupMenuButton<_AutoScrollSpeed>(
              tooltip: 'سرعة التمرير',
              padding: EdgeInsets.zero,
              onSelected: onSpeedSelected,
              itemBuilder: (ctx) => _availableScrollSpeeds.map((s) {
                final isSelected = s.multiplier == currentSpeed.multiplier;
                return PopupMenuItem(
                  value: s,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${s.label} (${s.multiplier})',
                        style: TextStyle(
                          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                          color: isSelected ? accent : null,
                        ),
                      ),
                      if (isSelected)
                        Icon(Icons.check_rounded, color: accent, size: 18),
                    ],
                  ),
                );
              }).toList(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.speed_rounded, size: 13, color: accent),
                    const SizedBox(width: 4),
                    Text(
                      currentSpeed.multiplier,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              tooltip: 'إخفاء الشريط أثناء التمرير',
              onPressed: onHide,
            ),
            IconButton(
              icon: Icon(
                Icons.close_rounded,
                size: 17,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              tooltip: 'إغلاق التمرير التلقائي',
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

/// غلاف تكبير وتصغير بإصبعين لصفحة المصحف مع ضمان إمكانية التحريك على كامل
/// المساحة المكبَّرة دون قصّ أو فقدان أي آية، وعودة سلسة للتقليب عند ١٫٠×.
class _ZoomableMushafPage extends StatefulWidget {
  const _ZoomableMushafPage({
    required this.resetSignal,
    required this.onZoomChanged,
    required this.child,
  });

  final int resetSignal;
  final ValueChanged<double> onZoomChanged;
  final Widget child;

  @override
  State<_ZoomableMushafPage> createState() => _ZoomableMushafPageState();
}

class _ZoomableMushafPageState extends State<_ZoomableMushafPage> {
  final TransformationController _ctrl = TransformationController();
  bool _panEnabled = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_handleTransform);
  }

  @override
  void didUpdateWidget(covariant _ZoomableMushafPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetSignal != oldWidget.resetSignal) {
      _ctrl.value = Matrix4.identity();
    }
  }

  void _handleTransform() {
    final scale = _ctrl.value.getMaxScaleOnAxis();
    final nextPan = scale > 1.02;
    if (nextPan != _panEnabled) {
      setState(() => _panEnabled = nextPan);
    }
    widget.onZoomChanged(scale);
  }

  @override
  void dispose() {
    _ctrl.removeListener(_handleTransform);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      transformationController: _ctrl,
      minScale: 1.0,
      maxScale: 2.6,
      panEnabled: _panEnabled,
      scaleEnabled: true,
      boundaryMargin: EdgeInsets.zero,
      child: widget.child,
    );
  }
}

/// خيارات حوار القفز الكبير في الختمة (أكثر من ٣ صفحات).
enum _KhatmaJumpChoice { count, moveOnly, cancel }

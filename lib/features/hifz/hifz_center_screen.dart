import 'dart:async' show unawaited;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/user/hifz_prefs.dart';
import '../../core/text/arabic_normalizer.dart'
    show stripQuranicMarksForDisplay;
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../notifications/smart_reminder_sync.dart';
import 'widgets/hifz_plans_overview.dart';

/// الاسم البديل الموحد لمركز الحفظ والمراجعة
typedef HifzHubScreen = HifzCenterScreen;

/// مزود خريطة إتقان الحفظ
final _hifzCenterMasteryProvider = FutureProvider<Map<int, String>>((ref) {
  ref.watch(hifzVersionProvider);
  return ref.watch(hifzPrefsProvider).allMasteryMap();
});

/// أنماط تثبيت الحفظ داخل الصفحة
enum HifzReviewMode {
  /// تثبيت ومراجعة كامل الصفحة بنص قرآني متصل
  memorize,

  /// كلمات ناقصة لاختبار الاستحضار
  missingWords,

  /// إكمال الآيات (مطلع الآية ظاهر وباقيها محجوب)
  completeAyah,
}

String _cleanSurahName(String raw) {
  var s = raw.trim();
  s = s
      .replaceFirst(RegExp(r'^(سُ?ورَ?ةُ?|سورة|سُورَةِ|سُورَةَ)\s*'), '')
      .trim();
  return s;
}

String _formatSurahTitle(String raw) {
  final clean = _cleanSurahName(raw);
  return 'سورة $clean';
}

/// مركز الحفظ والمراجعة الشامل والذكي
/// يجمع:
/// ١. تثبيت ومراجعة الحفظ (صفحة بصفحة بنص مصحفي موصول وكلمات ناقصة تفاعلية)
/// ٢. اختبر حفظك (اختبار مرن يتيح اختيار الصفحة أو السورة أو الجزء)
/// ٣. خريطة إتقان الحفظ (مع إمكانية تحديد السورة أو الجزء كاملاً بنقرة واحدة)
class HifzCenterScreen extends ConsumerStatefulWidget {
  const HifzCenterScreen({
    super.key,
    this.initialTab = 0,
    this.initialSubTab,
    this.planId,
    this.initialPage,
    this.initialSurahId,
  });

  final int initialTab;
  final int? initialSubTab;
  final int? planId;
  final int? initialPage;
  final int? initialSurahId;

  @override
  ConsumerState<HifzCenterScreen> createState() => _HifzCenterScreenState();
}

class _HifzCenterScreenState extends ConsumerState<HifzCenterScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _planOrReviewMode = 0; // 0: خطط الحفظ، 1: مراجعة وتثبيت الصفحة
  int _quizOrHeatmapMode = 0; // 0: اختبر حفظك، 1: خريطة الإتقان

  // --- حالة التبويب ١: تثبيت ومراجعة الحفظ ---
  int _currentPage = 1;
  bool _pageLoading = true;
  List<Ayah> _pageAyahs = [];
  Map<int, Surah> _surahMap = {};
  HifzReviewMode _reviewMode = HifzReviewMode.memorize;
  int _missingInterval = 3; // كل 3 كلمات
  final Map<int, Set<int>> _revealedWordIndices = {};
  final Set<int> _revealedAyahIds = {};
  final Set<int> _markedAyahIds = {};

  // --- حالة التبويب ٢: اختبر حفظك ---
  bool _quizActive = false;
  String _quizScopeTitle = '';
  List<Ayah> _quizScopeAyahs = [];
  final Set<int> _quizUsedAyahIds = {};
  int _quizQuestionCount = 5;
  int _quizEffectiveCount = 5;
  int _quizCurrentIndex = 0;
  int _quizScore = 0;
  bool _quizFinished = false;
  Ayah? _quizTargetAyah;
  String _quizPrompt = '';
  String _quizSnippet = '';
  List<String> _quizOptions = [];
  int _quizCorrectOptionIndex = 0;
  int? _quizSelectedOption;
  bool _quizAnswered = false;
  final Random _rng = Random();

  // خيارات إعداد الاختبار
  int _quizScopeSelection = 0; // 0: الصفحة الحالية, 1: سورة, 2: جزء
  int _quizSelectedSurahId = 1;
  int _quizSelectedJuz = 1;

  // --- حالة التبويب ٣: خريطة إتقان الحفظ ---
  int _heatmapViewMode = 0; // 0: سور, 1: أجزاء
  String _heatmapSearchQuery = '';
  int? _heatmapExpandedSurahId;

  void _applyInitialRouteTabs() {
    int mainTab = 0;
    if (widget.initialSubTab != null) {
      mainTab = widget.initialTab.clamp(0, 1);
      if (mainTab == 0) {
        _planOrReviewMode = widget.initialSubTab!.clamp(0, 1);
      } else {
        _quizOrHeatmapMode = widget.initialSubTab!.clamp(0, 1);
      }
    } else if (widget.initialTab == 1) {
      mainTab = 0;
      _planOrReviewMode = 1;
    } else if (widget.initialTab == 2) {
      mainTab = 1;
      _quizOrHeatmapMode = 0;
    } else if (widget.initialTab >= 3) {
      mainTab = 1;
      _quizOrHeatmapMode = 1;
    } else {
      mainTab = 0;
      _planOrReviewMode = 0;
    }
    _tabController.index = mainTab;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
    );
    _applyInitialRouteTabs();
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });

    _currentPage = widget.initialPage ?? 1;
    if (_currentPage < 1) _currentPage = 1;
    if (_currentPage > 604) _currentPage = 604;

    if (widget.initialSurahId != null) {
      _quizSelectedSurahId = widget.initialSurahId!;
      _quizScopeSelection = 1;
    }

    _loadSurahsAndPage();
  }

  @override
  void didUpdateWidget(HifzCenterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab ||
        widget.initialSubTab != oldWidget.initialSubTab) {
      _applyInitialRouteTabs();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSurahsAndPage() async {
    final repo = ref.read(quranRepositoryProvider);
    final surahs = await repo.allSurahs();
    if (!mounted) return;
    _surahMap = {for (final s in surahs) s.id: s};

    // إن كان هنالك خطة محددة، نبدأ بآخر صفحة فيها
    if (widget.initialPage == null && widget.planId != null) {
      final plans = ref.read(hifzPrefsProvider).plans;
      final plan = plans.where((p) => p.id == widget.planId).firstOrNull;
      if (plan != null) {
        try {
          final targetAyah = await repo.ayahById(plan.currentAyahId);
          _currentPage = targetAyah.page;
        } catch (_) {}
      }
    }

    await _loadPage(_currentPage);
  }

  Future<void> _loadPage(int page) async {
    if (page < 1 || page > 604) return;
    setState(() => _pageLoading = true);
    final repo = ref.read(quranRepositoryProvider);
    final ayahs = await repo.ayahsForPage(page);

    if (!mounted) return;
    setState(() {
      _currentPage = page;
      _pageAyahs = ayahs;
      _pageLoading = false;
      _revealedWordIndices.clear();
      _revealedAyahIds.clear();
      _markedAyahIds.clear();
    });
  }

  // ==========================================
  // منطق تثبيت ومراجعة الحفظ
  // ==========================================

  List<String> _splitWords(Ayah ayah) {
    final clean = stripQuranicMarksForDisplay(ayah.textUthmani).trim();
    if (clean.isEmpty) return const [];
    return clean.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  }

  bool _isWordMasked(int ayahId, int wordIndex, int totalWords) {
    if (totalWords <= 2) return false;
    if (wordIndex == 0) return false; // لا نحجب الكلمة الأولى لتبقى مفتاحاً
    return (wordIndex + 1) % _missingInterval == 0;
  }

  Future<void> _markEntirePageAsMastered() async {
    if (_pageAyahs.isEmpty) return;
    final ids = _pageAyahs.map((a) => a.id).toList();
    final hifzPrefs = ref.read(hifzPrefsProvider);
    await hifzPrefs.setMultipleAyahsMasteryStatus(ids, 'mastered');

    if (widget.planId != null) {
      for (final a in _pageAyahs) {
        await hifzPrefs.gradeReview(widget.planId!, a.id, 2);
      }
      unawaited(syncHifzReminder(hifzPrefs));
    }

    ref.read(hifzVersionProvider.notifier).bump();

    if (!mounted) return;
    setState(() {
      _markedAyahIds.addAll(ids);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم تثبيت وإتقان صفحة ${toArabicDigits(_currentPage)} بالكامل بنجاح'),
        backgroundColor: AppColors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _startQuizForCurrentPage() {
    _startQuizWithAyahs(
      ayahs: _pageAyahs,
      title: 'صفحة ${toArabicDigits(_currentPage)}',
    );
    setState(() => _quizOrHeatmapMode = 0);
    _tabController.animateTo(1);
  }

  // ==========================================
  // منطق اختبر حفظك
  // ==========================================

  void _startQuizWithAyahs({required List<Ayah> ayahs, required String title}) {
    if (ayahs.isEmpty) return;
    setState(() {
      _quizScopeTitle = title;
      _quizScopeAyahs = List<Ayah>.from(ayahs);
      _quizUsedAyahIds.clear();
      _quizEffectiveCount = _quizQuestionCount <= 0
          ? _quizScopeAyahs.length
          : min(_quizQuestionCount, _quizScopeAyahs.length);
      _quizActive = true;
      _quizCurrentIndex = 0;
      _quizScore = 0;
      _quizFinished = false;
      _generateQuizQuestion();
    });
  }

  Future<void> _startConfiguredQuiz() async {
    setState(() => _pageLoading = true);
    final repo = ref.read(quranRepositoryProvider);
    List<Ayah> ayahs = [];
    String title = '';

    if (_quizScopeSelection == 0) {
      ayahs = await repo.ayahsForPage(_currentPage);
      title = 'صفحة $_currentPage';
    } else if (_quizScopeSelection == 1) {
      ayahs = await repo.ayahsForSurah(_quizSelectedSurahId);
      final surah = _surahMap[_quizSelectedSurahId];
      title = surah?.nameAr ?? 'سورة $_quizSelectedSurahId';
    } else {
      ayahs = await repo.ayahsForJuz(_quizSelectedJuz);
      title = 'الجزء $_quizSelectedJuz';
    }

    if (!mounted) return;
    setState(() => _pageLoading = false);

    if (ayahs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا توجد آيات كافية في هذا النطاق.')),
      );
      return;
    }

    _startQuizWithAyahs(ayahs: ayahs, title: title);
  }

  void _generateQuizQuestion() {
    if (_quizScopeAyahs.isEmpty || _quizCurrentIndex >= _quizEffectiveCount) {
      setState(() => _quizFinished = true);
      return;
    }

    _quizAnswered = false;
    _quizSelectedOption = null;

    var pool = _quizScopeAyahs
        .where((a) => !_quizUsedAyahIds.contains(a.id))
        .toList();
    if (pool.isEmpty) {
      _quizUsedAyahIds.clear();
      pool = _quizScopeAyahs;
    }
    final target = pool[_rng.nextInt(pool.length)];
    _quizUsedAyahIds.add(target.id);
    _quizTargetAyah = target;

    String safeAyahText(Ayah a) {
      final clean = stripQuranicMarksForDisplay(a.textUthmani).trim();
      return clean.isNotEmpty ? clean : a.textSearch.trim();
    }

    // نوع السؤال: 0 = الآية التالية, 1 = إكمال الآية, 2 = الآية السابقة
    final questionType = _rng.nextInt(3);
    final surahName = _formatSurahTitle(
      _surahMap[target.surah]?.nameArPlain ?? '${target.surah}',
    );

    if (questionType == 0) {
      // ما هي الآية التالية؟
      _quizPrompt = 'ما هي الآية التالية في $surahName بعد قوله تعالى (الآية ${target.ayah}):';
      _quizSnippet = safeAyahText(target);

      // نبحث عن الآية التالية الفعلية
      final nextAyahIndex = _quizScopeAyahs.indexWhere(
        (a) => a.surah == target.surah && a.ayah == target.ayah + 1,
      );

      String correctAnswer;
      if (nextAyahIndex != -1) {
        correctAnswer = safeAyahText(_quizScopeAyahs[nextAyahIndex]);
      } else {
        correctAnswer = '﴿ نهاية السورة الكريمة ﴾';
      }

      // خيارات مشتتة
      final distractors = <String>[];
      final shuffled = List<Ayah>.from(_quizScopeAyahs)..shuffle(_rng);
      for (final a in shuffled) {
        if (a.id != target.id && distractors.length < 3) {
          final text = safeAyahText(a);
          if (text.isNotEmpty && text != correctAnswer && !distractors.contains(text)) {
            distractors.add(text);
          }
        }
      }

      const fallbackDistractors = [
        '﴿ وَكَانَ اللَّهُ عَلِيمًا حَكِيمًا ﴾',
        '﴿ إِنَّ اللَّهَ غَفُورٌ رَّحِيمٌ ﴾',
        '﴿ وَاللَّهُ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ ﴾',
        '﴿ وَإِلَى اللَّهِ تُرْجَعُ الْأُمُورُ ﴾',
        '﴿ إِنَّ فِي ذَٰلِكَ لَآيَاتٍ لِّقَوْمٍ يَعْقِلُونَ ﴾',
      ];
      for (final fallback in fallbackDistractors) {
        if (distractors.length >= 3) break;
        if (fallback != correctAnswer && !distractors.contains(fallback)) {
          distractors.add(fallback);
        }
      }

      final allOptions = [correctAnswer, ...distractors]..shuffle(_rng);
      _quizOptions = allOptions;
      _quizCorrectOptionIndex = allOptions.indexOf(correctAnswer);
    } else if (questionType == 2 && target.ayah > 1) {
      // ما هي الآية السابقة؟ (سؤال أصعب لتمتين الحفظ)
      _quizPrompt = 'ما هي الآية التي تسبق هذه الآية مباشرة في $surahName؟';
      _quizSnippet = safeAyahText(target);
      final prevIdx = _quizScopeAyahs.indexWhere(
        (a) => a.surah == target.surah && a.ayah == target.ayah - 1,
      );
      if (prevIdx != -1) {
        final correctAnswer = safeAyahText(_quizScopeAyahs[prevIdx]);
        final distractors = <String>[];
        final shuffled = List<Ayah>.from(_quizScopeAyahs)..shuffle(_rng);
        for (final a in shuffled) {
          if (a.id != target.id && distractors.length < 3) {
            final text = safeAyahText(a);
            if (text.isNotEmpty && text != correctAnswer && !distractors.contains(text)) {
              distractors.add(text);
            }
          }
        }
        const fallbackPrev = [
          '﴿ إِنَّ اللَّهَ عَلِيمٌ خَبِيرٌ ﴾',
          '﴿ ذَٰلِكَ الْكِتَابُ لَا رَيْبَ فِيهِ ﴾',
          '﴿ وَاعْلَمُوا أَنَّ اللَّهَ شَدِيدُ الْعِقَابِ ﴾',
        ];
        for (final fb in fallbackPrev) {
          if (distractors.length >= 3) break;
          if (fb != correctAnswer && !distractors.contains(fb)) {
            distractors.add(fb);
          }
        }
        final allOptions = [correctAnswer, ...distractors]..shuffle(_rng);
        _quizOptions = allOptions;
        _quizCorrectOptionIndex = allOptions.indexOf(correctAnswer);
      } else {
        _quizPrompt = 'في أي سورة وردت هذه الآية الكريمة؟';
        final correctAnswer = surahName;
        final otherSurahNames = _surahMap.values
            .map((s) => _formatSurahTitle(s.nameArPlain))
            .where((n) => n != correctAnswer)
            .toList()
          ..shuffle(_rng);
        final allOptions = [correctAnswer, ...otherSurahNames.take(3)]..shuffle(_rng);
        _quizOptions = allOptions;
        _quizCorrectOptionIndex = allOptions.indexOf(correctAnswer);
      }
    } else {
      // إكمال الآية
      _quizPrompt = 'أكمل قوله تعالى في $surahName (الآية ${target.ayah}):';
      final words = _splitWords(target);
      if (words.length > 3) {
        final startCount = (words.length * 0.4).ceil().clamp(
          1,
          words.length - 1,
        );
        _quizSnippet = '${words.take(startCount).join(' ')} ...';
        final correctAnswer = words.skip(startCount).join(' ');

        // خيارات مشتتة
        final distractors = <String>[];
        final shuffled = List<Ayah>.from(_quizScopeAyahs)..shuffle(_rng);
        for (final a in shuffled) {
          if (a.id != target.id && distractors.length < 3) {
            final w = _splitWords(a);
            if (w.length > 2) {
              final dText = w.skip(1).join(' ');
              if (dText != correctAnswer && !distractors.contains(dText)) {
                distractors.add(dText);
              }
            }
          }
        }
        const fallbackWords = [
          'وَاللَّهُ عَلِيمٌ حَكِيمٌ',
          'وَكَانَ اللَّهُ غَفُورًا رَحِيمًا',
          'إِنَّ اللَّهَ سَمِيعٌ بَصِيرٌ',
          'وَإِلَيْهِ الْمَصِيرُ',
        ];
        for (final fallback in fallbackWords) {
          if (distractors.length >= 3) break;
          if (fallback != correctAnswer && !distractors.contains(fallback)) {
            distractors.add(fallback);
          }
        }

        final allOptions = [correctAnswer, ...distractors]..shuffle(_rng);
        _quizOptions = allOptions;
        _quizCorrectOptionIndex = allOptions.indexOf(correctAnswer);
      } else {
        _quizSnippet = safeAyahText(target);
        _quizPrompt = 'في أي سورة وردت هذه الآية الكريمة؟';
        final correctAnswer = surahName;
        final distractors = <String>[];
        final otherSurahNames =
            _surahMap.values
                .map((s) => _formatSurahTitle(s.nameArPlain))
                .where((n) => n != correctAnswer)
                .toList()
              ..shuffle(_rng);
        distractors.addAll(otherSurahNames.take(3));
        final allOptions = [correctAnswer, ...distractors]..shuffle(_rng);
        _quizOptions = allOptions;
        _quizCorrectOptionIndex = allOptions.indexOf(correctAnswer);
      }
    }

    setState(() {});
  }

  void _submitQuizAnswer(int selectedIndex) {
    if (_quizAnswered) return;
    final isCorrect = selectedIndex == _quizCorrectOptionIndex;

    setState(() {
      _quizAnswered = true;
      _quizSelectedOption = selectedIndex;
      if (isCorrect) {
        _quizScore++;
        // تحديث آية الحفظ في خريطة الإتقان تلقائياً عند الإجابة الصحيحة!
        if (_quizTargetAyah != null) {
          ref
              .read(hifzPrefsProvider)
              .setAyahMasteryStatus(_quizTargetAyah!.id, 'mastered');
          ref.read(hifzVersionProvider.notifier).bump();
        }
      }
    });
  }

  void _nextQuizQuestion() {
    setState(() {
      _quizCurrentIndex++;
      _generateQuizQuestion();
    });
  }

  // ==========================================
  // منطق خريطة إتقان الحفظ مع التحديد الجماعي
  // ==========================================

  Future<void> _setSurahMastery(Surah surah, String status) async {
    final repo = ref.read(quranRepositoryProvider);
    final ayahs = await repo.ayahsForSurah(surah.id);
    final ids = ayahs.map((a) => a.id).toList();

    await ref
        .read(hifzPrefsProvider)
        .setMultipleAyahsMasteryStatus(ids, status);
    ref.read(hifzVersionProvider.notifier).bump();

    if (!mounted) return;
    final msg = status == 'mastered'
        ? 'تم تحديد ${_formatSurahTitle(surah.nameAr)} كاملة كمتقنة ⭐'
        : status == 'needsReview'
        ? 'تم تحديد ${_formatSurahTitle(surah.nameAr)} للمراجعة ⏳'
        : 'تم إلغاء تحديد ${_formatSurahTitle(surah.nameAr)}';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: status == 'mastered'
            ? const Color(0xFF2E7D32)
            : status == 'needsReview'
            ? const Color(0xFFF57F17)
            : Colors.grey.shade800,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _setJuzMastery(int juzNumber, String status) async {
    final repo = ref.read(quranRepositoryProvider);
    final ayahs = await repo.ayahsForJuz(juzNumber);
    final ids = ayahs.map((a) => a.id).toList();

    await ref
        .read(hifzPrefsProvider)
        .setMultipleAyahsMasteryStatus(ids, status);
    ref.read(hifzVersionProvider.notifier).bump();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم تحديث إتقان الجزء ${toArabicDigits(juzNumber)} بالكامل'),
        backgroundColor: AppColors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _setAyahQuickToggle(int ayahId, String? currentStatus) async {
    String nextStatus;
    if (currentStatus == null || currentStatus == 'unmemorized') {
      nextStatus = 'mastered';
    } else if (currentStatus == 'mastered') {
      nextStatus = 'needsReview';
    } else {
      nextStatus = 'unmemorized';
    }

    await ref.read(hifzPrefsProvider).setAyahMasteryStatus(ayahId, nextStatus);
    ref.read(hifzVersionProvider.notifier).bump();
  }

  // ==========================================
  // بناء الواجهة الرئيسية
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(
          MediaQuery.textScalerOf(context).scale(126).clamp(126.0, 156.0),
        ),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0F3B32), Color(0xFF08221D)],
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'رجوع',
                        icon: const Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      const Expanded(
                        child: Text(
                          'مركز الحفظ والمراجعة الذكي',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: false,
                    indicator: BoxDecoration(
                      color: AppColors.goldDeep,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white70,
                    labelStyle: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      fontFamily: 'Cairo',
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      fontFamily: 'Cairo',
                    ),
                    tabs: const [
                      Tab(text: 'الحفظ والمراجعة'),
                      Tab(text: 'الاختبار والإتقان'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          Column(
            children: [
              _SubSectionSwitcher(
                firstLabel: 'خطط الحفظ',
                secondLabel: 'تثبيت الصفحات',
                selectedIndex: _planOrReviewMode,
                onChanged: (idx) => setState(() => _planOrReviewMode = idx),
              ),
              Expanded(
                child: _planOrReviewMode == 0
                    ? HifzPlansOverview(
                        onNavigateTab: (legacyTab) {
                          setState(() {
                            if (legacyTab == 1) {
                              _planOrReviewMode = 1;
                            } else if (legacyTab == 2) {
                              _quizOrHeatmapMode = 0;
                              _tabController.animateTo(1);
                            } else if (legacyTab == 3) {
                              _quizOrHeatmapMode = 1;
                              _tabController.animateTo(1);
                            }
                          });
                        },
                      )
                    : _buildReviewTab(accent, isDark),
              ),
            ],
          ),
          Column(
            children: [
              _SubSectionSwitcher(
                firstLabel: 'اختبر حفظك',
                secondLabel: 'خريطة الإتقان',
                selectedIndex: _quizOrHeatmapMode,
                onChanged: (idx) => setState(() => _quizOrHeatmapMode = idx),
              ),
              Expanded(
                child: _quizOrHeatmapMode == 0
                    ? _buildQuizTab(accent, isDark)
                    : _buildHeatmapTab(accent, isDark),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // التبويب ١: تثبيت ومراجعة الحفظ (المعاد تصميمه)
  // ==========================================

  Widget _buildReviewTab(Color accent, bool isDark) {
    final surahNames = _pageAyahs
        .map((a) => _surahMap[a.surah]?.nameArPlain ?? 'سورة ${a.surah}')
        .toSet()
        .join(' · ');
    final juzNumber = _pageAyahs.isNotEmpty ? _pageAyahs.first.juz : 1;

    return Column(
      children: [
        // ١. ترويسة الصفحة والتنقل السريع
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppCard.surface(context),
            border: Border(
              bottom: BorderSide(
                color: AppCard.border(context),
              ),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                tooltip: 'الصفحة السابقة',
                onPressed: _currentPage > 1
                    ? () => _loadPage(_currentPage - 1)
                    : null,
              ),
              Expanded(
                child: InkWell(
                  onTap: _showPageJumpModal,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'صفحة $_currentPage من 604',
                                  style: TextStyle(
                                    color: accent,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'الجزء $juzNumber',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                        if (surahNames.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              surahNames,
                              style: TextStyle(
                                fontSize: 11,
                                color: accent.withValues(alpha: 0.8),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
                tooltip: 'الصفحة التالية',
                onPressed: _currentPage < 604
                    ? () => _loadPage(_currentPage + 1)
                    : null,
              ),
            ],
          ),
        ),

        // ٢. محدد الأنماط الثلاثة
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
          child: SegmentedButton<HifzReviewMode>(
            segments: const [
              ButtonSegment(
                value: HifzReviewMode.memorize,
                label: Text('تثبيت ومراجعة', style: TextStyle(fontSize: 11.5)),
                icon: Icon(Icons.auto_stories_rounded, size: 16),
              ),
              ButtonSegment(
                value: HifzReviewMode.missingWords,
                label: Text('كلمات ناقصة', style: TextStyle(fontSize: 11.5)),
                icon: Icon(Icons.extension_rounded, size: 16),
              ),
              ButtonSegment(
                value: HifzReviewMode.completeAyah,
                label: Text('إكمال الآية', style: TextStyle(fontSize: 11.5)),
                icon: Icon(Icons.visibility_off_rounded, size: 16),
              ),
            ],
            selected: {_reviewMode},
            onSelectionChanged: (set) => setState(() {
              _reviewMode = set.first;
              _revealedWordIndices.clear();
              _revealedAyahIds.clear();
            }),
          ),
        ),

        // ٣. شريط تحكم فرعي مخصص للنمط (يلتف تلقائياً بدون قص في الشاشات الضيقة)
        if (_reviewMode == HifzReviewMode.missingWords)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'نسبة الإخفاء:',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
                ChoiceChip(
                  label: const Text('سهل', style: TextStyle(fontSize: 11)),
                  selected: _missingInterval == 4,
                  onSelected: (_) => setState(() {
                    _missingInterval = 4;
                    _revealedWordIndices.clear();
                  }),
                ),
                ChoiceChip(
                  label: const Text('متوسط', style: TextStyle(fontSize: 11)),
                  selected: _missingInterval == 3,
                  onSelected: (_) => setState(() {
                    _missingInterval = 3;
                    _revealedWordIndices.clear();
                  }),
                ),
                ChoiceChip(
                  label: const Text('متقدم', style: TextStyle(fontSize: 11)),
                  selected: _missingInterval == 2,
                  onSelected: (_) => setState(() {
                    _missingInterval = 2;
                    _revealedWordIndices.clear();
                  }),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() {
                      for (final a in _pageAyahs) {
                        final words = _splitWords(a);
                        final set = <int>{};
                        for (var i = 0; i < words.length; i++) {
                          set.add(i);
                        }
                        _revealedWordIndices[a.id] = set;
                      }
                    });
                  },
                  child: const Text(
                    'كشف الكل',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () =>
                      setState(() => _revealedWordIndices.clear()),
                  child: const Text(
                    'إخفاء',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          )
        else if (_reviewMode == HifzReviewMode.completeAyah)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'انقر على الآية لإظهار باقيها من حفظك:',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => setState(
                    () =>
                        _revealedAyahIds.addAll(_pageAyahs.map((a) => a.id)),
                  ),
                  child: const Text(
                    'كشف الكل',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => setState(() => _revealedAyahIds.clear()),
                  child: const Text(
                    'إخفاء الكل',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),

        // ٤. متن الصفحة القرآنية بنص مصحفي موصول وانسيابي
        Expanded(
          child: _pageLoading
              ? const LoadingState(label: 'جارٍ تحميل الصفحة…')
              : _pageAyahs.isEmpty
              ? const EmptyState(
                  icon: Icons.menu_book_rounded,
                  message: 'لا توجد آيات في هذه الصفحة',
                )
              : Container(
                  margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0E211C)
                        : const Color(0xFFFAF7F0),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (isDark ? AppColors.lineDark : AppColors.line)
                          .withValues(alpha: 0.6),
                      width: 1.2,
                    ),
                  ),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: _buildFlowingMushafPage(accent, isDark),
                  ),
                ),
        ),

        // ٥. شريط الأزرار التفاعلية أسفل التثبيت
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: AppCard.surface(context),
            border: Border(
              top: BorderSide(
                color: AppCard.border(context),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.check_circle_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('تثبيت وإتقان الصفحة'),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _markEntirePageAsMastered,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.quiz_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('اختبر الصفحة'),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _startQuizForCurrentPage,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// النص القرآني المتصل الأنيق بدلاً من البطاقات المجزأة المنفصلة
  Widget _buildFlowingMushafPage(Color accent, bool isDark) {
    final spans = <InlineSpan>[];

    for (final ayah in _pageAyahs) {
      final isMarked = _markedAyahIds.contains(ayah.id);
      final isSurahStart = ayah.ayah == 1;
      final surah = _surahMap[ayah.surah];

      // ترويسة بداية السورة إن كانت أول آية — بارتفاع مريح يمنع قص التشكيل والحروف
      if (isSurahStart && surah != null) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Text(
                surah.nameAr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Amiri',
                  fontSize: 20,
                  height: 1.5,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
            ),
          ),
        );
      }

      if (_reviewMode == HifzReviewMode.memorize) {
        // نمط التثبيت المفتوح
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () {
                setState(() {
                  if (isMarked) {
                    _markedAyahIds.remove(ayah.id);
                  } else {
                    _markedAyahIds.add(ayah.id);
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: isMarked
                      ? const Color(0xFF2E7D32).withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  stripQuranicMarksForDisplay(ayah.textUthmani),
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 21,
                    height: 2.1,
                    color: isMarked
                        ? (isDark
                              ? const Color(0xFF81C784)
                              : const Color(0xFF1B5E20))
                        : (isDark ? Colors.white : const Color(0xFF1C2733)),
                    fontWeight: isMarked ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ),
        );
      } else if (_reviewMode == HifzReviewMode.missingWords) {
        // نمط الكلمات الناقصة
        final words = _splitWords(ayah);
        final revealedSet = _revealedWordIndices[ayah.id] ?? const <int>{};

        for (var i = 0; i < words.length; i++) {
          final word = words[i];
          final isMasked = _isWordMasked(ayah.id, i, words.length);

          if (isMasked) {
            final isRevealed = revealedSet.contains(i);
            spans.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: InkWell(
                  onTap: () {
                    setState(() {
                      final set = _revealedWordIndices.putIfAbsent(
                        ayah.id,
                        () => <int>{},
                      );
                      if (isRevealed) {
                        set.remove(i);
                      } else {
                        set.add(i);
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isRevealed
                          ? const Color(0xFF1B8A72).withValues(alpha: 0.18)
                          : accent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isRevealed
                            ? const Color(0xFF1B8A72)
                            : accent.withValues(alpha: 0.6),
                        width: 1.1,
                      ),
                    ),
                    child: Text(
                      isRevealed ? word : ' ⋯⋯ ',
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isRevealed ? const Color(0xFF1B8A72) : accent,
                      ),
                    ),
                  ),
                ),
              ),
            );
          } else {
            spans.add(
              TextSpan(
                text: ' $word ',
                style: TextStyle(
                  fontFamily: 'AmiriQuran',
                  fontSize: 21,
                  height: 2.1,
                  color: isDark ? Colors.white : const Color(0xFF1C2733),
                ),
              ),
            );
          }
        }
      } else {
        // نمط إكمال الآية — كلمات متدفّقة بطبيعية مع كبسولة مدمجة لإظهار المتبقي فقط
        final words = _splitWords(ayah);
        final isRevealed = _revealedAyahIds.contains(ayah.id);
        final startCount = (words.length * 0.35).ceil().clamp(1, words.length);
        final visiblePart = words.take(startCount).join(' ');
        final hiddenPart = words.skip(startCount).join(' ');

        void toggleAyah() {
          setState(() {
            if (isRevealed) {
              _revealedAyahIds.remove(ayah.id);
            } else {
              _revealedAyahIds.add(ayah.id);
            }
          });
        }

        spans.add(
          TextSpan(
            text: '$visiblePart ',
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 21,
              height: 2.1,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
        );
        if (hiddenPart.isNotEmpty) {
          if (isRevealed) {
            spans.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: InkWell(
                  onTap: toggleAyah,
                  borderRadius: BorderRadius.circular(6),
                  child: Text(
                    '$hiddenPart ',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'AmiriQuran',
                      fontSize: 21,
                      height: 2.1,
                      color: isDark
                          ? AppColors.inkOnDark
                          : const Color(0xFF1C2733),
                    ),
                  ),
                ),
              ),
            );
          } else {
            spans.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: InkWell(
                  onTap: toggleAyah,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.32),
                      ),
                    ),
                    child: Text(
                      'إكمال الآية …',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
        }
      }

      // رقم الآية وزخرفتها
      spans.add(
        TextSpan(
          text: ' ﴿${ayah.ayah}﴾ ',
          style: TextStyle(
            fontFamily: 'AmiriQuran',
            fontSize: 18,
            color: accent,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.justify,
      textDirection: TextDirection.rtl,
    );
  }

  Future<void> _showPageJumpModal() async {
    final pageCtrl = TextEditingController(text: '$_currentPage');
    try {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppCard.surface(context),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'الانتقال إلى صفحة في المصحف',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: pageCtrl,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: 'أدخل رقم الصفحة (١ - ٦٠٤)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                AppPrimaryButton(
                  onPressed: () {
                    final p = int.tryParse(pageCtrl.text.trim());
                    if (p != null && p >= 1 && p <= 604) {
                      Navigator.of(ctx).pop();
                      _loadPage(p);
                    }
                  },
                  label: 'انتقال',
                ),
              ],
            ),
          );
        },
      );
    } finally {
      pageCtrl.dispose();
    }
  }

  void _showQuizSurahPickerSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        final onSurface = Theme.of(sheetContext).colorScheme.onSurface;
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
        var query = '';
        final surahsList = _surahMap.values.toList()
          ..sort((a, b) => a.id.compareTo(b.id));

        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.82,
            child: StatefulBuilder(
              builder: (sheetContext, setSheetState) {
                final filtered = query.trim().isEmpty
                    ? surahsList
                    : surahsList.where((s) {
                        final q = query.trim();
                        return s.nameArPlain.contains(q) ||
                            s.nameAr.contains(q) ||
                            s.id.toString() == q;
                      }).toList();

                return Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: onSurface.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'اختر السورة للاختبار',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: TextField(
                        onChanged: (v) => setSheetState(() => query = v),
                        decoration: InputDecoration(
                          hintText: 'ابحث باسم السورة أو رقمها...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          filled: true,
                          fillColor: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF4F1EA),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                'لا توجد سورة مطابقة',
                                style: TextStyle(
                                  color: onSurface.withValues(alpha: 0.5),
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filtered.length,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              itemBuilder: (context, i) {
                                final s = filtered[i];
                                final isSelected = s.id == _quizSelectedSurahId;
                                return ListTile(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  selected: isSelected,
                                  selectedTileColor: AppColors.teal.withValues(
                                    alpha: 0.12,
                                  ),
                                  leading: CircleAvatar(
                                    radius: 16,
                                    backgroundColor: isSelected
                                        ? AppColors.teal
                                        : (isDark
                                              ? Colors.white12
                                              : const Color(0xFFE5ECE8)),
                                    child: Text(
                                      '${s.id}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: isSelected
                                            ? Colors.white
                                            : onSurface,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    _formatSurahTitle(s.nameArPlain),
                                    style: TextStyle(
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? AppColors.teal
                                          : onSurface,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${s.ayahCount} آية · ${s.revelationPlace == 'makkah' ? "مكية" : "مدنية"}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: onSurface.withValues(alpha: 0.55),
                                    ),
                                  ),
                                  trailing: isSelected
                                      ? const Icon(
                                          Icons.check_circle_rounded,
                                          color: AppColors.teal,
                                        )
                                      : null,
                                  onTap: () {
                                    setState(() => _quizSelectedSurahId = s.id);
                                    Navigator.of(sheetContext).pop();
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  void _showQuizJuzPickerSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        final onSurface = Theme.of(sheetContext).colorScheme.onSurface;
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;

        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.65,
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'اختر الجزء للاختبار',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          childAspectRatio: 2.2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                    itemCount: 30,
                    itemBuilder: (context, i) {
                      final juz = i + 1;
                      final isSelected = juz == _quizSelectedJuz;
                      return InkWell(
                        onTap: () {
                          setState(() => _quizSelectedJuz = juz);
                          Navigator.of(sheetContext).pop();
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.teal
                                : (isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : Colors.white),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.teal
                                  : (isDark ? Colors.white12 : Colors.black12),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              'الجزء $juz',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.white : onSurface,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // التبويب ٢: اختبر حفظك (مع لوحة الإعداد المرنة)
  // ==========================================

  Widget _buildQuizTab(Color accent, bool isDark) {
    if (_quizActive) {
      return _buildActiveQuizView(accent, isDark);
    }

    final selectedSurah = _surahMap[_quizSelectedSurahId];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // بطاقة الترحيب التوجيهية
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF1B2A26), const Color(0xFF14201D)]
                    : [const Color(0xFFE8F5F1), const Color(0xFFD7EDE6)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: accent.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.quiz_rounded, color: accent, size: 36),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'اختبارات الحفظ الذكية',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0E4D40),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'اختر نطاق السورة أو الصفحة أو الجزء وسنختبر حفظك بالآيات التالية وإكمال الكلمات بدقة.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // تحديد نطاق الاختبار
          const Text(
            '١. نطاق الاختبار:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 0,
                label: Text(
                  'صفحة $_currentPage',
                  style: const TextStyle(fontSize: 12),
                ),
                icon: const Icon(Icons.menu_book_rounded, size: 16),
              ),
              const ButtonSegment(
                value: 1,
                label: Text('سورة محددة', style: TextStyle(fontSize: 12)),
                icon: Icon(Icons.bookmark_border_rounded, size: 16),
              ),
              const ButtonSegment(
                value: 2,
                label: Text('جزء كامل', style: TextStyle(fontSize: 12)),
                icon: Icon(Icons.view_week_rounded, size: 16),
              ),
            ],
            selected: {_quizScopeSelection},
            onSelectionChanged: (set) =>
                setState(() => _quizScopeSelection = set.first),
          ),
          const SizedBox(height: 14),

          // منتقي السورة الراقي (بدل القائمة المنسدلة البدائية)
          if (_quizScopeSelection == 1 && selectedSurah != null) ...[
            InkWell(
              onTap: _showQuizSurahPickerSheet,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: AppCard.surface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '${selectedSurah.id}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: accent,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _formatSurahTitle(selectedSurah.nameArPlain),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            '${selectedSurah.ayahCount} آية · اضغط لتغيير السورة',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: accent,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ] else if (_quizScopeSelection == 2) ...[
            InkWell(
              onTap: _showQuizJuzPickerSheet,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: AppCard.surface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '$_quizSelectedJuz',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: accent,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الجزء $_quizSelectedJuz من القرآن الكريم',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            'اضغط لتغيير الجزء',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: accent,
                      size: 22,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // عدد الأسئلة
          const Text(
            '٢. عدد الأسئلة:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [5, 10, 20, -1].map((count) {
              return ChoiceChip(
                label: Text(count == -1 ? 'مفتوح (كل النطاق)' : '$count أسئلة'),
                selected: _quizQuestionCount == count,
                onSelected: (_) =>
                    setState(() => _quizQuestionCount = count),
              );
            }).toList(),
          ),
          const SizedBox(height: 28),

          // زر بدء الاختبار الفخم
          ElevatedButton.icon(
            icon: const Icon(Icons.play_arrow_rounded, size: 24),
            label: const Text(
              'ابدأ الاختبار الآن',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              // لون التمييز فاتح بالوضع الليلي — الأبيض فوقه غير مقروء.
              foregroundColor: Theme.of(context).colorScheme.onSecondary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 3,
            ),
            onPressed: _startConfiguredQuiz,
          ),
        ],
      ),
    );
  }

  /// واجهة الاختبار الجارية
  Widget _buildActiveQuizView(Color accent, bool isDark) {
    if (_quizFinished) {
      final percent = _quizEffectiveCount > 0
        ? ((_quizScore / _quizEffectiveCount) * 100).round()
        : 0;
      final isGreat = percent >= 80;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (isGreat ? Colors.amber : accent).withValues(
                    alpha: 0.15,
                  ),
                ),
                child: Icon(
                  isGreat
                      ? Icons.emoji_events_rounded
                      : Icons.thumb_up_alt_rounded,
                  color: isGreat ? Colors.amber : accent,
                  size: 52,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                isGreat
                    ? 'ما شاء الله! حفظ متقن'
                    : 'أحسنت! واصل المراجعة والتعاهد',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'أجبت على $_quizScore من أصل $_quizEffectiveCount سؤال بنجاح ($percent٪)',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: AppCard.surface(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppCard.border(context),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      children: [
                        const Text(
                          'الصحيحة',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$_quizScore',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 32),
                    Container(
                      width: 1,
                      height: 32,
                      color: Colors.grey.withValues(alpha: 0.3),
                    ),
                    const SizedBox(width: 32),
                    Column(
                      children: [
                        const Text(
                          'الخاطئة',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${(_quizEffectiveCount - _quizScore).clamp(0, 9999)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('تغيير النطاق'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => setState(() => _quizActive = false),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('إعادة الاختبار'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      // لون التمييز فاتح بالوضع الليلي — الأبيض فوقه غير مقروء.
                      foregroundColor: Theme.of(context).colorScheme.onSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _startConfiguredQuiz,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // شريط التقدم ونطاق الاختبار
          Row(
            children: [
              Text(
                'السؤال ${_quizCurrentIndex + 1} من $_quizEffectiveCount',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: accent,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _quizScopeTitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (_quizCurrentIndex + 1) / _quizEffectiveCount,
              color: accent,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 20),

          // بطاقة السؤال
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _quizPrompt,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.white70 : Colors.black87,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.black26 : const Color(0xFFF9F7F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    _quizSnippet,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'AmiriQuran',
                      fontSize: 22,
                      height: 2.0,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF1B3022),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // الخيارات المرتبة
          for (var i = 0; i < _quizOptions.length; i++) ...[
            Builder(
              builder: (context) {
                final optionText = _quizOptions[i];
                final isSelected = _quizSelectedOption == i;
                final isCorrect = i == _quizCorrectOptionIndex;

                Color borderColor = isDark ? Colors.white12 : Colors.black12;
                Color bgColor = AppCard.surface(context);

                if (_quizAnswered) {
                  if (isCorrect) {
                    borderColor = Colors.green;
                    bgColor = Colors.green.withValues(alpha: 0.15);
                  } else if (isSelected) {
                    borderColor = Colors.red;
                    bgColor = Colors.red.withValues(alpha: 0.15);
                  }
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _submitQuizAnswer(i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor, width: 1.5),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: (_quizAnswered && isCorrect)
                                  ? Colors.green
                                  : (_quizAnswered && isSelected && !isCorrect)
                                  ? Colors.red
                                  : (isDark
                                        ? Colors.white10
                                        : const Color(0xFFE8ECEF)),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: (_quizAnswered && isCorrect)
                                  ? const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                      size: 16,
                                    )
                                  : (_quizAnswered && isSelected && !isCorrect)
                                  ? const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white,
                                      size: 16,
                                    )
                                  : Text(
                                      ['أ', 'ب', 'ج', 'د'][i.clamp(0, 3)],
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.white70
                                            : AppColors.ink,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              optionText,
                              textDirection: TextDirection.rtl,
                              style: TextStyle(
                                fontFamily: 'AmiriQuran',
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1C2733),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],

          if (_quizAnswered) ...[
            const SizedBox(height: 14),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                // لون التمييز فاتح بالوضع الليلي — الأبيض فوقه غير مقروء.
                foregroundColor: Theme.of(context).colorScheme.onSecondary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _nextQuizQuestion,
              child: Text(
                _quizCurrentIndex + 1 >= _quizEffectiveCount
                    ? 'عرض النتيجة النهائية'
                    : 'السؤال التالي',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // التبويب ٣: خريطة إتقان الحفظ (مع التحديد الجماعي السهل)
  // ==========================================

  Widget _buildHeatmapTab(Color accent, bool isDark) {
    final masteryAsync = ref.watch(_hifzCenterMasteryProvider);
    final surahsAsync = ref.watch(allSurahsProvider);

    return masteryAsync.when(
      loading: () => const LoadingState(label: 'جارٍ تحميل خريطة الإتقان…'),
      error: (e, _) => ErrorState(
        title: 'تعذّر تحميل بيانات الإتقان',
        subtitle: 'أعد المحاولة بعد لحظات.',
        onRetry: () => ref.invalidate(_hifzCenterMasteryProvider),
      ),
      data: (masteryMap) {
        final totalMastered = masteryMap.values
            .where((v) => v == 'mastered')
            .length;
        final totalNeedsReview = masteryMap.values
            .where((v) => v == 'needsReview')
            .length;
        final totalSaved = totalMastered + totalNeedsReview;
        final percent = (totalSaved / 6236 * 100).toStringAsFixed(1);

        return surahsAsync.when(
          loading: () => const LoadingState(label: 'جارٍ تحميل السور…'),
          error: (e, _) => ErrorState(
            title: 'تعذّر تحميل السور',
            subtitle: 'أعد المحاولة بعد لحظات.',
            onRetry: () => ref.invalidate(allSurahsProvider),
          ),
          data: (surahs) {
            return Column(
              children: [
                // بطاقة الإحصائيات الشاملة
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppCard.surface(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppCard.border(context),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$totalSaved / ٦٢٣٦ آية',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: accent,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'نسبة الإنجاز: $percent٪',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 14,
                                  color: const Color(0xFF2E7D32),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'متقن: $totalMastered',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                const SizedBox(width: 12),
                                Icon(
                                  Icons.access_time_filled_rounded,
                                  size: 14,
                                  color: const Color(0xFFF57F17),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'مراجعة: $totalNeedsReview',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accent.withValues(alpha: 0.12),
                          border: Border.all(color: accent, width: 2),
                        ),
                        child: Center(
                          child: Text(
                            '$percent٪',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // شريط التبديل بين السور والأجزاء
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(
                              value: 0,
                              label: Text('حسب السور (١١٤)'),
                            ),
                            ButtonSegment(
                              value: 1,
                              label: Text('حسب الأجزاء (٣٠)'),
                            ),
                          ],
                          selected: {_heatmapViewMode},
                          onSelectionChanged: (set) =>
                              setState(() => _heatmapViewMode = set.first),
                        ),
                      ),
                    ],
                  ),
                ),

                if (_heatmapViewMode == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: TextField(
                      onChanged: (q) =>
                          setState(() => _heatmapSearchQuery = q.trim()),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم السورة أو رقمها...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),

                // محتوى السور أو الأجزاء
                Expanded(
                  child: _heatmapViewMode == 0
                      ? Builder(
                          builder: (context) {
                            final filtered = surahs.where((s) {
                              if (_heatmapSearchQuery.isEmpty) return true;
                              return s.nameAr.contains(_heatmapSearchQuery) ||
                                  s.id.toString() == _heatmapSearchQuery;
                            }).toList();
                            return ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, i) {
                                final surah = filtered[i];
                                final isExpanded =
                                    _heatmapExpandedSurahId == surah.id;
                                return _buildSurahMasteryTile(
                                  surah,
                                  masteryMap,
                                  isExpanded,
                                  accent,
                                  isDark,
                                );
                              },
                            );
                          },
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          itemCount: 30,
                          itemBuilder: (context, i) {
                            final juz = i + 1;
                            return _buildJuzMasteryTile(
                              juz,
                              masteryMap,
                              accent,
                              isDark,
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// عنصر سورة مع أزرار التحديد السريع الجماعية (الحل الجذري لمعاناة التحديد الفردي)
  Widget _buildSurahMasteryTile(
    Surah surah,
    Map<int, String> masteryMap,
    bool isExpanded,
    Color accent,
    bool isDark,
  ) {
    final ayahsAsync = ref.watch(_surahAyahsProvider(surah.id));

    return ayahsAsync.when(
      loading: () => const SizedBox(height: 50),
      error: (_, __) => const SizedBox.shrink(),
      data: (ayahs) {
        int mastered = 0;
        int needsReview = 0;
        for (final a in ayahs) {
          final st = masteryMap[a.id];
          if (st == 'mastered') mastered++;
          if (st == 'needsReview') needsReview++;
        }
        final total = mastered + needsReview;
        final ratio = ayahs.isEmpty ? 0.0 : total / ayahs.length;

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: AppCard.surface(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: ratio == 1.0
                  ? (isDark ? AppColors.greenOnDark : AppColors.green)
                      .withValues(alpha: 0.6)
                  : AppCard.border(context),
            ),
          ),
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() {
                    _heatmapExpandedSurahId = isExpanded ? null : surah.id;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ratio == 1.0
                              ? const Color(0xFF2E7D32).withValues(alpha: 0.15)
                              : accent.withValues(alpha: 0.1),
                        ),
                        child: Center(
                          child: Text(
                            '${surah.id}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: ratio == 1.0
                                  ? const Color(0xFF2E7D32)
                                  : accent,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              surah.nameAr,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                            Text(
                              '${ayahs.length} آية · $mastered متقن · $needsReview مراجعة',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${(ratio * 100).toInt()}٪',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: ratio > 0
                              ? const Color(0xFF2E7D32)
                              : Colors.grey,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        isExpanded ? Icons.expand_less : Icons.expand_more,
                        color: Colors.grey,
                      ),
                    ],
                  ),
                ),
              ),

              // منطقة التحديد الجماعي السريع عند التوسيع
              if (isExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Divider(height: 1),
                      const SizedBox(height: 10),

                      // أزرار التحديد الجماعي السريع للسورة
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.star_rounded, size: 16),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'إتقان كامل السورة ⭐',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2E7D32),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () =>
                                  _setSurahMastery(surah, 'mastered'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(
                                Icons.access_time_rounded,
                                size: 15,
                              ),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'تحتاج مراجعة ⏳',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFF57F17),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () =>
                                  _setSurahMastery(surah, 'needsReview'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: Colors.red,
                            ),
                            tooltip: 'إلغاء حفظ السورة',
                            onPressed: () =>
                                _setSurahMastery(surah, 'unmemorized'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // شبكة الآيات السريعة (النقر المباشر يقلب الحالة فوراً دون نوافذ منبثقة!)
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: ayahs.map((a) {
                          final st = masteryMap[a.id];
                          Color blockColor;
                          Color textColor;

                          if (st == 'mastered') {
                            blockColor = const Color(0xFF2E7D32);
                            textColor = Colors.white;
                          } else if (st == 'needsReview') {
                            blockColor = const Color(0xFFF57F17);
                            textColor = Colors.white;
                          } else {
                            blockColor = isDark
                                ? Colors.white10
                                : const Color(0xFFEEEEEE);
                            textColor = isDark
                                ? Colors.white70
                                : Colors.black87;
                          }

                          return InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _setAyahQuickToggle(a.id, st),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: blockColor,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Center(
                                child: Text(
                                  toArabicDigits(a.ayah),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: textColor,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// عنصر الجزء مع زر الإتقان الكامل
  Widget _buildJuzMasteryTile(
    int juzNumber,
    Map<int, String> masteryMap,
    Color accent,
    bool isDark,
  ) {
    final ayahsAsync = ref.watch(_juzAyahsProvider(juzNumber));

    return ayahsAsync.when(
      loading: () => const SizedBox(height: 50),
      error: (_, __) => const SizedBox.shrink(),
      data: (ayahs) {
        int mastered = 0;
        int needsReview = 0;
        for (final a in ayahs) {
          final st = masteryMap[a.id];
          if (st == 'mastered') mastered++;
          if (st == 'needsReview') needsReview++;
        }
        final total = mastered + needsReview;
        final ratio = ayahs.isEmpty ? 0.0 : total / ayahs.length;
        final percent = (ratio * 100).toInt();

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppCard.surface(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppCard.border(context),
            ),
          ),
          child: Row(
            children: [
              Text(
                'الجزء ${toArabicDigits(juzNumber)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '(${toArabicDigits(ayahs.length)} آية · ${toArabicDigits(mastered)} متقن · ${toArabicDigits(percent)}٪)',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                icon: const Icon(Icons.star_rounded, size: 14),
                label: const Text('إتقان', style: TextStyle(fontSize: 11)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => _setJuzMastery(juzNumber, 'mastered'),
              ),
            ],
          ),
        );
      },
    );
  }
}

final _surahAyahsProvider = FutureProvider.family<List<Ayah>, int>((
  ref,
  surahId,
) {
  return ref.watch(quranRepositoryProvider).ayahsForSurah(surahId);
});

final _juzAyahsProvider = FutureProvider.family<List<Ayah>, int>((ref, juz) {
  return ref.watch(quranRepositoryProvider).ayahsForJuz(juz);
});

class _SubSectionSwitcher extends StatelessWidget {
  const _SubSectionSwitcher({
    required this.firstLabel,
    required this.secondLabel,
    required this.selectedIndex,
    required this.onChanged,
  });

  final String firstLabel;
  final String secondLabel;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surface2Dark : AppColors.paper2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCard.border(context)),
      ),
      child: Row(
        children: [
          for (final item in [(0, firstLabel), (1, secondLabel)])
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(item.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selectedIndex == item.$1
                        ? AppColors.green
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selectedIndex == item.$1
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: selectedIndex == item.$1
                          ? Colors.white
                          : onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

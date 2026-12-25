import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/data/quran/quran_providers.dart';
import '../../../core/data/tajweed/tajweed_data.dart';
import '../../../core/data/user/audio_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/text/arabic_normalizer.dart' show normalizeArabicSearch;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/islamic_pattern.dart';
import '../../../core/theme/soft_ui.dart';
import '../../audio/reciters.dart'
    show ayahAudioUrl, reciterById, ReciterAudioMode;
import '../../learning/learning_tracks_screen.dart';
import '../../mushaf/mushaf_screen.dart';
import '../../mushaf/mushaf_settings.dart'
    show MushafFontEdition, mushafFontEditionProvider;
import 'tajweed_color_legend_sheet.dart';

/// تحويل سلسلة لون hex إلى [Color] — مقاومة لبيانات فاسدة: أي سلسلة غير
/// قابلة للتحليل السداسي عشر (فارغة/رموز غريبة) ترجع لِلون ذهبي افتراضي
/// بدل رمي `FormatException` يُسقط بناء بطاقة الحكم كاملة.
Color tajweedHexToColor(String hex) {
  final normalized = hex.replaceFirst('#', '').trim();
  final withAlpha = normalized.length == 6 ? 'ff$normalized' : normalized;
  final parsed = int.tryParse(withAlpha, radix: 16);
  return parsed == null ? AppColors.goldDeep : Color(parsed);
}

class TajweedScreen extends ConsumerStatefulWidget {
  const TajweedScreen({super.key});

  @override
  ConsumerState<TajweedScreen> createState() => _TajweedScreenState();
}

class _TajweedScreenState extends ConsumerState<TajweedScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  AudioPlayer? _examplePlayer;
  String? _playingExampleKey;
  String? _loadingExampleKey;
  Map<String, int>? _surahIdsByName;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _examplePlayer?.dispose();
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _normalizeSurahKey(String raw) {
    var s = normalizeArabicSearch(raw).trim();
    if (s.startsWith('سوره ')) s = s.substring(5).trim();
    if (s.startsWith('سورة ')) s = s.substring(5).trim();
    return s;
  }

  Future<int?> _resolveSurahId(String surahName) async {
    if (_surahIdsByName == null) {
      final surahs = await ref.read(quranRepositoryProvider).allSurahs();
      final map = <String, int>{};
      for (final s in surahs) {
        map[_normalizeSurahKey(s.nameAr)] = s.id;
      }
      _surahIdsByName = map;
    }
    return _surahIdsByName![_normalizeSurahKey(surahName)];
  }

  Future<void> _togglePlayExample(TajweedExample ex) async {
    final key = '${ex.surah}:${ex.ayah}:${ex.highlightedWord}';
    if (_playingExampleKey == key) {
      await _examplePlayer?.stop();
      if (mounted) setState(() => _playingExampleKey = null);
      return;
    }

    setState(() {
      _loadingExampleKey = key;
      _playingExampleKey = null;
    });

    try {
      final surahId = await _resolveSurahId(ex.surah);
      if (surahId == null) {
        throw StateError('تعذّر تحديد رقم السورة');
      }
      final preferredId = ref.read(audioPrefsProvider).reciterId;
      final reciter = reciterById(preferredId);
      final effectiveId = reciter.mode == ReciterAudioMode.perAyah
          ? preferredId
          : 'ghamadi';
      final url = ayahAudioUrl(effectiveId, surahId, ex.ayah);

      _examplePlayer ??= AudioPlayer()
        ..playerStateStream.listen((state) {
          if (state.processingState == ProcessingState.completed && mounted) {
            setState(() {
              _playingExampleKey = null;
              _loadingExampleKey = null;
            });
          }
        });
      await _examplePlayer!.stop();
      await _examplePlayer!.setUrl(url);
      if (!mounted) return;
      setState(() {
        _loadingExampleKey = null;
        _playingExampleKey = key;
      });
      await _examplePlayer!.play();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingExampleKey = null;
        _playingExampleKey = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تعذّر تشغيل صوت المثال — تحقّق من الاتصال بالإنترنت'),
        ),
      );
    }
  }

  Color _hexToColor(String hex) => tajweedHexToColor(hex);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: GradientAppBar(
        title: 'أحكام ودليل التجويد',
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), Color(0xFF0B1915)]
            : const [Color(0xFF1B6E53), Color(0xFF114B3A)],
        actions: [
          IconButton(
            tooltip: 'مسارات التعلم اليومية',
            icon: const Icon(Icons.school_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LearningTracksScreen()),
            ),
          ),
          IconButton(
            tooltip: 'دليل ألوان التجويد',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () => TajweedColorLegendSheet.show(context),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          indicatorColor: AppColors.gold,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
          tabs: const [
            Tab(text: 'أحكام التجويد'),
            Tab(text: 'علامات الوقف'),
            Tab(text: 'تدرّب'),
          ],
        ),
      ),
      body: IslamicPatternBackground(
        child: TabBarView(
          controller: _tabController,
          children: [
            // 1. قائمة أحكام التجويد الموضحة + بطاقة فتح المصحف بالتجويد
            _buildRulesTab(context, isDark),

            // 2. علامات الوقف والضبط
            _buildStopMarksTab(context, isDark),

            // 3. وضع تدرّب على قواعد التجويد
            const _TajweedPracticeTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildRulesTab(BuildContext context, bool isDark) {
    final filteredRules = TajweedData.allRules.where((r) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return r.title.toLowerCase().contains(q) ||
          r.category.toLowerCase().contains(q) ||
          r.letters.toLowerCase().contains(q) ||
          r.definition.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        // بطاقة اختصار بارزة لفتح القراءة بأحكام التجويد الملوّنة مباشرة
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: _OpenTajweedMushafBanner(
            onOpenFullMushaf: () {
              ref
                  .read(mushafFontEditionProvider.notifier)
                  .set(MushafFontEdition.v4Tajweed);
              final lastPage = ref.read(userPrefsProvider).lastReadPage;
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MushafScreen(initialPage: lastPage),
                ),
              );
            },
          ),
        ),
        // شريط البحث
        SoftSearchField(
          controller: _searchCtrl,
          hint: 'ابحث عن حكم، حرف، أو قاعدة تجويدية…',
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          onChanged: (val) => setState(() => _searchQuery = val.trim()),
        ),

        // قائمة الأحكام
        Expanded(
          child: filteredRules.isEmpty
              ? const EmptyState(
                  icon: Icons.search_off_outlined,
                  message: 'لا توجد نتائج مطابقة لبحثك',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filteredRules.length,
                  itemBuilder: (ctx, index) {
                    final rule = filteredRules[index];
                    return _buildRuleCard(context, rule, isDark);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildRuleCard(BuildContext context, TajweedRule rule, bool isDark) {
    final ruleColor = _hexToColor(rule.colorHex);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: ruleColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: ruleColor.withValues(alpha: 0.4),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
            title: Text(
              rule.title,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              rule.category,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft,
              ),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(height: 1),
                    const SizedBox(height: 12),

                    // التعريف
                    _buildSectionBox(
                      title: 'التعريف والحكم:',
                      content: rule.definition,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 10),

                    // الحروف
                    _buildSectionBox(
                      title: 'الحروف والضابط:',
                      content: rule.letters,
                      isDark: isDark,
                      highlightColor: ruleColor.withValues(alpha: 0.12),
                    ),
                    const SizedBox(height: 10),

                    // الشرح والتوضيح
                    _buildSectionBox(
                      title: 'الشرح والتطبيق:',
                      content: rule.explanation,
                      isDark: isDark,
                    ),

                    // الشاهد الشعري إن وجد
                    if (rule.poetryProof != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.format_quote,
                                  size: 16,
                                  color: AppColors.goldDeep,
                                ),
                                SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'الشاهد من المتن (تحفة الأطفال / الجزرية):',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.goldDeep,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              rule.poetryProof!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                height: 1.6,
                                fontFamily: 'Amiri',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // الأمثلة القرآنية التطبيقية
                    const SizedBox(height: 14),
                    const Text(
                      'أمثلة قرآنية تطبيقية:',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  const SizedBox(height: 8),

                  for (final ex in rule.examples) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.black.withValues(alpha: 0.02),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? AppColors.lineDark : AppColors.line,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.gold.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'سورة ${ex.surah}: ${ex.ayah}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  'الشاهد: ${ex.highlightedWord}',
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: ruleColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Builder(
                                builder: (_) {
                                  final exKey =
                                      '${ex.surah}:${ex.ayah}:${ex.highlightedWord}';
                                  final isLoading =
                                      _loadingExampleKey == exKey;
                                  final isPlaying =
                                      _playingExampleKey == exKey;
                                  return SizedBox(
                                    width: 30,
                                    height: 30,
                                    child: IconButton(
                                      padding: EdgeInsets.zero,
                                      visualDensity: VisualDensity.compact,
                                      tooltip: isPlaying
                                          ? 'إيقاف الصوت'
                                          : 'استماع للمثال',
                                      style: IconButton.styleFrom(
                                        backgroundColor: ruleColor.withValues(
                                          alpha: isPlaying ? 0.22 : 0.12,
                                        ),
                                      ),
                                      onPressed: isLoading
                                          ? null
                                          : () => _togglePlayExample(ex),
                                      icon: isLoading
                                          ? SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: ruleColor,
                                              ),
                                            )
                                          : Icon(
                                              isPlaying
                                                  ? Icons.stop_rounded
                                                  : Icons.volume_up_rounded,
                                              size: 16,
                                              color: ruleColor,
                                            ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '«${ex.versePart}»',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontFamily: 'Amiri',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ex.note,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionBox({
    required String title,
    required String content,
    required bool isDark,
    Color? highlightColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color:
            highlightColor ??
            (isDark
                ? Colors.white.withValues(alpha: 0.03)
                : Colors.black.withValues(alpha: 0.02)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            content,
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.87)
                  : Colors.black.withValues(alpha: 0.87),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStopMarksTab(BuildContext context, bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: TajweedData.stopMarks.length,
      itemBuilder: (ctx, index) {
        final mark = TajweedData.stopMarks[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          mark.symbol,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Amiri',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mark.name,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            mark.rule,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.goldDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                Text(
                  mark.meaning,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white70 : Colors.black87,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.black.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'مثال: ',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          mark.example,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontFamily: 'Amiri',
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// سؤال تدرّب واحد — مثال قرآني من [TajweedData] نفسه، بلا بيانات مؤلَّفة.
class _PracticeQuestion {
  const _PracticeQuestion({
    required this.rule,
    required this.example,
    required this.options,
  });

  final TajweedRule rule;
  final TajweedExample example;
  final List<String> options;

  String get correctTitle => rule.title;
}

/// تبويب «تدرّب»: ٨ أسئلة قصيرة على الأقل من أمثلة قواعد التجويد الموجودة
/// داخل التطبيق، مع تصحيح فوري وشرح وإعادة. لا يخزّن نتيجة ولا يضيف بيانات.
class _TajweedPracticeTab extends StatefulWidget {
  const _TajweedPracticeTab();

  @override
  State<_TajweedPracticeTab> createState() => _TajweedPracticeTabState();
}

class _TajweedPracticeTabState extends State<_TajweedPracticeTab> {
  late List<_PracticeQuestion> _questions;
  int _index = 0;
  int _score = 0;
  String? _selected;
  bool _answered = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _questions = _buildQuestions();
  }

  List<_PracticeQuestion> _buildQuestions() {
    final rules = TajweedData.allRules
        .where((r) => r.examples.isNotEmpty)
        .toList();
    if (rules.isEmpty) return const [];

    final questions = <_PracticeQuestion>[];
    // سؤال واحد من كل قاعدة أولاً — تنوّع مضمون على ٣ قواعد على الأقل.
    for (final rule in rules) {
      if (questions.length >= 8) break;
      questions.add(
        _makeQuestion(rule, rule.examples.first, questions.length, rules),
      );
    }
    // أمثلة إضافية من القواعد نفسها لإطالة التدرّب.
    for (final rule in rules) {
      for (final example in rule.examples.skip(1)) {
        if (questions.length >= 8) break;
        questions.add(_makeQuestion(rule, example, questions.length, rules));
      }
      if (questions.length >= 8) break;
    }
    return questions;
  }

  _PracticeQuestion _makeQuestion(
    TajweedRule rule,
    TajweedExample example,
    int seed,
    List<TajweedRule> rules,
  ) {
    final distractors = rules
        .where((r) => r.title != rule.title)
        .map((r) => r.title)
        .toList();
    final options = <String>[rule.title];
    for (var i = 0; i < distractors.length && options.length < 4; i++) {
      final candidate = distractors[(seed * 3 + i) % distractors.length];
      if (!options.contains(candidate)) options.add(candidate);
    }
    final shift = options.isEmpty ? 0 : seed % options.length;
    final ordered = [...options.sublist(shift), ...options.sublist(0, shift)];
    return _PracticeQuestion(rule: rule, example: example, options: ordered);
  }

  void _answer(String option) {
    if (_answered) return;
    setState(() {
      _selected = option;
      _answered = true;
      if (option == _questions[_index].correctTitle) _score++;
    });
  }

  void _next() {
    if (_index + 1 >= _questions.length) {
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _selected = null;
      _answered = false;
    });
  }

  void _restart() {
    setState(() {
      _index = 0;
      _score = 0;
      _selected = null;
      _answered = false;
      _finished = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    if (_questions.isEmpty) {
      return const EmptyState(
        icon: Icons.school_outlined,
        message: 'لا توجد أمثلة كافية للتدرّب بعد',
      );
    }

    if (_finished) {
      final pct = (_score * 100 / _questions.length).round();
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AppCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '$_score/${_questions.length}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: AppColors.goldDeep,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  pct >= 80
                      ? 'ما شاء الله — إتقان واضح'
                      : pct >= 50
                      ? 'جيد — راجع القواعد وأعد المحاولة'
                      : 'لا بأس — التدرّب يصنع الإتقان',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'أجبت إجابة صحيحة على $_score من ${_questions.length} سؤالاً. '
                  'كل الأمثلة مأخوذة من قواعد التجويد المضمّنة في التطبيق.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: onSurface.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _restart,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('أعد التدرّب'),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final question = _questions[_index];
    final correct = question.correctTitle;
    final isCorrect = _selected == correct;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Row(
          children: [
            Text(
              'سؤال ${_index + 1} من ${_questions.length}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.tealDeep.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'النقاط: $_score',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.tealDeep,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (_index + 1) / _questions.length,
            minHeight: 5,
            backgroundColor: AppColors.gold.withValues(alpha: 0.15),
            valueColor: const AlwaysStoppedAnimation(AppColors.tealDeep),
          ),
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    question.rule.category,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldDeep,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'حدّد الحكم في الكلمة المميّزة:',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : const Color(0xFFFCF8EE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? AppColors.lineDark : AppColors.line,
                  ),
                ),
                child: _highlightedVerse(question.example),
              ),
              const SizedBox(height: 16),
              for (final option in question.options) ...[
                _PracticeOptionButton(
                  label: option,
                  state: !_answered
                      ? _OptionState.idle
                      : option == correct
                      ? _OptionState.correct
                      : option == _selected
                      ? _OptionState.wrong
                      : _OptionState.dimmed,
                  onTap: _answered ? null : () => _answer(option),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        if (_answered) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (isCorrect ? AppColors.tealDeep : const Color(0xFFB3261E))
                  .withValues(alpha: isDark ? 0.14 : 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color:
                    (isCorrect ? AppColors.tealDeep : const Color(0xFFB3261E))
                        .withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isCorrect
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      size: 18,
                      color: isCorrect
                          ? AppColors.tealDeep
                          : const Color(0xFFB3261E),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        isCorrect
                            ? 'إجابة صحيحة — $correct'
                            : 'الإجابة الصحيحة: $correct',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: isCorrect
                              ? AppColors.tealDeep
                              : const Color(0xFFB3261E),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  question.rule.definition,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.65,
                    color: onSurface.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${question.example.note} — ${question.rule.letters}',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.6,
                    color: onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _next,
              icon: Icon(
                _index + 1 >= _questions.length
                    ? Icons.flag_rounded
                    : Icons.arrow_back_rounded,
                size: 18,
              ),
              label: Text(
                _index + 1 >= _questions.length
                    ? 'عرض النتيجة'
                    : 'السؤال التالي',
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'التدرّب على أمثلة القواعد المضمّنة — للتذكير والمراجعة، وليس بديلاً '
          'عن التلقّي من شيخ مجيد.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10.5,
            height: 1.5,
            color: onSurface.withValues(alpha: 0.45),
          ),
        ),
      ],
    );
  }

  Widget _highlightedVerse(TajweedExample example) {
    final text = example.versePart;
    final word = example.highlightedWord;
    final index = text.indexOf(word);
    const baseStyle = TextStyle(
      fontFamily: 'AmiriQuran',
      fontSize: 23,
      height: 1.9,
    );
    if (index < 0) {
      return Text(
        text,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
        style: baseStyle,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, index), style: baseStyle),
          TextSpan(
            text: word,
            style: baseStyle.copyWith(
              color: AppColors.goldDeep,
              fontWeight: FontWeight.w800,
              backgroundColor: AppColors.gold.withValues(alpha: 0.22),
            ),
          ),
          TextSpan(text: text.substring(index + word.length), style: baseStyle),
        ],
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    );
  }
}

enum _OptionState { idle, correct, wrong, dimmed }

class _PracticeOptionButton extends StatelessWidget {
  const _PracticeOptionButton({
    required this.label,
    required this.state,
    required this.onTap,
  });

  final String label;
  final _OptionState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final (border, fill, textColor, icon) = switch (state) {
      _OptionState.correct => (
        AppColors.tealDeep,
        AppColors.tealDeep.withValues(alpha: isDark ? 0.16 : 0.1),
        AppColors.tealDeep,
        Icons.check_circle_rounded,
      ),
      _OptionState.wrong => (
        const Color(0xFFB3261E),
        const Color(0xFFB3261E).withValues(alpha: isDark ? 0.16 : 0.08),
        const Color(0xFFB3261E),
        Icons.cancel_rounded,
      ),
      _OptionState.dimmed => (
        isDark ? AppColors.lineDark : AppColors.line,
        Colors.transparent,
        onSurface.withValues(alpha: 0.45),
        null,
      ),
      _OptionState.idle => (
        isDark ? AppColors.lineDark : AppColors.line,
        isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
        onSurface.withValues(alpha: 0.85),
        null,
      ),
    };

    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        state == _OptionState.correct ||
                            state == _OptionState.wrong
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              if (icon != null) Icon(icon, size: 18, color: textColor),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenTajweedMushafBanner extends StatelessWidget {
  const _OpenTajweedMushafBanner({
    required this.onOpenFullMushaf,
  });

  final VoidCallback onOpenFullMushaf;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: isDark
              ? const [Color(0xFF132E27), Color(0xFF0E221D)]
              : const [Color(0xFF135B4C), Color(0xFF0B3D32)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.palette_rounded,
                  color: AppColors.goldSoft,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'قراءة القرآن بأحكام التجويد الملوّنة',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'افتح المصحف الشريف كاملاً مع تلوين أحكام التجويد مباشرة',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: onOpenFullMushaf,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: const Color(0xFF14241E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.menu_book_rounded, size: 16),
            label: const Text(
              'فتح المصحف بالتجويد',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/hadith/hadith_providers.dart';
import '../../core/data/hadith/hadith_repository.dart' show HadithSearchResult;
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/quran_repository.dart' show AyahSearchResult;
import '../../core/data/user/search_history_prefs.dart';
import '../../core/text/arabic_normalizer.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/widgets/search_highlight_text.dart';
import '../../core/widgets/search_history_chips.dart';
import '../azkar/azkar_full_repository.dart';
import '../azkar/azkar_library_category_screen.dart';
import '../hadith/hadith_detail_screen.dart';
import '../mushaf/mushaf_settings.dart' show mushafJumpRequestProvider;
import '../shell/root_shell.dart';

import '../../core/data/quran/quran_topics_data.dart';

/// نتيجة أذكار واحدة مطابقة للبحث — الفئة الأصلية (للتنقّل) + الذكر نفسه
/// (للعرض).
class _AzkarSearchHit {
  const _AzkarSearchHit({required this.category, required this.item});
  final AzkarLibraryCategory category;
  final AzkarLibraryItem item;
}

/// أقصى عدد نتائج معروضة لكل قسم — بحث سريع لمعاينة، لا استبدال لشاشات
/// البحث المخصَّصة الكاملة بكل ميزة (`MushafSearchScreen`/
/// `HadithSearchScreen`) لو المستخدم يحتاج نتائج أكتر.
const int _kMaxResultsPerSection = 4;

/// البحث الشامل المخصّص للمواضيع (مع عرض نتائج الأذكار والآيات بصورة مدمجة
/// ومرتّبة بدون إطالة أو تشتيت).
class UnifiedSearchScreen extends ConsumerStatefulWidget {
  const UnifiedSearchScreen({super.key});

  @override
  ConsumerState<UnifiedSearchScreen> createState() =>
      _UnifiedSearchScreenState();
}

enum _SearchScopeTab { topics, all, quran, hadith, azkar }

class _UnifiedSearchScreenState extends ConsumerState<UnifiedSearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  _SearchScopeTab _currentScope = _SearchScopeTab.all;

  List<QuranTopic> _matchedTopics = [];
  List<AyahSearchResult> _ayahResults = [];
  List<HadithSearchResult> _hadithResults = [];
  List<_AzkarSearchHit> _azkarResults = [];
  bool _isSearching = false;
  int _searchToken = 0;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 2) {
      setState(() {
        _query = value;
        _matchedTopics = [];
        _ayahResults = [];
        _hadithResults = [];
        _azkarResults = [];
        _isSearching = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _query = value;
      _isSearching = true;
      _error = null;
    });
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _runSearch(value.trim(), saveToHistory: false),
    );
  }

  Future<void> _runSearch(String query, {bool saveToHistory = false}) async {
    final token = ++_searchToken;
    final trimmed = query.trim();
    if (mounted) {
      setState(() {
        _query = query;
        _isSearching = trimmed.length >= 2;
        _error = null;
      });
    }
    if (trimmed.length < 2) return;
    if (saveToHistory) {
      ref
          .read(searchHistoryProvider(SearchScope.unified).notifier)
          .addQuery(trimmed);
    }
    try {
      final quranRepo = ref.read(quranRepositoryProvider);
      final hadithRepo = ref.read(hadithRepositoryProvider);

      final topics = searchQuranTopics(trimmed);

      final results = await Future.wait([
        quranRepo.search(trimmed, limit: _kMaxResultsPerSection),
        hadithRepo.search(trimmed, limit: _kMaxResultsPerSection),
      ]);

      final azkarCategories = await ref
          .read(azkarLibraryProvider.future)
          .catchError((_) => <AzkarLibraryCategory>[]);

      // نتيجة بحث سباق (المستخدم كتب أسرع من رجوع الاستعلام) — تُهمَل، لا
      // تستبدل نتائج بحث أحدث بأخرى وصلت متأخرة.
      if (!mounted || token != _searchToken) return;

      final normalizedQuery = normalizeArabicSearch(trimmed);
      final azkarHits = <_AzkarSearchHit>[];
      if (normalizedQuery.isNotEmpty) {
        outer:
        for (final category in azkarCategories) {
          for (final item in category.items) {
            if (normalizeArabicSearch(item.text).contains(normalizedQuery)) {
              azkarHits.add(_AzkarSearchHit(category: category, item: item));
              if (azkarHits.length >= _kMaxResultsPerSection) break outer;
            }
          }
        }
      }

      setState(() {
        _matchedTopics = topics;
        _ayahResults = results[0] as List<AyahSearchResult>;
        _hadithResults = results[1] as List<HadithSearchResult>;
        _azkarResults = azkarHits;
        _isSearching = false;
        _error = null;
      });
    } catch (e) {
      debugPrint('Unified search failed: $e');
      if (!mounted || token != _searchToken) return;
      setState(() {
        _isSearching = false;
        _error = 'تعذّر إكمال البحث — تحقّق من الاتصال وحاول مجدداً';
      });
    }
  }

  void _saveCurrentQuery() {
    final trimmed = _query.trim();
    if (trimmed.length >= 2) {
      ref
          .read(searchHistoryProvider(SearchScope.unified).notifier)
          .addQuery(trimmed);
    }
  }

  void _openAyah(AyahSearchResult r) {
    _saveCurrentQuery();
    ref
        .read(mushafJumpRequestProvider.notifier)
        .request(page: r.ayah.page, ayahId: r.ayah.id);
    ref.read(rootTabIndexProvider.notifier).select(1);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _selectTopic(QuranTopic topic) {
    _saveCurrentQuery();
    _controller.text = topic.title;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: _controller.text.length),
    );
    _runSearch(topic.title, saveToHistory: true);
  }

  Widget _buildScopeChip(_SearchScopeTab tab, String label) {
    final isSelected = _currentScope == tab;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return GestureDetector(
      onTap: () => setState(() => _currentScope = tab),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: isSelected
                ? accent
                : (isDark ? AppColors.lineDark : AppColors.line),
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: isSelected
                ? Theme.of(context).colorScheme.onPrimary
                : onSurface.withValues(alpha: 0.72),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // يضمن تحميل مكتبة الأذكار قبل أول بحث فعلي (عادة جاهزة سلفاً —
    // الشاشة الرئيسية تراقبها أصلاً بمكان آخر بالتطبيق).
    ref.watch(azkarLibraryProvider);
    final hasQuery = _query.trim().length >= 2;

    final showTopics =
        (_currentScope == _SearchScopeTab.topics ||
            _currentScope == _SearchScopeTab.all) &&
        _matchedTopics.isNotEmpty;
    final showAyahs =
        (_currentScope == _SearchScopeTab.quran ||
            _currentScope == _SearchScopeTab.all ||
            (_currentScope == _SearchScopeTab.topics &&
                _matchedTopics.isEmpty)) &&
        _ayahResults.isNotEmpty;
    final showHadith =
        (_currentScope == _SearchScopeTab.hadith ||
            _currentScope == _SearchScopeTab.all) &&
        _hadithResults.isNotEmpty;
    // عند البحث عن ذكر في المواضيع أو في تبويب الأذكار يظهر بشكل مناسب
    final showAzkar =
        (_currentScope == _SearchScopeTab.azkar ||
            _currentScope == _SearchScopeTab.all ||
            _currentScope == _SearchScopeTab.topics) &&
        _azkarResults.isNotEmpty;

    final totalVisible =
        (showTopics ? _matchedTopics.length : 0) +
        (showAyahs ? _ayahResults.length : 0) +
        (showHadith ? _hadithResults.length : 0) +
        (showAzkar ? _azkarResults.length : 0);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Container(
          height: 42,
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : AppColors.paper,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.green, width: 1.4),
            boxShadow: const [
              BoxShadow(
                color: Color(0x10135B4C),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              const Icon(
                Icons.search_rounded,
                size: 18,
                color: AppColors.green,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'ابحث في القرآن، الحديث، أو الأذكار…',
                    hintStyle: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkFaint,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  ),
                  onChanged: _onQueryChanged,
                  onSubmitted: (val) =>
                      _runSearch(val.trim(), saveToHistory: true),
                ),
              ),
              if (_controller.text.isNotEmpty)
                Tooltip(
                  message: 'مسح نص البحث',
                  child: GestureDetector(
                    onTap: () {
                      _controller.clear();
                      _onQueryChanged('');
                    },
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white12 : const Color(0xFFEFE9DB),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.close_rounded,
                        size: 13,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(38),
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildScopeChip(_SearchScopeTab.all, 'الكل'),
                const SizedBox(width: 6),
                _buildScopeChip(_SearchScopeTab.quran, 'الآيات'),
                const SizedBox(width: 6),
                _buildScopeChip(_SearchScopeTab.hadith, 'الحديث'),
                const SizedBox(width: 6),
                _buildScopeChip(_SearchScopeTab.azkar, 'الأذكار'),
                const SizedBox(width: 6),
                _buildScopeChip(_SearchScopeTab.topics, 'المواضيع'),
              ],
            ),
          ),
        ),
      ),
      body: IslamicPatternBackground(
        child: !hasQuery
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SearchHistoryChips(
                  scope: SearchScope.unified,
                  onSelect: (q) {
                    _controller.text = q;
                    _runSearch(q, saveToHistory: true);
                  },
                ),
                const SizedBox(height: 32),
                const EmptyState(
                  icon: Icons.search_outlined,
                  message:
                      'ابحث في آيات القرآن الكريم، الحديث النبوي، والأذكار',
                  subtitle: 'اكتب كلمة أو عبارة للبحث الفوري الموحّد في جميع المصادر',
                ),
              ],
            )
          : _isSearching
          ? const LoadingState(label: 'جارٍ البحث في المصادر…')
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 48,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.35),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () => _runSearch(_query.trim()),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            )
          : totalVisible == 0
          ? const EmptyState(
              icon: Icons.search_off_outlined,
              message: 'لا توجد نتائج مطابقة لبحثك في هذا القسم',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, right: 2),
                  child: Row(
                    children: [
                      Text(
                        'وجدت ${toArabicDigits(totalVisible)} نتيجة',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green,
                        ),
                      ),
                    ],
                  ),
                ),
                if (showTopics)
                  _ResultSection(
                    title: 'مواضيع قرآنية مطابقة',
                    icon: Icons.auto_awesome_outlined,
                    children: [
                      for (final topic in _matchedTopics)
                        ListTile(
                          dense: true,
                          leading: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: AppColors.goldDeep.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.bookmark_outline_rounded,
                              size: 18,
                              color: AppColors.goldDeep,
                            ),
                          ),
                          title: Text(
                            topic.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: Text(
                            topic.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                          onTap: () => _selectTopic(topic),
                        ),
                    ],
                  ),
                if (showAyahs)
                  _ResultSection(
                    title: 'القرآن الكريم',
                    icon: Icons.menu_book_outlined,
                    children: [
                      for (final r in _ayahResults)
                        _AyahResultTile(
                          result: r,
                          query: _query,
                          onTap: () => _openAyah(r),
                        ),
                    ],
                  ),
                if (showHadith)
                  _ResultSection(
                    title: 'الحديث الشريف',
                    icon: Icons.auto_stories_outlined,
                    children: [
                      for (final r in _hadithResults)
                        _HadithResultTile(
                          result: r,
                          query: _query,
                          onTap: () {
                            _saveCurrentQuery();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => HadithDetailScreen(
                                  bookId: r.hadith.bookId,
                                  hadithId: r.hadith.id,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                if (showAzkar)
                  _ResultSection(
                    title: 'الأذكار',
                    icon: Icons.brightness_2_outlined,
                    children: [
                      for (final hit in _azkarResults)
                        _AzkarResultTile(
                          hit: hit,
                          query: _query,
                          onTap: () {
                            _saveCurrentQuery();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => AzkarLibraryCategoryScreen(
                                  category: hit.category,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
              ],
            ),
      ),
    );
  }
}

class _ResultSection extends StatelessWidget {
  const _ResultSection({
    required this.title,
    required this.icon,
    required this.children,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8, right: 2),
            child: Row(
              children: [
                Icon(icon, size: 16, color: onSurface.withValues(alpha: 0.6)),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة نتيجة آية قرآنية فاخرة مع تظليل كلمات البحث
class _AyahResultTile extends StatelessWidget {
  const _AyahResultTile({
    required this.result,
    required this.query,
    required this.onTap,
  });
  final AyahSearchResult result;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SearchHighlightText(
              text: stripQuranicMarksForDisplay(result.ayah.textUthmani),
              query: query,
              maxLines: 4,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 17,
                height: 1.85,
                color: onSurface,
              ),
              highlightColor: AppColors.goldDeep,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldDeep.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.goldDeep.withValues(alpha: 0.25),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${result.surahNameAr} · آية ${toArabicDigits(result.ayah.ayah)}',
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldDeep,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  'صفحة ${result.ayah.page}',
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.55),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: onSurface.withValues(alpha: 0.4),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة نتيجة حديث نبوي شريف فاخرة مع تظليل المتن واسم الكتاب
class _HadithResultTile extends StatelessWidget {
  const _HadithResultTile({
    required this.result,
    required this.query,
    required this.onTap,
  });
  final HadithSearchResult result;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                    color: AppColors.tealDeep.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.tealDeep.withValues(alpha: 0.3),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_stories_rounded,
                        size: 12,
                        color: AppColors.tealDeep,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        result.bookNameAr,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.tealDeep,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: onSurface.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'حديث #${result.hadith.hadithNumber}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: onSurface.withValues(alpha: 0.4),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SearchHighlightText(
              text: result.hadith.content,
              query: query,
              maxLines: 3,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: onSurface.withValues(alpha: 0.88),
              ),
              highlightColor: AppColors.tealDeep,
            ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة نتيجة ذكر مع تظليل الكلمات المطابقة
class _AzkarResultTile extends StatelessWidget {
  const _AzkarResultTile({
    required this.hit,
    required this.query,
    required this.onTap,
  });
  final _AzkarSearchHit hit;
  final String query;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                    color: const Color(0xFFD97706).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    hit.category.title,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFD97706),
                    ),
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: onSurface.withValues(alpha: 0.4),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SearchHighlightText(
              text: hit.item.text,
              query: query,
              maxLines: 2,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.55,
                color: onSurface.withValues(alpha: 0.88),
              ),
              highlightColor: const Color(0xFFD97706),
            ),
          ],
        ),
      ),
    );
  }
}

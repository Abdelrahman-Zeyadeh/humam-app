import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/quran_repository.dart';
import '../../core/text/arabic_normalizer.dart'
    show stripQuranicMarksForDisplay, normalizeArabicSearch, sanitizeSurahNameForDisplay;
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../mushaf/mushaf_settings.dart' show mushafJumpRequestProvider;
import '../shell/root_shell.dart' show rootTabIndexProvider;

/// شاشة متشابهات القرآن الكريم — أداة لمساعدة الحفّاظ على ضبط وتثبيت المتشابهات اللفظية
/// تتيح تصفح السور التي تحتوي على آيات متشابهة، عرض تفاصيل التشابه، والقفز المباشر للمصحف.
class MutashabihatScreen extends ConsumerStatefulWidget {
  final int? initialSurahId;

  const MutashabihatScreen({super.key, this.initialSurahId});

  @override
  ConsumerState<MutashabihatScreen> createState() => _MutashabihatScreenState();
}

class _MutashabihatScreenState extends ConsumerState<MutashabihatScreen> {
  int? _selectedSurahId;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchFilter = '';
  // بحث بكل القرآن بلا تحديد سورة
  bool _searchAllQuran = false;

  @override
  void initState() {
    super.initState();
    _selectedSurahId = widget.initialSurahId;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// شيت اختيار السورة القابل للبحث بالاسم — نفس نمط `_showReciterPicker`
  /// بـ`quran_audio_bar.dart`.
  void _showSurahPicker(BuildContext context, List<Surah> surahs) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (sheetContext) {
        final onSurface = Theme.of(sheetContext).colorScheme.onSurface;
        var query = '';
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.8,
            child: StatefulBuilder(
              builder: (sheetContext, setSheetState) {
                final filtered = query.trim().isEmpty
                    ? surahs
                    : surahs
                          .where((s) => s.nameAr.contains(query.trim()))
                          .toList();
                return Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: onSurface.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'اختر السورة',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: TextField(
                        onChanged: (v) => setSheetState(() => query = v),
                        decoration: InputDecoration(
                          hintText: 'ابحث باسم السورة...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                'لا توجد سورة بهذا الاسم',
                                style: TextStyle(
                                  color: onSurface.withValues(alpha: 0.5),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                              itemCount: filtered.length,
                              itemBuilder: (context, i) {
                                final s = filtered[i];
                                final selected = s.id == _selectedSurahId;
                                return ListTile(
                                  selected: selected,
                                  selectedTileColor: AppColors.teal.withValues(
                                    alpha: 0.1,
                                  ),
                                  leading: CircleAvatar(
                                    radius: 16,
                                    backgroundColor: AppColors.teal.withValues(
                                      alpha: 0.15,
                                    ),
                                    child: Text(
                                      '${s.id}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.teal,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    s.nameAr,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  trailing: selected
                                      ? const Icon(
                                          Icons.check_rounded,
                                          color: AppColors.teal,
                                        )
                                      : null,
                                  onTap: () {
                                    setState(() => _selectedSurahId = s.id);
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

  void _goToAyah(Ayah ayah) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    ref
        .read(mushafJumpRequestProvider.notifier)
        .request(page: ayah.page, ayahId: ayah.id);
    ref.read(rootTabIndexProvider.notifier).select(1); // تبويب المصحف
  }

  @override
  Widget build(BuildContext context) {
    final surahsAsync = ref.watch(allSurahsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: const GradientAppBar(
          title: 'متشابهات القرآن الكريم',
          centerTitle: true,
          colors: [AppColors.tealDeep, AppColors.greenDeep],
        ),
        body: IslamicPatternBackground(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        // منتقي السورة
                        Expanded(
                          child: surahsAsync.when(
                            data: (surahs) {
                              Surah? selected;
                              for (final s in surahs) {
                                if (s.id == _selectedSurahId) {
                                  selected = s;
                                  break;
                                }
                              }
                              return _SurahPickerField(
                                surah: selected,
                                enabled: !_searchAllQuran,
                                isDark: isDark,
                                onTap: () => _showSurahPicker(context, surahs),
                                onClear: _selectedSurahId != null
                                    ? () => setState(
                                        () => _selectedSurahId = null,
                                      )
                                    : null,
                              );
                            },
                            loading: () => _SurahPickerField(
                              surah: null,
                              enabled: false,
                              isLoading: true,
                              isDark: isDark,
                            ),
                            error: (_, _) => _SurahPickerField(
                              surah: null,
                              enabled: false,
                              hasError: true,
                              isDark: isDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // زر تفعيل البحث بكل القرآن
                        InkWell(
                          onTap: () => setState(
                            () => _searchAllQuran = !_searchAllQuran,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: _searchAllQuran
                                  ? AppColors.teal.withValues(
                                      alpha: isDark ? 0.25 : 0.12,
                                    )
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.04)
                                        : const Color(0xFFF7F3EA)),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _searchAllQuran
                                    ? AppColors.teal
                                    : (isDark
                                          ? AppColors.lineDark
                                          : AppColors.line),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.travel_explore_rounded,
                                  size: 16,
                                  color: _searchAllQuran
                                      ? AppColors.teal
                                      : onSurface.withValues(alpha: 0.5),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'كل القرآن',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: _searchAllQuran
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: _searchAllQuran
                                        ? AppColors.teal
                                        : onSurface.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // حقل البحث المدمج والمنظّم
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (val) =>
                          setState(() => _searchFilter = val.trim()),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: onSurface.withValues(alpha: 0.9),
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: (_searchAllQuran || _selectedSurahId == null)
                            ? 'ابحث عن آية أو مقطع بمتشابهات القرآن...'
                            : 'ابحث في كلمات المتشابهات بالسورة...',
                        hintStyle: TextStyle(
                          fontSize: 11.5,
                          color: onSurface.withValues(alpha: 0.42),
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: onSurface.withValues(alpha: 0.45),
                        ),
                        suffixIcon: _searchFilter.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchFilter = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : const Color(0xFFF7F3EA),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: isDark ? AppColors.lineDark : AppColors.line,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: AppColors.teal.withValues(alpha: 0.55),
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _searchAllQuran
                  ? _AllQuranMutashabihatList(
                      filterQuery: _searchFilter,
                      onGoToAyah: _goToAyah,
                      onPickSuggestion: (phrase) {
                        _searchCtrl.text = phrase;
                        setState(() => _searchFilter = phrase);
                      },
                    )
                  : _selectedSurahId != null
                  ? _SurahMutashabihatList(
                      surahId: _selectedSurahId!,
                      filterQuery: _searchFilter,
                      onGoToAyah: _goToAyah,
                    )
                  : (_searchFilter.isNotEmpty
                        ? _AllQuranMutashabihatList(
                            filterQuery: _searchFilter,
                            onGoToAyah: _goToAyah,
                            onPickSuggestion: (phrase) {
                              _searchCtrl.text = phrase;
                              setState(() => _searchFilter = phrase);
                            },
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.compare_arrows_rounded,
                                    size: 46,
                                    color: AppColors.teal.withValues(alpha: 0.7),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'اختر سورة من الأعلى أو ابحث عن كلمة',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'لاستعراض الآيات المتشابهة في القرآن الكريم مباشرة.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  _SuggestedMutashabihatChips(
                                    onPick: (phrase) {
                                      _searchCtrl.text = phrase;
                                      setState(() {
                                        _searchAllQuran = true;
                                        _searchFilter = phrase;
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                          )),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _SurahPickerField extends StatelessWidget {
  const _SurahPickerField({
    required this.surah,
    required this.enabled,
    required this.isDark,
    this.onTap,
    this.onClear,
    this.isLoading = false,
    this.hasError = false,
  });

  final Surah? surah;
  final bool enabled;
  final bool isDark;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final bool isLoading;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = enabled ? AppColors.teal : onSurface.withValues(alpha: 0.35);
    final title = isLoading
        ? 'جارٍ تحميل السور...'
        : hasError
        ? 'تعذّر تحميل السور'
        : surah == null
        ? 'اختر سورة أو ابحث بالأسفل...'
        : '${surah!.id}. ${surah!.nameAr}';

    return Opacity(
      opacity: enabled ? 1 : 0.72,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 11, 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF7F3EA),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? AppColors.lineDark : AppColors.line,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.18 : 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.auto_stories_rounded,
                    size: 18,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        surah != null ? 'السورة المختارة' : 'تصفح حسب السورة',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: onSurface.withValues(alpha: 0.45),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: onSurface.withValues(alpha: 0.88),
                        ),
                      ),
                    ],
                  ),
                ),
                if (surah != null && onClear != null)
                  InkWell(
                    onTap: onClear,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  )
                else
                  Icon(
                    enabled
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.lock_outline_rounded,
                    size: 19,
                    color: onSurface.withValues(alpha: 0.35),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SurahMutashabihatList extends ConsumerWidget {
  final int surahId;
  final String filterQuery;
  final void Function(Ayah ayah) onGoToAyah;

  const _SurahMutashabihatList({
    required this.surahId,
    required this.filterQuery,
    required this.onGoToAyah,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(quranRepositoryProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FutureBuilder<List<Ayah>>(
      future: repo.ayahsForSurah(surahId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingState(label: 'جارٍ تحميل آيات السورة…');
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text('لا توجد بيانات لهذه السورة'));
        }

        final surahAyahs = snapshot.data!;

        return FutureBuilder<List<_AyahWithSimilar>>(
          future: _fetchMutashabihatForAyahs(repo, surahAyahs, filterQuery),
          builder: (context, simSnapshot) {
            if (simSnapshot.connectionState == ConnectionState.waiting) {
              return const LoadingState(label: 'جارٍ البحث عن المتشابهات…');
            }
            var items = simSnapshot.data ?? [];

            if (filterQuery.isNotEmpty) {
              final normQuery = normalizeArabicSearch(filterQuery);
              items = items.where((it) {
                if (it.origin.textUthmani.contains(filterQuery)) return true;
                if (normalizeArabicSearch(it.origin.textSearch).contains(normQuery)) return true;
                return false;
              }).toList();
            }

            if (items.isEmpty) {
              return _EmptyState(
                icon: Icons.check_circle_outline_rounded,
                title: filterQuery.isNotEmpty
                    ? 'لا توجد نتائج تطابق بحثك'
                    : 'لا توجد مواضع تشابه مسجلة في هذه السورة',
                subtitle: filterQuery.isNotEmpty
                    ? 'جرّب كلمة أقصر أو فعّل البحث بكل القرآن.'
                    : 'اختر سورة أخرى أو فعّل البحث بكل القرآن.',
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: items.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return _ResultsSummary(count: items.length);
                }
                final item = items[i - 1];
                return _MutashabihCard(
                  item: item,
                  filterQuery: filterQuery,
                  isDark: isDark,
                  onGoToAyah: onGoToAyah,
                );
              },
            );
          },
        );
      },
    );
  }

  Future<List<_AyahWithSimilar>> _fetchMutashabihatForAyahs(
    QuranRepository repo,
    List<Ayah> ayahs,
    String filterQuery,
  ) async {
    if (ayahs.isEmpty) return const [];
    if (filterQuery.isEmpty) {
      final byOrigin = await repo.similarAyahsMapForSurah(ayahs.first.surah);
      return [
        for (final a in ayahs)
          if ((byOrigin[a.id]?.isNotEmpty ?? false))
            _AyahWithSimilar(origin: a, similarList: byOrigin[a.id]!),
      ];
    }
    final norm = normalizeArabicSearch(filterQuery);
    final byOrigin = await repo.similarAyahsMapForSurah(ayahs.first.surah);
    final list = <_AyahWithSimilar>[];
    for (final a in ayahs) {
      final base = byOrigin[a.id] ?? const <SimilarAyahResult>[];
      if (base.isEmpty) continue;
      final matchesOrigin = normalizeArabicSearch(a.textSearch).contains(norm) ||
          a.textUthmani.contains(filterQuery);
      final filteredSimilar = matchesOrigin
          ? base
          : base
              .where(
                (r) =>
                    normalizeArabicSearch(r.ayah.textSearch).contains(norm) ||
                    r.ayah.textUthmani.contains(filterQuery),
              )
              .toList();
      if (filteredSimilar.isNotEmpty) {
        list.add(_AyahWithSimilar(origin: a, similarList: filteredSimilar));
      }
    }
    return list;
  }
}

/// نتائج البحث بكل القرآن (بلا تحديد سورة) — راجع
/// `QuranRepository.searchMutashabihatOrigins`. بخلاف [_SurahMutashabihatList]
/// (يعرض كل متشابهات سورة واحدة حتى بلا بحث)، هذه لا تُظهر شيئاً قبل كتابة
/// عبارة بحث فعلية (لا معنى لعرض كل متشابهات القرآن الـ٦٢٣٦ آية دفعة واحدة).
class _AllQuranMutashabihatList extends ConsumerWidget {
  final String filterQuery;
  final void Function(Ayah ayah) onGoToAyah;
  final ValueChanged<String> onPickSuggestion;

  const _AllQuranMutashabihatList({
    required this.filterQuery,
    required this.onGoToAyah,
    required this.onPickSuggestion,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(quranRepositoryProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (filterQuery.trim().isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _EmptyState(
                icon: Icons.travel_explore_rounded,
                title: 'ابحث في متشابهات القرآن كله',
                subtitle:
                    'اكتب كلمة أو مقطعاً من الآية، أو اختر من المقاطع الشائعة:',
              ),
              const SizedBox(height: 12),
              _SuggestedMutashabihatChips(onPick: onPickSuggestion),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<List<Ayah>>(
      future: repo.searchMutashabihatOrigins(filterQuery.trim()),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingState(label: 'جارٍ البحث في المصحف…');
        }
        final origins = snapshot.data ?? [];
        if (origins.isEmpty) {
          return const _EmptyState(
            icon: Icons.search_off_rounded,
            title: 'لا توجد نتائج تطابق بحثك',
            subtitle: 'جرّب كلمة أقصر أو صياغة مختلفة للمقطع.',
          );
        }

        return FutureBuilder<List<_AyahWithSimilar>>(
          future: Future.wait(
            origins.map((a) async {
              final similar = await repo.similarAyahsFor(a.id, filterQuery: filterQuery.trim());
              return _AyahWithSimilar(origin: a, similarList: similar);
            }),
          ),
          builder: (context, itemsSnap) {
            if (itemsSnap.connectionState == ConnectionState.waiting) {
              return const LoadingState(label: 'جارٍ تجميع المواضع المتشابهة…');
            }
            final items = itemsSnap.data ?? [];
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: items.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return _ResultsSummary(count: items.length, allQuran: true);
                }
                return _MutashabihCard(
                  item: items[i - 1],
                  filterQuery: filterQuery.trim(),
                  isDark: isDark,
                  onGoToAyah: onGoToAyah,
                );
              },
            );
          },
        );
      },
    );
  }
}

class _AyahWithSimilar {
  final Ayah origin;
  final List<SimilarAyahResult> similarList;

  _AyahWithSimilar({required this.origin, required this.similarList});
}

class _ResultsSummary extends StatelessWidget {
  const _ResultsSummary({required this.count, this.allQuran = false});

  final int count;
  final bool allQuran;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 2),
      child: Row(
        children: [
          Icon(
            Icons.compare_arrows_rounded,
            size: 16,
            color: AppColors.goldDeep.withValues(alpha: 0.8),
          ),
          const SizedBox(width: 6),
          Text(
            allQuran ? '$count نتيجة' : '$count آية أصل',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: onSurface.withValues(alpha: 0.72),
            ),
          ),
          const Spacer(),
          Text(
            'اضغط على الصفحة للانتقال',
            style: TextStyle(
              fontSize: 9,
              color: onSurface.withValues(alpha: 0.38),
            ),
          ),
        ],
      ),
    );
  }
}

const _kPopularMutashabihatQueries = [
  'فبأي آلاء',
  'واتقوا يوما',
  'ولقد آتينا',
  'ولا خوف عليهم',
  'وبشر الذين',
  'ربنا آتنا',
  'إن الذين آمنوا',
  'ألم تر',
];

class _SuggestedMutashabihatChips extends StatelessWidget {
  const _SuggestedMutashabihatChips({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final phrase in _kPopularMutashabihatQueries)
          ActionChip(
            label: Text(
              phrase,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
            backgroundColor: accent.withValues(alpha: isDark ? 0.14 : 0.08),
            side: BorderSide(color: accent.withValues(alpha: 0.3)),
            onPressed: () => onPick(phrase),
          ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? AppColors.lineDark : AppColors.line,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 28, color: AppColors.teal),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                    color: onSurface.withValues(alpha: 0.82),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.55,
                    color: onSurface.withValues(alpha: 0.48),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MutashabihCard extends ConsumerWidget {
  const _MutashabihCard({
    required this.item,
    this.filterQuery = '',
    required this.isDark,
    required this.onGoToAyah,
  });

  final _AyahWithSimilar item;
  final String filterQuery;
  final bool isDark;
  final void Function(Ayah ayah) onGoToAyah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final surahs = ref.watch(allSurahsProvider).value ?? [];
    final surahObj = surahs.where((s) => s.id == item.origin.surah).firstOrNull;
    final surahName = surahObj != null ? sanitizeSurahNameForDisplay(surahObj.nameAr) : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? AppColors.lineDark
              : AppColors.goldDeep.withValues(alpha: 0.14),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.045),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  AppColors.teal.withValues(alpha: isDark ? 0.15 : 0.08),
                  AppColors.gold.withValues(alpha: isDark ? 0.08 : 0.04),
                ],
              ),
              border: Border(
                bottom: BorderSide(
                  color: AppColors.goldDeep.withValues(
                    alpha: isDark ? 0.16 : 0.1,
                  ),
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(
                      alpha: isDark ? 0.2 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.my_location_rounded,
                        size: 12,
                        color: AppColors.teal,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'الأصل',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.teal,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${surahName.isNotEmpty ? '$surahName · ' : ''}الآية ${toArabicDigits(item.origin.ayah)}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: onSurface.withValues(alpha: 0.78),
                  ),
                ),
                const Spacer(),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onGoToAyah(item.origin),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.teal.withValues(
                          alpha: isDark ? 0.16 : 0.09,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.menu_book_rounded,
                            size: 13,
                            color: AppColors.teal,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'صفحة ${toArabicDigits(item.origin.page)}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.teal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildDiffAyahText(
                  text: item.origin.textUthmani,
                  compareWith: filterQuery.trim().isNotEmpty
                      ? item.origin.textUthmani
                      : (item.similarList.isNotEmpty
                          ? item.similarList.first.ayah.textUthmani
                          : item.origin.textUthmani),
                  searchQuery: filterQuery,
                  baseStyle: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 19,
                    height: 2.05,
                    fontWeight: FontWeight.bold,
                    color: onSurface.withValues(alpha: 0.92),
                  ),
                  isDark: isDark,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 3,
                      height: 15,
                      decoration: BoxDecoration(
                        color: AppColors.goldDeep,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 7),
                    const Text(
                      'المواضع المتشابهة',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.goldDeep,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.goldDeep.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        toArabicDigits(item.similarList.length),
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldDeep,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < item.similarList.length; i++)
                  _SimilarAyahTile(
                    index: i,
                    originText: item.origin.textUthmani,
                    searchQuery: filterQuery,
                    result: item.similarList[i],
                    isDark: isDark,
                    onGoToAyah: onGoToAyah,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SimilarAyahTile extends StatefulWidget {
  const _SimilarAyahTile({
    required this.index,
    required this.result,
    required this.originText,
    this.searchQuery = '',
    required this.isDark,
    required this.onGoToAyah,
  });

  final int index;
  final SimilarAyahResult result;
  final String originText;
  final String searchQuery;
  final bool isDark;
  final void Function(Ayah ayah) onGoToAyah;

  @override
  State<_SimilarAyahTile> createState() => _SimilarAyahTileState();
}

class _SimilarAyahTileState extends State<_SimilarAyahTile> {
  bool _isTestingHidden = false;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 11),
      decoration: BoxDecoration(
        color: widget.isDark
            ? AppCard.surface(context)
            : const Color(0xFFF8F4EA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: widget.isDark
              ? AppColors.lineDark
              : AppColors.goldDeep.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.blue.withValues(
                    alpha: widget.isDark ? 0.22 : 0.1,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  toArabicDigits(widget.index + 1),
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.blue,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${widget.result.surahNameAr} • آية ${toArabicDigits(widget.result.ayah.ayah)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // زر اختبار الحفظ (إخفاء / إظهار الآية)
              IconButton(
                icon: Icon(
                  _isTestingHidden
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 16,
                  color: _isTestingHidden
                      ? AppColors.goldDeep
                      : onSurface.withValues(alpha: 0.5),
                ),
                tooltip: _isTestingHidden
                    ? 'إظهار الآية'
                    : 'إخفاء لاختبار الحفظ',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () =>
                    setState(() => _isTestingHidden = !_isTestingHidden),
              ),
              const SizedBox(width: 8),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => widget.onGoToAyah(widget.result.ayah),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(
                        alpha: widget.isDark ? 0.16 : 0.08,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'ص ${toArabicDigits(widget.result.ayah.page)}',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.blue,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 12,
                          color: AppColors.blue,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          if (_isTestingHidden)
            InkWell(
              onTap: () => setState(() => _isTestingHidden = false),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.goldDeep.withValues(
                    alpha: widget.isDark ? 0.12 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.goldDeep.withValues(alpha: 0.3),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.touch_app_rounded,
                      size: 16,
                      color: AppColors.goldDeep,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'الموضع مخفي لاختبار الحفظ — انقر للكشف والتأكد',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.goldDeep,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            _buildDiffAyahText(
              text: widget.result.ayah.textUthmani,
              compareWith: widget.originText,
              searchQuery: widget.searchQuery,
              baseStyle: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 17.5,
                height: 1.95,
                color: onSurface.withValues(alpha: 0.86),
              ),
              isDark: widget.isDark,
            ),
        ],
      ),
    );
  }
}

/// يحسب مؤشرات التطابق/الاختلاف بين قائمتي كلمات مطبَّعة بالترتيب باستخدام
/// أطول تسلسل مشترك (LCS) — يمنع التظليل العكسي أو الكاذب الناتج عن
/// استخدام `Set` غير مرتّب أو اختلافات التشكيل الدقيقة بين الروايات/الآيات.
List<bool> computeMutashabihatDiffFlags(
  List<String> normalizedTargetWords,
  List<String> normalizedCompareWords,
) {
  final n = normalizedTargetWords.length;
  final m = normalizedCompareWords.length;
  if (n == 0) return const <bool>[];
  if (m == 0) return List<bool>.filled(n, true);

  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      if (normalizedTargetWords[i] == normalizedCompareWords[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        final a = dp[i + 1][j];
        final b = dp[i][j + 1];
        dp[i][j] = a >= b ? a : b;
      }
    }
  }

  final isDiff = List<bool>.filled(n, true);
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (normalizedTargetWords[i] == normalizedCompareWords[j]) {
      isDiff[i] = false;
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return isDiff;
}

/// يحسب مواقع الكلمات التي تطابق عبارة البحث المطبَّعة (تطابقاً متسلسلاً أو جزئياً)
List<bool> computeMutashabihatSearchMatchFlags(
  List<String> normalizedWords,
  String searchQuery,
) {
  final n = normalizedWords.length;
  final flags = List<bool>.filled(n, false);
  final queryTokens = normalizeArabicSearch(searchQuery)
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (n == 0 || queryTokens.isEmpty) return flags;

  // أولاً: مطابقة العبارة كاملةً بالتسلسل (مثل "فبأي آلاء")
  var matchedPhrase = false;
  if (queryTokens.length <= n) {
    for (var i = 0; i <= n - queryTokens.length; i++) {
      var ok = true;
      for (var k = 0; k < queryTokens.length; k++) {
        if (!normalizedWords[i + k].contains(queryTokens[k])) {
          ok = false;
          break;
        }
      }
      if (ok) {
        matchedPhrase = true;
        for (var k = 0; k < queryTokens.length; k++) {
          flags[i + k] = true;
        }
      }
    }
  }

  // احتياطي: لو لم توجد العبارة متتالية حرفياً، ظلّل الكلمات الفردية المطابقة
  if (!matchedPhrase) {
    for (var i = 0; i < n; i++) {
      for (final qt in queryTokens) {
        if (normalizedWords[i].contains(qt)) {
          flags[i] = true;
          break;
        }
      }
    }
  }
  return flags;
}

/// نص عربي RTL خالص باستخدام `TextSpan` فقط (بدون `WidgetSpan` أو `justify`)
/// لمنع أي انعكاس بصري أو تبعثر لترتيب الكلمات في محرّك BiDi.
Widget _buildDiffAyahText({
  required String text,
  required String compareWith,
  String searchQuery = '',
  required TextStyle baseStyle,
  required bool isDark,
}) {
  final cleanText = stripQuranicMarksForDisplay(text);
  final cleanCompare = stripQuranicMarksForDisplay(compareWith);

  final words = cleanText
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  final compareWords = cleanCompare
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();

  final normWords = words.map(normalizeArabicSearch).toList();
  final trimmedQuery = searchQuery.trim();
  final bool isSearchMode = trimmedQuery.isNotEmpty;

  final List<bool> highlightFlags = isSearchMode
      ? computeMutashabihatSearchMatchFlags(normWords, trimmedQuery)
      : computeMutashabihatDiffFlags(
          normWords,
          compareWords.map(normalizeArabicSearch).toList(),
        );

  final TextStyle highlightStyle = isSearchMode
      ? baseStyle.copyWith(
          backgroundColor: isDark
              ? const Color(0xFF1D4E42)
              : const Color(0xFFD5EDE6),
          color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF0A473A),
          fontWeight: FontWeight.w800,
        )
      : baseStyle.copyWith(
          backgroundColor: isDark
              ? const Color(0xFF4A3410)
              : const Color(0xFFFFEFC2),
          color: isDark ? const Color(0xFFFFD54F) : const Color(0xFF7A5300),
          fontWeight: FontWeight.w800,
        );

  final spans = <TextSpan>[];
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final hl = i < highlightFlags.length && highlightFlags[i];
    final nextHl = i + 1 < highlightFlags.length && highlightFlags[i + 1];
    spans.add(
      TextSpan(
        text: w,
        style: hl ? highlightStyle : null,
      ),
    );
    if (i < words.length - 1) {
      spans.add(
        TextSpan(
          text: ' ',
          style: (hl && nextHl)
              ? TextStyle(backgroundColor: highlightStyle.backgroundColor)
              : null,
        ),
      );
    }
  }

  return Directionality(
    textDirection: TextDirection.rtl,
    child: Text.rich(
      TextSpan(children: spans, style: baseStyle),
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
      style: baseStyle,
    ),
  );
}

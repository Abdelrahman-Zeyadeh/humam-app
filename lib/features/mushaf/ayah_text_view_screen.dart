import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/gharib_quran_data.dart';
import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/tafsir_edition_catalog.dart';
import '../../core/text/arabic_normalizer.dart'
    show sanitizeSurahNameForDisplay, stripQuranicMarksForDisplay;
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'mushaf_settings.dart'
    show readingTafsirEditionProvider, tafsirFontSizeProvider;
import 'tafsir_download_service.dart';
import 'widgets/tafsir_edition_picker_sheet.dart';

enum AyahTextViewKind { tafsir, translation }

const int kQuranAyahCount = 6236;

enum MainTafsirTab { tafasir, lughawiyyat, uloom, tadabbur }

final _ayahRefProvider = FutureProvider.family<Ayah, int>((ref, ayahId) {
  return ref.watch(quranRepositoryProvider).ayahById(ayahId);
});

final _ayahSurahProvider = FutureProvider.family<Surah, int>((ref, surahId) {
  return ref.watch(quranRepositoryProvider).surahById(surahId);
});

final _tafsirProvider =
    FutureProvider.family<Tafsir?, ({int ayahId, String edition})>((ref, arg) {
      return ref
          .watch(quranRepositoryProvider)
          .tafsirForAyah(arg.ayahId, edition: arg.edition);
    });

/// ترجمة صحيح إنترناشونال الإنجليزية لآية واحدة — **باج حقيقي مُصلَح هون**:
/// `AyahTextViewKind.translation` كان مُعرَّفاً ومُمرَّراً فعلياً من "Golden
/// Quran English" بـ`ayah_actions_sheet.dart`، لكن `build()` هون ما كان
/// يستخدم `widget.kind` إطلاقاً بأي مكان — فالضغط على "Golden Quran
/// English" كان يفتح شاشة التفاسير العربية العادية بلا أي ترجمة إنجليزية
/// ظاهرة كلياً، رغم وجود جدول `translations`/`translationForAyah` جاهزَين.
final _translationProvider = FutureProvider.family<Translation?, int>((
  ref,
  ayahId,
) {
  return ref.watch(quranRepositoryProvider).translationForAyah(ayahId);
});

class AyahTextViewScreen extends ConsumerStatefulWidget {
  const AyahTextViewScreen({
    super.key,
    required this.ayahId,
    required this.kind,
    this.initialTab = MainTafsirTab.tafasir,
  });

  final int ayahId;
  final AyahTextViewKind kind;
  final MainTafsirTab initialTab;

  @override
  ConsumerState<AyahTextViewScreen> createState() => _AyahTextViewScreenState();
}

class _AyahTextViewScreenState extends ConsumerState<AyahTextViewScreen> {
  late int _ayahId = widget.ayahId.clamp(1, kQuranAyahCount);
  late final PageController _pageController = PageController(
    initialPage: _ayahId - 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.kind == AyahTextViewKind.tafsir &&
        widget.initialTab == MainTafsirTab.lughawiyyat) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final current = ref.read(readingTafsirEditionProvider);
        final entry = tafsirEditionCatalogByKey(current);
        if (entry.category != 'irab' && entry.category != 'words') {
          ref.read(readingTafsirEditionProvider.notifier).set('words_meanings');
        }
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int ayahId) {
    final clamped = ayahId.clamp(1, kQuranAyahCount);
    if (clamped == _ayahId) return;
    setState(() => _ayahId = clamped);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        clamped - 1,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _openEditionPicker() {
    TafsirEditionPickerSheet.show(context);
  }

  List<TafsirEditionCatalogEntry> _buildQuickSwitchEditions(
    String currentKey,
    TafsirDownloadState dlState,
  ) {
    final keys = <String>[currentKey];
    for (final e in kTafsirEditionCatalog) {
      if (!keys.contains(e.key) &&
          dlState.statusFor(e.key) == TafsirEditionDownloadStatus.downloaded) {
        keys.add(e.key);
      }
    }
    for (final k in const [
      'muyassar',
      'mukhtasar',
      'saadi',
      'ibnkathir',
      'words_meanings',
      'irab_muyassar',
    ]) {
      if (!keys.contains(k)) keys.add(k);
    }
    return [for (final k in keys.take(7)) tafsirEditionCatalogByKey(k)];
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kind == AyahTextViewKind.translation) {
      return _TranslationView(
        ayahId: _ayahId,
        pageController: _pageController,
        onPageChanged: (index) => setState(() => _ayahId = index + 1),
        onGoTo: _goTo,
      );
    }

    final ayahAsync = ref.watch(_ayahRefProvider(_ayahId));
    final currentKey = ref.watch(readingTafsirEditionProvider);
    final currentEdition = tafsirEditionCatalogByKey(currentKey);
    final dlState = ref.watch(tafsirDownloadControllerProvider);
    final fontSize = ref.watch(tafsirFontSizeProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;
    final quickEditions = _buildQuickSwitchEditions(currentKey, dlState);
    final isFirst = _ayahId <= 1;
    final isLast = _ayahId >= kQuranAyahCount;
    final headerAyah = ayahAsync.value;
    final headerSurah = headerAyah != null
        ? ref.watch(_ayahSurahProvider(headerAyah.surah)).value
        : null;
    final headerSurahLabel = headerSurah != null
        ? sanitizeSurahNameForDisplay(headerSurah.nameAr)
        : (headerAyah != null ? 'سورة ${toArabicDigits(headerAyah.surah)}' : '');

    return Scaffold(
      appBar: GradientAppBar(
        title: 'التفسير والبيان',
        colors: const [AppColors.green, AppColors.greenDeep],
        actions: [
          IconButton(
            tooltip: 'حجم خط التفسير',
            icon: const Icon(Icons.format_size_rounded),
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                backgroundColor: AppCard.surface(context),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                builder: (_) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: SafeArea(
                    child: Consumer(
                      builder: (ctx, innerRef, _) {
                        final size = innerRef.watch(tafsirFontSizeProvider);
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'حجم خط التفسير (${toArabicDigits(size.toInt())} نقطة)',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Text('أ', style: TextStyle(fontSize: 13)),
                                  Expanded(
                                    child: Slider(
                                      value: size,
                                      min: 13.0,
                                      max: 34.0,
                                      divisions: 21,
                                      activeColor: themeAccent(ctx),
                                      onChanged: (v) => innerRef
                                          .read(tafsirFontSizeProvider.notifier)
                                          .setSize(v),
                                    ),
                                  ),
                                  const Text(
                                    'أ',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'اختيار وتنزيل التفاسير',
            icon: const Icon(Icons.menu_book_rounded),
            onPressed: _openEditionPicker,
          ),
        ],
      ),
      body: IslamicPatternBackground(
        opacity: isDark ? 0.042 : 0.032,
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: kQuranAyahCount,
                onPageChanged: (index) {
                  final nextId = index + 1;
                  if (nextId != _ayahId) setState(() => _ayahId = nextId);
                },
                itemBuilder: (context, index) {
                  final pageAyahId = index + 1;
                  final pageAyahAsync = ref.watch(_ayahRefProvider(pageAyahId));
                  return pageAyahAsync.when(
                    loading: () => const LoadingState(label: 'جارٍ تحميل الآية…'),
                    error: (e, _) => ErrorState(
                      title: 'تعذّر تحميل الآية',
                      subtitle: 'تأكد من توفر بيانات المصحف ثم أعد المحاولة.',
                      onRetry: () => ref.invalidate(_ayahRefProvider(pageAyahId)),
                    ),
                    data: (ayah) {
                      final surah = ref.watch(_ayahSurahProvider(ayah.surah)).value;
                      final surahLabel = surah != null
                          ? sanitizeSurahNameForDisplay(surah.nameAr)
                          : 'سورة ${toArabicDigits(ayah.surah)}';
                      final gharibWords = GharibQuranData.getWordsForAyah(ayah.id);

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        children: [
                          // 1. بطاقة الآية الكريمة بتأطير زمردي هادئ
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                                colors: isDark
                                    ? const [Color(0xFF102A22), Color(0xFF0A1D18)]
                                    : const [Color(0xFFFFFFFF), Color(0xFFEAF4EE)],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.30),
                              ),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '$surahLabel · الآية ${toArabicDigits(ayah.ayah)} · ص ${toArabicDigits(ayah.page)}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '﴿ ${stripQuranicMarksForDisplay(ayah.textUthmani)} ﴾',
                                  textAlign: TextAlign.center,
                                  textDirection: TextDirection.rtl,
                                  style: TextStyle(
                                    fontFamily: 'AmiriQuran',
                                    fontSize: 21,
                                    height: 1.9,
                                    color: onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 2. شريط التبديل السريع + زر مكتبة التفاسير الجديدة
                          SizedBox(
                            height: 36,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: _openEditionPicker,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: accent.withValues(alpha: 0.45),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.library_books_rounded,
                                          size: 14,
                                          color: accent,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          'كل التفاسير (${toArabicDigits(kTafsirEditionCatalog.length)})',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                for (final ed in quickEditions) ...[
                                  InkWell(
                                    borderRadius: BorderRadius.circular(18),
                                    onTap: () => ref
                                        .read(readingTafsirEditionProvider.notifier)
                                        .set(ed.key),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 180),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: ed.key == currentKey
                                            ? accent
                                            : AppCard.surface(context),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: ed.key == currentKey
                                              ? accent
                                              : AppCard.border(context),
                                        ),
                                      ),
                                      child: Text(
                                        ed.nameAr,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: ed.key == currentKey
                                              ? (isDark
                                                    ? AppColors.bgDark
                                                    : Colors.white)
                                              : onSurface.withValues(alpha: 0.85),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 3. بطاقة التفسير المحدَّث بالهوية التحريرية الواضحة
                          _EditorialAyahTafsirCard(
                            edition: currentEdition,
                            ayahId: pageAyahId,
                            fontSize: fontSize,
                            onChangeBook: _openEditionPicker,
                          ),

                          if (gharibWords.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppCard.surface(context),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppCard.border(context)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.spellcheck_rounded,
                                        size: 16,
                                        color: accent,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'غريب كلمات الآية',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: accent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  for (final w in gharibWords)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: '• ${w.word}: ',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13,
                                              ),
                                            ),
                                            TextSpan(
                                              text: w.meaning,
                                              style: TextStyle(
                                                fontSize: 13,
                                                height: 1.5,
                                                color: onSurface.withValues(
                                                  alpha: 0.85,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  );
                },
              ),
            ),

            // شريط التنقل بين الآيات السابق والتالي (متزامن مع السحب الأفقي)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceDark : Colors.white,
                border: Border(
                  top: BorderSide(color: AppCard.border(context)),
                ),
              ),
              child: SafeArea(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.arrow_back_ios, size: 14),
                        label: const Text('الآية السابقة'),
                        onPressed: isFirst ? null : () => _goTo(_ayahId - 1),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          headerAyah != null
                              ? '$headerSurahLabel · آية ${toArabicDigits(headerAyah.ayah)}'
                              : 'آية ${toArabicDigits(_ayahId)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: onSurface.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.arrow_back_ios, size: 14),
                          label: const Text('الآية التالية'),
                          onPressed: isLast ? null : () => _goTo(_ayahId + 1),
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
    );
  }
}

class _EditorialAyahTafsirCard extends ConsumerWidget {
  const _EditorialAyahTafsirCard({
    required this.edition,
    required this.ayahId,
    required this.fontSize,
    required this.onChangeBook,
  });

  final TafsirEditionCatalogEntry edition;
  final int ayahId;
  final double fontSize;
  final VoidCallback onChangeBook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tafsirAsync = ref.watch(
      _tafsirProvider((ayahId: ayahId, edition: edition.key)),
    );
    final dlState = ref.watch(tafsirDownloadControllerProvider);
    final status = dlState.statusFor(edition.key);
    final isDownloaded = status == TafsirEditionDownloadStatus.downloaded;
    final isDownloading = status == TafsirEditionDownloadStatus.downloading;
    final progress = isDownloading && dlState.downloadProgress > 0
        ? dlState.downloadProgress
        : null;
    final categoryLabel = switch (edition.category) {
      'irab' => 'إعراب القرآن ولغته',
      'words' => 'معاني الكلمات',
      _ => 'التفسير المعتمد',
    };
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;
    final isTashkeelHeavy =
        edition.category == 'words' || edition.category == 'irab';

    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppCard.border(context)),
        boxShadow: AppCard.shadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
                colors: isDark
                    ? const [Color(0xFF163D32), Color(0xFF102A22)]
                    : const [AppColors.green, AppColors.greenDeep],
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(17),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    color: AppColors.goldSoft,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        edition.nameAr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        categoryLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.goldSoft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onChangeBook,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: const Text(
                    'تبديل',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          if (edition.coverageNote != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: AppColors.goldDeep,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      edition.coverageNote!,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.5,
                        color: onSurface.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: tafsirAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (_, _) => const Text(
                'تعذّر جلب التفسير — تحقّق من الاتصال بالإنترنت وحاول مرة أخرى',
              ),
              data: (tafsir) {
                final text = tafsir?.content.trim() ?? '';
                if (text.isEmpty) {
                  if (isDownloaded) {
                    return Text(
                      'لا يوجد تفسير لهذه الآية بهذا الإصدار'
                      '${edition.coverageNote != null ? ' (خارج نطاق تغطيته)' : ''}.',
                      style: TextStyle(
                        fontSize: 13,
                        color: onSurface.withValues(alpha: 0.65),
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'تفسير «${edition.nameAr}» غير منزَّل على الجهاز بعد — يمكنك تنزيله الآن للقراءة الفورية بلا إنترنت.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.55,
                          color: onSurface.withValues(alpha: 0.75),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (isDownloading) ...[
                        LinearProgressIndicator(
                          value: progress,
                          color: accent,
                          backgroundColor: accent.withValues(alpha: 0.14),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'جارٍ التنزيل… ${toArabicDigits(((progress ?? 0) * 100).round())}٪',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ] else
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: isDark
                                ? AppColors.bgDark
                                : Colors.white,
                          ),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: Text('تنزيل ${edition.nameAr} الآن'),
                          onPressed: () async {
                            await ref
                                .read(tafsirDownloadControllerProvider.notifier)
                                .downloadEdition(edition.key);
                            ref.invalidate(_tafsirProvider);
                          },
                        ),
                    ],
                  );
                }

                return SelectableText(
                  text,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: isTashkeelHeavy ? 'AmiriQuran' : 'IBMPlexSansArabic',
                    fontSize: isTashkeelHeavy
                        ? (fontSize + 1.5).clamp(15.0, 26.0)
                        : fontSize,
                    height: isTashkeelHeavy ? 2.0 : 1.85,
                    color: onSurface.withValues(alpha: 0.92),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// عرض "القرآن الكريم بالترجمة" (إنجليزي — صحيح إنترناشونال حالياً، الترجمة
/// الوحيدة المتوفرة بقاعدة البيانات) — شاشة مستقلة عن تبويبات التفاسير
/// العربية، بنفس شريط التنقل بين الآيات.
class _TranslationView extends ConsumerWidget {
  const _TranslationView({
    required this.ayahId,
    required this.pageController,
    required this.onPageChanged,
    required this.onGoTo,
  });

  final int ayahId;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final void Function(int ayahId) onGoTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final headerAyah = ref.watch(_ayahRefProvider(ayahId)).value;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isFirst = ayahId <= 1;
    final isLast = ayahId >= kQuranAyahCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'القرآن الكريم بالترجمة',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
      ),
      body: IslamicPatternBackground(
        opacity: isDark ? 0.042 : 0.032,
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: pageController,
                itemCount: kQuranAyahCount,
                onPageChanged: onPageChanged,
                itemBuilder: (context, index) {
                  final pageAyahId = index + 1;
                  final ayahAsync = ref.watch(_ayahRefProvider(pageAyahId));
                  final translationAsync = ref.watch(
                    _translationProvider(pageAyahId),
                  );
                  return ayahAsync.when(
                    loading: () =>
                        const LoadingState(label: 'جارٍ تحميل الآية…'),
                    error: (e, _) => ErrorState(
                      title: 'تعذّر تحميل الآية',
                      subtitle: 'تأكد من توفر بيانات المصحف ثم أعد المحاولة.',
                      onRetry: () =>
                          ref.invalidate(_ayahRefProvider(pageAyahId)),
                    ),
                    data: (ayah) => ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black)
                                .withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: (isDark
                                      ? AppColors.lineDark
                                      : AppColors.line)
                                  .withValues(alpha: 0.6),
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'السورة ${ayah.surah} · الآية ${ayah.ayah}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                stripQuranicMarksForDisplay(ayah.textUthmani),
                                textAlign: TextAlign.center,
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  fontFamily: 'AmiriQuran',
                                  fontSize: 22,
                                  height: 1.85,
                                  color: onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        translationAsync.when(
                          loading: () => const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                          error: (e, _) => const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'تعذّر تحميل الترجمة — تحقّق من الاتصال بالإنترنت وحاول مرة أخرى',
                            ),
                          ),
                          data: (translation) {
                            if (translation == null) {
                              return const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('لا توجد ترجمة محفوظة لهذه الآية'),
                              );
                            }
                            return Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppColors.goldDeep.withValues(
                                  alpha: isDark ? 0.12 : 0.07,
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Sahih International',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.goldDeep,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SelectableText(
                                    translation.content,
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: 15,
                                      height: 1.6,
                                      color: onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF12251F) : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: isDark ? AppColors.lineDark : AppColors.line,
                  ),
                ),
              ),
              child: SafeArea(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.arrow_back_ios, size: 14),
                        label: const Text('الآية السابقة'),
                        onPressed: isFirst ? null : () => onGoTo(ayahId - 1),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          headerAyah != null
                              ? 'آية ${headerAyah.ayah} / سورة ${headerAyah.surah}'
                              : 'آية $ayahId',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.arrow_back_ios, size: 14),
                          label: const Text('الآية التالية'),
                          onPressed: isLast ? null : () => onGoTo(ayahId + 1),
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
    );
  }
}

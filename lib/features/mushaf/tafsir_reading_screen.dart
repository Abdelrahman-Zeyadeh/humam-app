import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/tafsir_edition_catalog.dart';
import '../../core/text/arabic_normalizer.dart'
    show
        normalizeArabicSearch,
        stripQuranicMarksForDisplay,
        surahShortName;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/soft_ui.dart';
import '../favorites/favorite_button.dart';
import '../favorites/favorites_providers.dart';
import 'ayah_actions_sheet.dart';
import 'mushaf_settings.dart';
import 'tafsir_download_service.dart';
import 'widgets/tafsir_edition_picker_sheet.dart';

/// نفس عدد صفحات المصحف الفعلي (`kMushafPageCount` بـ`mushaf_screen.dart`)
/// — مكرَّرة محلياً هون بدل استيراد ذاك الملف (يستورد هذا الملف أصلاً
/// لفتح هذه الشاشة، فتفادي استيراد دائري بلا داعٍ لثابت واحد).
const int _kMushafPageCount = 604;

// Provider محلي — تفسير آية بإصدار معيّن، نفس نمط الملفات المشابهة
// (`ayah_text_view_screen.dart`) بدل provider مشترك واحد (كل شاشة تفسير
// بالمشروع تُعرِّف نسختها الخاصة عمداً).
final _tafsirProvider =
    FutureProvider.family<Tafsir?, ({int ayahId, String edition})>((ref, arg) {
      return ref
          .watch(quranRepositoryProvider)
          .tafsirForAyah(arg.ayahId, edition: arg.edition);
    });

/// آيات صفحة مصحف معيّنة (١-٦٠٤، نفس ترقيم المصحف الفعلي) — مموَّه بـ
/// `FutureProvider.family` ليُخزَّن مؤقتاً تلقائياً عبر Riverpod (تصفّح
/// الصفحات جيئة وذهاباً بالسحب لا يُعيد الاستعلام لصفحة زارها المستخدم أصلاً).
final _pageAyahsProvider = FutureProvider.family<List<Ayah>, int>((ref, page) {
  return ref.watch(quranRepositoryProvider).ayahsForPage(page);
});

/// سورة معيّنة بمعرّفها — لعرض لافتة رأس السورة عند بداية سورة جديدة
/// وسط صفحة، ولعنوان الشريط العلوي (سورة أول آية بالصفحة الحالية).
final _surahByIdProvider = FutureProvider.family<Surah, int>((ref, id) {
  return ref.watch(quranRepositoryProvider).surahById(id);
});

/// سورة أول آية بصفحة معيّنة — تحديداً لعنوان الشريط العلوي.
final _pageLeadSurahProvider = FutureProvider.family<Surah?, int>((
  ref,
  page,
) async {
  final ayahs = await ref.watch(_pageAyahsProvider(page).future);
  if (ayahs.isEmpty) return null;
  return ref.watch(_surahByIdProvider(ayahs.first.surah).future);
});

/// شاشة "قراءة مع التفسير" — صفحة-بصفحة مطابقة لترقيم المصحف الفعلي
/// (٦٠٤ صفحة)، والتنقّل بينها بالسحب الأفقي (`PageView`) بدل تمرير طولي
/// متواصل عبر السورة كاملة. كل آية بالصفحة وتحتها تفسيرها مباشرة، ولافتة
/// رأس سورة جديدة تظهر تلقائياً كلّما بدأت سورة وسط الصفحة (نفس ما يظهر
/// بصفحة المصحف الحقيقية).
class TafsirReadingScreen extends ConsumerStatefulWidget {
  const TafsirReadingScreen({
    super.key,
    required this.initialPage,
    this.surahId,
  });

  /// رقم صفحة المصحف (١-٦٠٤) للفتح عليها مباشرة.
  final int initialPage;
  final int? surahId;

  @override
  ConsumerState<TafsirReadingScreen> createState() =>
      _TafsirReadingScreenState();
}

class _TafsirReadingScreenState extends ConsumerState<TafsirReadingScreen> {
  late final int _initialPage = widget.initialPage.clamp(1, _kMushafPageCount);
  late final PageController _pageController = PageController(
    initialPage: _initialPage - 1,
  );
  late int _currentPage = _initialPage;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) => setState(() => _currentPage = index + 1);

  void _goToPage(int page) {
    final clamped = page.clamp(1, _kMushafPageCount);
    _pageController.animateToPage(
      clamped - 1,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _showSurahPicker() {
    final surahsAsync = ref.read(allSurahsProvider);
    surahsAsync.whenData((surahs) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => _TafsirSurahPickerSheet(
          surahs: surahs,
          onSelectPage: (page) => _goToPage(page),
        ),
      );
    });
  }

  void _showEditionPicker() {
    TafsirEditionPickerSheet.show(context);
  }

  void _showAyahSearchSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _TafsirAyahSearchSheet(
        onSelectPage: (page) => _goToPage(page),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editionKey = ref.watch(readingTafsirEditionProvider);
    final editionEntry = tafsirEditionCatalogByKey(editionKey);
    final downloadState = ref.watch(tafsirDownloadControllerProvider);
    final status = downloadState.statusFor(editionKey);
    final fontSize = ref.watch(tafsirFontSizeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final leadSurahAsync = ref.watch(_pageLeadSurahProvider(_currentPage));

    return Scaffold(
      appBar: GradientAppBar(
        title: leadSurahAsync.value != null
            ? '${surahShortName(leadSurahAsync.value!.nameAr)} · صفحة $_currentPage'
            : 'قراءة مع التفسير · صفحة $_currentPage',
        titleWidget: Text(
          leadSurahAsync.value != null
              ? '${surahShortName(leadSurahAsync.value!.nameAr)} · صفحة $_currentPage'
              : 'قراءة مع التفسير · صفحة $_currentPage',
          style: const TextStyle(
            fontFamily: 'Amiri',
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), Color(0xFF0B1915)]
            : const [AppColors.tealDeep, AppColors.greenDeep],
        actions: [
          IconButton(
            icon: const Icon(Icons.format_size_rounded),
            tooltip: 'حجم خط التفسير',
            onPressed: () => _showTafsirFontSizeSheet(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.search_rounded),
            tooltip: 'بحث بآية أو كلمة',
            onPressed: _showAyahSearchSheet,
          ),
          IconButton(
            icon: const Icon(Icons.list_alt_rounded),
            tooltip: 'تغيير السورة',
            onPressed: _showSurahPicker,
          ),
        ],
      ),
      body: IslamicPatternBackground(
        child: Column(
        children: [
          // شريط اختيار إصدار التفسير بنمط الكبسولة المذهبة الفاخرة
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: AppCard.surface(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: isDark ? 0.4 : 0.35),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _showEditionPicker,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.menu_book_rounded,
                          size: 16,
                          color: AppColors.goldDeep,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'كتاب التفسير: ',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          editionEntry.nameAr,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: AppColors.goldDeep,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (status == TafsirEditionDownloadStatus.notDownloaded)
            _DownloadBanner(edition: editionEntry),
          if (status == TafsirEditionDownloadStatus.downloading)
            LinearProgressIndicator(
              value: downloadState.downloadProgress > 0
                  ? downloadState.downloadProgress
                  : null,
            ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              // بلا `reverse: true` صراحة — نفس نمط `mushaf_screen.dart`:
              // Flutter يعكس اتجاه سحب `PageView` تلقائياً حسب `Directionality`
              // المحيطة (RTL بكل التطبيق)، فتعيينها صراحة هون كان سيعكسها
              // مرّتين (اتجاه سحب معكوس فعلياً عن المطلوب).
              itemCount: _kMushafPageCount,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, index) {
                final page = index + 1;
                return _TafsirPageView(
                  page: page,
                  editionKey: editionKey,
                  isEditionReady:
                      status == TafsirEditionDownloadStatus.downloaded,
                  fontSize: fontSize,
                  isDark: isDark,
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }
}

void _showTafsirFontSizeSheet(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppCard.surface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Consumer(
          builder: (context, ref, _) {
            final size = ref.watch(tafsirFontSizeProvider);
            final onSurface = Theme.of(context).colorScheme.onSurface;
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'حجم خط التفسير (${size.toInt()} نقطة)',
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
                          activeColor: themeAccent(context),
                          onChanged: (v) => ref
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
                  Text(
                    '﴿إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ﴾ أي: نخصّك وحدك بالعبادة.',
                    style: TextStyle(
                      fontSize: size,
                      height: 1.6,
                      color: onSurface.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// محتوى صفحة واحدة — قائمة رأسية (لو احتاجت الآيات تمريراً داخلياً بصفحة
/// مزدحمة) لكل آيات هذه الصفحة، ولافتة سورة جديدة تلقائياً أينما بدأت
/// سورة (`ayah.ayah == 1`) وسط الصفحة نفسها.
class _TafsirPageView extends ConsumerWidget {
  const _TafsirPageView({
    required this.page,
    required this.editionKey,
    required this.isEditionReady,
    required this.fontSize,
    required this.isDark,
  });

  final int page;
  final String editionKey;
  final bool isEditionReady;
  final double fontSize;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ayahsAsync = ref.watch(_pageAyahsProvider(page));

    return ayahsAsync.when(
      loading: () => const LoadingState(label: 'جارٍ تحميل آيات الصفحة…'),
      error: (_, __) => ErrorState(
        title: 'تعذّر تحميل آيات هذه الصفحة',
        subtitle: 'تأكد من توفر بيانات المصحف ثم أعد المحاولة.',
        onRetry: () => ref.invalidate(_pageAyahsProvider(page)),
      ),
      data: (ayahs) {
        if (ayahs.isEmpty) return const SizedBox.shrink();
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
          itemCount: ayahs.length,
          itemBuilder: (context, i) {
            final ayah = ayahs[i];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ayah.ayah == 1) _SurahHeaderFor(surahId: ayah.surah),
                _AyahTafsirTile(
                  ayah: ayah,
                  editionKey: editionKey,
                  isEditionReady: isEditionReady,
                  fontSize: fontSize,
                  isDark: isDark,
                  onTap: () => AyahActionsSheet.show(context, ayah.id),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// يجلب سورة بمعرّفها ويعرض [_SurahHeader] لها — يفصل الجلب عن العرض
/// ليُعاد استخدام [_SurahHeader] نفسها لو احتجناها مكاناً آخر بدون شبكة.
class _SurahHeaderFor extends ConsumerWidget {
  const _SurahHeaderFor({required this.surahId});
  final int surahId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surahAsync = ref.watch(_surahByIdProvider(surahId));
    return surahAsync.when(
      data: (s) => _SurahHeader(surah: s),
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

/// رأس السورة — لافتة الاسم/معلوماتها بنمط القوس الأندلسي الملكي
class _SurahHeader extends StatelessWidget {
  const _SurahHeader({required this.surah});
  final Surah surah;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  accent.withValues(alpha: isDark ? 0.2 : 0.09),
                  AppColors.gold.withValues(alpha: isDark ? 0.12 : 0.05),
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: isDark ? 0.45 : 0.4),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  'سُورَةُ ${surahShortName(surah.nameAr)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${surah.revelationPlace == 'makkah' ? 'مكية' : 'مدنية'} · ${surah.ayahCount} آية',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.goldDeep,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (surah.bismillahPre == 1 && surah.id != 1) ...[
            const SizedBox(height: 18),
            Text(
              'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 22,
                height: 1.8,
                color: onSurface,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// بطاقة آية واحدة + تفسيرها بنمط لوح المصحف المفسر الملكي (Royal Illumination Card)
class _AyahTafsirTile extends ConsumerWidget {
  const _AyahTafsirTile({
    required this.ayah,
    required this.editionKey,
    required this.isEditionReady,
    required this.fontSize,
    required this.isDark,
    required this.onTap,
  });

  final Ayah ayah;
  final String editionKey;
  final bool isEditionReady;
  final double fontSize;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final tafsirAsync = isEditionReady
        ? ref.watch(_tafsirProvider((ayahId: ayah.id, edition: editionKey)))
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.paper,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.35 : 0.3),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // خرطوشة رقم الآية المذهبة + زر حفظ التفسير في المفضلة
                Row(
                  children: [
                    const SizedBox(width: 34),
                    Expanded(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(
                              alpha: isDark ? 0.2 : 0.14,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.gold.withValues(alpha: 0.4),
                              width: 1.0,
                            ),
                          ),
                          child: Text(
                            'الآية ${ayah.ayah}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.goldDeep,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (tafsirAsync?.value case final tafsir?)
                      FavoriteToggleButton(
                        itemType: FavoriteItemTypes.tafsir,
                        itemKey: 'tafsir_${editionKey}_${ayah.id}',
                        title:
                            '${tafsirEditionCatalogByKey(editionKey).nameAr} · آية ${ayah.ayah}',
                        bodyText: tafsir.content,
                        sourceMeta:
                            'سورة ${ayah.surah} · صفحة ${ayah.page}',
                        refId: ayah.page,
                        refSubId: ayah.id,
                        compact: true,
                        iconSize: 18,
                      )
                    else
                      const SizedBox(width: 34),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  stripQuranicMarksForDisplay(ayah.textUthmani),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 21,
                    height: 1.95,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 14),
                // فاصل تراثي بأيقونة كتاب مفتوح
                Row(
                  children: [
                    Expanded(
                      child: Divider(
                        height: 1,
                        color: AppColors.gold.withValues(alpha: 0.25),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(
                        Icons.auto_stories_outlined,
                        size: 15,
                        color: AppColors.gold.withValues(alpha: 0.7),
                      ),
                    ),
                    Expanded(
                      child: Divider(
                        height: 1,
                        color: AppColors.gold.withValues(alpha: 0.25),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (tafsirAsync == null)
                  Text(
                    'التفسير غير منزَّل بعد — نزّله من زر اسم التفسير أعلى الشاشة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: onSurface.withValues(alpha: 0.55),
                    ),
                  )
                else
                  tafsirAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(
                        child: SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                    error: (_, __) => Text(
                      'تعذّر تحميل التفسير',
                      style: TextStyle(
                        fontSize: 12,
                        color: onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    data: (tafsir) {
                      final text = tafsir?.content.trim() ?? '';
                      if (text.isEmpty) {
                        return Text(
                          'لا يوجد تفسير لهذه الآية بهذا الإصدار',
                          style: TextStyle(
                            fontSize: 12,
                            color: onSurface.withValues(alpha: 0.5),
                          ),
                        );
                      }
                      return Text(
                        text,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontFamily: 'IBMPlexSansArabic',
                          fontSize: fontSize,
                          height: 1.75,
                          color: onSurface.withValues(alpha: 0.88),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ورقة منتقي السور الموحدة الفاخرة للقفز السريع بالسورة
class _TafsirSurahPickerSheet extends StatefulWidget {
  const _TafsirSurahPickerSheet({
    required this.surahs,
    required this.onSelectPage,
  });

  final List<Surah> surahs;
  final ValueChanged<int> onSelectPage;

  @override
  State<_TafsirSurahPickerSheet> createState() =>
      _TafsirSurahPickerSheetState();
}

class _TafsirSurahPickerSheetState extends State<_TafsirSurahPickerSheet> {
  final TextEditingController _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final normQuery = normalizeArabicSearch(_query);
    final filtered = normQuery.isEmpty
        ? widget.surahs
        : widget.surahs
              .where(
                (s) =>
                    normalizeArabicSearch(s.nameArPlain).contains(normQuery) ||
                    normalizeArabicSearch(s.nameAr).contains(normQuery),
              )
              .toList();

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppCard.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'فهرس سور القرآن الكريم',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 12),
            SoftSearchField(
              controller: _ctrl,
              hint: 'ابحث باسم السورة…',
              margin: const EdgeInsets.symmetric(horizontal: 16),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                itemCount: filtered.length,
                itemBuilder: (ctx, i) {
                  final s = filtered[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    decoration: BoxDecoration(
                      color: AppCard.surface(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppCard.border(context).withValues(alpha: 0.8),
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          Navigator.pop(ctx);
                          widget.onSelectPage(s.startPage);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.gold.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColors.gold.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  '${s.id}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.goldDeep,
                                    fontFamily: 'Amiri',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      surahShortName(s.nameAr),
                                      style: const TextStyle(
                                        fontFamily: 'Amiri',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 18,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${s.ayahCount} آية · ${s.revelationPlace == 'makkah' ? 'مكية' : 'مدنية'}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: onSurface.withValues(
                                          alpha: 0.55,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: onSurface.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'ص ${s.startPage}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: onSurface.withValues(alpha: 0.7),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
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
  }
}

/// بانر تنزيل التفسير المختار حين لا يكون منزَّلاً بعد
class _DownloadBanner extends ConsumerWidget {
  const _DownloadBanner({required this.edition});
  final TafsirEditionCatalogEntry edition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Container(
      width: double.infinity,
      color: AppColors.gold.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.download_for_offline_outlined,
            size: 18,
            color: AppColors.goldDeep,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'تفسير ${edition.nameAr} غير منزَّل — نزّله للقراءة بلا إنترنت',
              style: TextStyle(fontSize: 11.5, color: onSurface),
            ),
          ),
          TextButton(
            onPressed: () => ref
                .read(tafsirDownloadControllerProvider.notifier)
                .downloadEdition(edition.key),
            child: const Text('تنزيل'),
          ),
        ],
      ),
    );
  }
}

/// نافذة البحث بكلمة أو رقم آية للقفز السريع داخل "القراءة مع التفسير".
class _TafsirAyahSearchSheet extends ConsumerStatefulWidget {
  const _TafsirAyahSearchSheet({required this.onSelectPage});
  final ValueChanged<int> onSelectPage;

  @override
  ConsumerState<_TafsirAyahSearchSheet> createState() =>
      _TafsirAyahSearchSheetState();
}

class _TafsirAyahSearchSheetState
    extends ConsumerState<_TafsirAyahSearchSheet> {
  final _ctrl = TextEditingController();
  List<dynamic> _results = const [];
  bool _loading = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _run(String q) async {
    final trimmed = q.trim();
    if (trimmed.length < 2) {
      setState(() => _results = const []);
      return;
    }
    setState(() => _loading = true);
    final hits = await ref.read(quranRepositoryProvider).search(trimmed, limit: 25);
    if (!mounted) return;
    setState(() {
      _results = hits;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.72,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ctrl,
                autofocus: true,
                textDirection: TextDirection.rtl,
                decoration: InputDecoration(
                  hintText: 'ابحث بكلمة من الآية أو جزء منها…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: AppCard.surface(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppCard.border(context)),
                  ),
                ),
                onChanged: _run,
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _results.isEmpty
                    ? Center(
                        child: Text(
                          _ctrl.text.trim().length < 2
                              ? 'اكتب كلمتين أو جزءاً من آية للانتقال لتفسيرها'
                              : 'لا توجد آيات مطابقة',
                          style: TextStyle(
                            color: onSurface.withValues(alpha: 0.55),
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _results.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final r = _results[i];
                          return AppCard(
                            padding: const EdgeInsets.all(12),
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onSelectPage(r.ayah.page);
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  stripQuranicMarksForDisplay(r.ayah.textUthmani),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    fontFamily: 'AmiriQuran',
                                    fontSize: 16.5,
                                    height: 1.7,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${r.surahNameAr} · آية ${r.ayah.ayah} · صفحة ${r.ayah.page}',
                                  style: TextStyle(
                                    fontFamily: 'Amiri',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.goldDeep,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

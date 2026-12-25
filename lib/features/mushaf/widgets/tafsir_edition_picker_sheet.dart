import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/tafsir_edition_catalog.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../mushaf_settings.dart' show readingTafsirEditionProvider;
import '../tafsir_download_service.dart';

/// تصنيفات مكتبة التفاسير وعلوم القرآن (ترتيب ومنهجية جديدة مستلهمة من
/// مكتبات تطبيقات القرآن الحديثة)
enum TafsirLibraryTab {
  all('الكل', Icons.apps_rounded),
  downloaded('المحفوظة', Icons.download_done_rounded),
  tadabbur('الميسّر والتدبّر', Icons.spa_outlined),
  classical('الأمهات والمأثور', Icons.account_balance_outlined),
  language('الإعراب واللغة', Icons.translate_rounded);

  const TafsirLibraryTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _TafsirBookMeta {
  const _TafsirBookMeta({
    required this.author,
    required this.styleTag,
    required this.description,
    required this.section,
    required this.spineTop,
    required this.spineBottom,
    this.coverageBadge,
  });

  final String author;
  final String styleTag;
  final String description;
  final TafsirLibraryTab section;
  final Color spineTop;
  final Color spineBottom;
  final String? coverageBadge;
}

const Map<String, _TafsirBookMeta> _kBookMeta = {
  'mukhtasar': _TafsirBookMeta(
    author: 'مركز تفسير للدراسات القرآنية',
    styleTag: 'مختصر معاصر',
    description: 'عبارة واضحة وميسّرة تُعين على الفهم السريع أثناء التلاوة',
    section: TafsirLibraryTab.tadabbur,
    spineTop: Color(0xFF156554),
    spineBottom: Color(0xFF0C3E33),
  ),
  'muyassar': _TafsirBookMeta(
    author: 'نخبة من علماء التفسير — مجمع الملك فهد',
    styleTag: 'ميسّر ومعتمد',
    description: 'بيان مباشر لألفاظ القرآن الكريم بأسلوب سلس خالٍ من التعقيد',
    section: TafsirLibraryTab.tadabbur,
    spineTop: Color(0xFF1B745F),
    spineBottom: Color(0xFF0F4A3C),
  ),
  'saadi': _TafsirBookMeta(
    author: 'الشيخ عبد الرحمن بن ناصر السعدي',
    styleTag: 'تربوي وإيماني',
    description: 'يربط الآيات بمعانيها الإيمانية ومقاصدها التربوية بعذوبة ويسر',
    section: TafsirLibraryTab.tadabbur,
    spineTop: Color(0xFF8C6518),
    spineBottom: Color(0xFF5D410B),
  ),
  'jalalayn': _TafsirBookMeta(
    author: 'جلال الدين المحلي وجلال الدين السيوطي',
    styleTag: 'موجز دقيق',
    description: 'تفسير كلاسيكي مكثّف يوضّح المعنى اللغوي واللفظي بأقل كلمات',
    section: TafsirLibraryTab.tadabbur,
    spineTop: Color(0xFF28584E),
    spineBottom: Color(0xFF16352F),
  ),
  'ibnkathir': _TafsirBookMeta(
    author: 'الحافظ عماد الدين إسماعيل بن كثير',
    styleTag: 'بالمأثور والأثر',
    description: 'تفسير القرآن بالقرآن والسنة النبوية وأقوال الصحابة والتابعين',
    section: TafsirLibraryTab.classical,
    spineTop: Color(0xFF1B3A5C),
    spineBottom: Color(0xFF0E2238),
  ),
  'tabari': _TafsirBookMeta(
    author: 'الإمام محمد بن جرير الطبري',
    styleTag: 'إمام المفسرين',
    description: 'جامع البيان في تأويل القرآن وأقدم موسوعات التفسير بالأسانيد',
    section: TafsirLibraryTab.classical,
    spineTop: Color(0xFF2B3E52),
    spineBottom: Color(0xFF162330),
  ),
  'qurtubi': _TafsirBookMeta(
    author: 'الإمام أبو عبد الله محمد القرطبي',
    styleTag: 'فقهي وأحكام',
    description: 'الجامع لأحكام القرآن واستنباط المسائل الفقهية واللغوية',
    section: TafsirLibraryTab.classical,
    spineTop: Color(0xFF3E3556),
    spineBottom: Color(0xFF241E36),
  ),
  'baghawi': _TafsirBookMeta(
    author: 'الإمام الحسين بن مسعود البغوي',
    styleTag: 'رواية ودراية',
    description: 'معالم التنزيل — وسطٌ متوازن بين صحة الأثر ووضوح المعنى',
    section: TafsirLibraryTab.classical,
    spineTop: Color(0xFF2D4A43),
    spineBottom: Color(0xFF192B27),
  ),
  'adwaa': _TafsirBookMeta(
    author: 'الشيخ محمد الأمين الشنقيطي',
    styleTag: 'القرآن بالقرآن',
    description: 'تحقيقات أصولية وفقهية رفيعة — يغطي حتى سورة المجادلة',
    section: TafsirLibraryTab.classical,
    spineTop: Color(0xFF6B4C24),
    spineBottom: Color(0xFF422E14),
    coverageBadge: 'تغطية ٣٧٪',
  ),
  'uthaymeen': _TafsirBookMeta(
    author: 'الشيخ محمد بن صالح العثيمين',
    styleTag: 'منهجي ومفصّل',
    description: 'استنباط الفوائد والأحكام من دروسه العلمية — أجزاء مختارة',
    section: TafsirLibraryTab.classical,
    spineTop: Color(0xFF4A5038),
    spineBottom: Color(0xFF2D3121),
    coverageBadge: 'تغطية ٥٥٪',
  ),
  'words_meanings': _TafsirBookMeta(
    author: 'بيان المفردات القرآنية',
    styleTag: 'غريب القرآن',
    description: 'توضيح سريع لمعاني الكلمات الغريبة والألفاظ الصعبة',
    section: TafsirLibraryTab.language,
    spineTop: Color(0xFF7B3E4B),
    spineBottom: Color(0xFF4E232D),
  ),
  'irab_muyassar': _TafsirBookMeta(
    author: 'إعداد ميسّر لطلاب العربية',
    styleTag: 'إعراب موجز',
    description: 'إعراب واضح ومباشر للآيات دون إطالة نحوية معقدة',
    section: TafsirLibraryTab.language,
    spineTop: Color(0xFF6F364B),
    spineBottom: Color(0xFF441F2D),
  ),
  'irab_jadwal': _TafsirBookMeta(
    author: 'الأستاذ محمود صافي',
    styleTag: 'إعراب وبلاغة',
    description: 'إعراب مفصّل لكل آية مع الصرف والبلاغة والفوائد اللغوية',
    section: TafsirLibraryTab.language,
    spineTop: Color(0xFF642B42),
    spineBottom: Color(0xFF3E1928),
  ),
  'irab_darwish': _TafsirBookMeta(
    author: 'الأستاذ محيي الدين درويش',
    styleTag: 'إعراب أدبي',
    description: 'موسوعة إعراب القرآن وبيانه بأسلوب نحوي وأدبي رفيع',
    section: TafsirLibraryTab.language,
    spineTop: Color(0xFF56253A),
    spineBottom: Color(0xFF341422),
  ),
};

const List<String> _kEditorialOrder = [
  'mukhtasar',
  'muyassar',
  'saadi',
  'jalalayn',
  'ibnkathir',
  'baghawi',
  'tabari',
  'qurtubi',
  'adwaa',
  'uthaymeen',
  'words_meanings',
  'irab_muyassar',
  'irab_jadwal',
  'irab_darwish',
];

/// مكتبة التفاسير وعلوم القرآن — تصميم تحريري حديث مستلهم من تطبيقات القرآن
/// (شريط سريع للكتب المحمّلة، بحث فوري، أقسام منهجية، وأغلفة كتب مميّزة).
class TafsirEditionPickerSheet extends ConsumerStatefulWidget {
  const TafsirEditionPickerSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const TafsirEditionPickerSheet(),
    );
  }

  @override
  ConsumerState<TafsirEditionPickerSheet> createState() =>
      _TafsirEditionPickerSheetState();
}

class _TafsirEditionPickerSheetState
    extends ConsumerState<TafsirEditionPickerSheet> {
  TafsirLibraryTab _activeTab = TafsirLibraryTab.all;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<TafsirEditionCatalogEntry> _orderedCatalog() {
    final map = {for (final e in kTafsirEditionCatalog) e.key: e};
    final result = <TafsirEditionCatalogEntry>[];
    for (final k in _kEditorialOrder) {
      final entry = map.remove(k);
      if (entry != null) result.add(entry);
    }
    result.addAll(map.values);
    return result;
  }

  bool _matchesQuery(TafsirEditionCatalogEntry entry) {
    final q = _query.trim();
    if (q.isEmpty) return true;
    final meta = _kBookMeta[entry.key];
    return entry.nameAr.contains(q) ||
        (meta?.author.contains(q) ?? false) ||
        (meta?.styleTag.contains(q) ?? false) ||
        (meta?.description.contains(q) ?? false);
  }

  Future<void> _confirmDelete(
    BuildContext context,
    TafsirEditionCatalogEntry entry,
  ) async {
    final ok = await AppConfirmationDialog.show(
      context,
      title: 'حذف ملف التفسير',
      message:
          'هل تريد حذف "${entry.nameAr}" من جهازك لتوفير مساحة؟ يمكنك إعادة تنزيله في أي وقت.',
      confirmLabel: 'حذف',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (ok == true) {
      await ref
          .read(tafsirDownloadControllerProvider.notifier)
          .deleteEdition(entry.key);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final currentEdition = ref.watch(readingTafsirEditionProvider);
    final downloadState = ref.watch(tafsirDownloadControllerProvider);
    final sheetBg = Theme.of(context).scaffoldBackgroundColor;
    final accent = themeAccent(context);
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final ordered = _orderedCatalog();
    final downloadedEntries = ordered
        .where(
          (e) =>
              downloadState.statusFor(e.key) ==
              TafsirEditionDownloadStatus.downloaded,
        )
        .toList();

    final filtered = ordered.where((e) {
      if (!_matchesQuery(e)) return false;
      final meta = _kBookMeta[e.key];
      switch (_activeTab) {
        case TafsirLibraryTab.all:
          return true;
        case TafsirLibraryTab.downloaded:
          return downloadState.statusFor(e.key) ==
              TafsirEditionDownloadStatus.downloaded;
        case TafsirLibraryTab.tadabbur:
          return meta?.section == TafsirLibraryTab.tadabbur;
        case TafsirLibraryTab.classical:
          return meta?.section == TafsirLibraryTab.classical;
        case TafsirLibraryTab.language:
          return meta?.section == TafsirLibraryTab.language;
      }
    }).toList();

    final showQuickShelf =
        _query.trim().isEmpty &&
        _activeTab == TafsirLibraryTab.all &&
        downloadedEntries.isNotEmpty;
    final showSectionedView =
        _query.trim().isEmpty && _activeTab == TafsirLibraryTab.all;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.35 : 0.45),
          width: 1.1,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. ترويسة تحريرية نظيفة بأسلوب المكتبات الحديثة
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: onSurface.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'مكتبة التفاسير وعلوم القرآن',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${toArabicDigits(downloadedEntries.length)} محمّل على جهازك من أصل ${toArabicDigits(ordered.length)} مصدراً',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: goldColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.05),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(context).pop(),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              Icons.close_rounded,
                              size: 19,
                              color: onSurface.withValues(alpha: 0.75),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // شريط البحث الفوري
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _query = v),
                    style: TextStyle(fontSize: 13.5, color: onSurface),
                    decoration: InputDecoration(
                      hintText: 'ابحث باسم التفسير أو الإمام المؤلف…',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: onSurface.withValues(alpha: 0.45),
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: goldColor,
                      ),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : AppColors.paper2,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: AppCard.border(context),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: AppCard.border(context),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: accent, width: 1.4),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. تبويبات التصفية الأفقية
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                physics: const BouncingScrollPhysics(),
                children: [
                  for (final tab in TafsirLibraryTab.values)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => setState(() => _activeTab = tab),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: _activeTab == tab
                                ? accent
                                : AppCard.surface(context),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: _activeTab == tab
                                  ? accent
                                  : AppCard.border(context),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                tab.icon,
                                size: 14,
                                color: _activeTab == tab
                                    ? Colors.white
                                    : goldColor,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                tab == TafsirLibraryTab.downloaded
                                    ? '${tab.label} (${toArabicDigits(downloadedEntries.length)})'
                                    : tab.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _activeTab == tab
                                      ? Colors.white
                                      : onSurface.withValues(alpha: 0.85),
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
            const SizedBox(height: 10),

            if (downloadState.errorMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error.withValues(
                    alpha: 0.10,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.error.withValues(
                      alpha: 0.35,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        downloadState.errorMessage!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // 3. محتوى المكتبة: رف التبديل السريع + الأقسام المنسّقة
            Flexible(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.menu_book_outlined,
                              size: 40,
                              color: onSurface.withValues(alpha: 0.25),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _activeTab == TafsirLibraryTab.downloaded
                                  ? 'لم تحمّل أي تفسير بعد — اختر كتاباً لتنزيله وقراءته بلا إنترنت'
                                  : 'لا توجد نتائج مطابقة لبحثك',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                      physics: const BouncingScrollPhysics(),
                      children: [
                        if (showQuickShelf) ...[
                          _QuickDownloadedShelf(
                            entries: downloadedEntries,
                            currentKey: currentEdition,
                            onSelect: (key) {
                              ref
                                  .read(readingTafsirEditionProvider.notifier)
                                  .set(key);
                              Navigator.of(context).pop();
                            },
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (showSectionedView) ...[
                          _buildEditorialSection(
                            context: context,
                            title: 'الميسّر والتدبّر اليومي',
                            subtitle: 'مختصرة واضحة العبارة للقراءة اليومية والتدبّر',
                            icon: Icons.spa_outlined,
                            entries: filtered
                                .where(
                                  (e) =>
                                      _kBookMeta[e.key]?.section ==
                                      TafsirLibraryTab.tadabbur,
                                )
                                .toList(),
                            currentEdition: currentEdition,
                            downloadState: downloadState,
                          ),
                          const SizedBox(height: 18),
                          _buildEditorialSection(
                            context: context,
                            title: 'أمهات التفاسير والموسوعات',
                            subtitle: 'بالمأثور وأقوال السلف والأحكام الفقهية',
                            icon: Icons.account_balance_outlined,
                            entries: filtered
                                .where(
                                  (e) =>
                                      _kBookMeta[e.key]?.section ==
                                      TafsirLibraryTab.classical,
                                )
                                .toList(),
                            currentEdition: currentEdition,
                            downloadState: downloadState,
                          ),
                          const SizedBox(height: 18),
                          _buildEditorialSection(
                            context: context,
                            title: 'علوم اللغة والإعراب والمفردات',
                            subtitle: 'معاني غريب القرآن والإعراب والبلاغة',
                            icon: Icons.translate_rounded,
                            entries: filtered
                                .where(
                                  (e) =>
                                      _kBookMeta[e.key]?.section ==
                                      TafsirLibraryTab.language,
                                )
                                .toList(),
                            currentEdition: currentEdition,
                            downloadState: downloadState,
                          ),
                        ] else ...[
                          for (var i = 0; i < filtered.length; i++) ...[
                            if (i > 0) const SizedBox(height: 10),
                            _TafsirBookCard(
                              entry: filtered[i],
                              meta: _kBookMeta[filtered[i].key],
                              isCurrent: currentEdition == filtered[i].key,
                              downloadState: downloadState,
                              onTap: () => _handleBookTap(
                                filtered[i],
                                downloadState,
                              ),
                              onCancelDownload: () => ref
                                  .read(
                                    tafsirDownloadControllerProvider.notifier,
                                  )
                                  .cancelDownload(),
                              onDelete: () =>
                                  _confirmDelete(context, filtered[i]),
                            ),
                          ],
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleBookTap(
    TafsirEditionCatalogEntry entry,
    TafsirDownloadState downloadState,
  ) {
    final status = downloadState.statusFor(entry.key);
    if (status == TafsirEditionDownloadStatus.downloaded) {
      ref.read(readingTafsirEditionProvider.notifier).set(entry.key);
      Navigator.of(context).pop();
    } else if (status != TafsirEditionDownloadStatus.downloading) {
      ref
          .read(tafsirDownloadControllerProvider.notifier)
          .downloadEdition(entry.key);
    }
  }

  Widget _buildEditorialSection({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<TafsirEditionCatalogEntry> entries,
    required String currentEdition,
    required TafsirDownloadState downloadState,
  }) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Icon(icon, size: 17, color: goldColor),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: onSurface.withValues(alpha: 0.58),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _TafsirBookCard(
            entry: entries[i],
            meta: _kBookMeta[entries[i].key],
            isCurrent: currentEdition == entries[i].key,
            downloadState: downloadState,
            onTap: () => _handleBookTap(entries[i], downloadState),
            onCancelDownload: () => ref
                .read(tafsirDownloadControllerProvider.notifier)
                .cancelDownload(),
            onDelete: () => _confirmDelete(context, entries[i]),
          ),
        ],
      ],
    );
  }
}

class _QuickDownloadedShelf extends StatelessWidget {
  const _QuickDownloadedShelf({
    required this.entries,
    required this.currentKey,
    required this.onSelect,
  });

  final List<TafsirEditionCatalogEntry> entries;
  final String currentKey;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.bookmarks_outlined, size: 15, color: goldColor),
            const SizedBox(width: 6),
            Text(
              'على جهازك — تبديل سريع',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: onSurface.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 54,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final e = entries[idx];
              final isCurrent = e.key == currentKey;
              final meta = _kBookMeta[e.key];
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onSelect(e.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? accent.withValues(alpha: isDark ? 0.24 : 0.12)
                        : AppCard.surface(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isCurrent ? accent : AppCard.border(context),
                      width: isCurrent ? 1.4 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 28,
                        decoration: BoxDecoration(
                          color: meta?.spineTop ?? accent,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            e.nameAr,
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: isCurrent ? accent : onSurface,
                            ),
                          ),
                          Text(
                            isCurrent
                                ? 'مُفعَّل الآن'
                                : (meta?.styleTag ?? 'جاهز'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isCurrent
                                  ? accent
                                  : onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TafsirBookCard extends StatelessWidget {
  const _TafsirBookCard({
    required this.entry,
    required this.meta,
    required this.isCurrent,
    required this.downloadState,
    required this.onTap,
    required this.onCancelDownload,
    required this.onDelete,
  });

  final TafsirEditionCatalogEntry entry;
  final _TafsirBookMeta? meta;
  final bool isCurrent;
  final TafsirDownloadState downloadState;
  final VoidCallback onTap;
  final VoidCallback onCancelDownload;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final status = downloadState.statusFor(entry.key);
    final isDownloaded = status == TafsirEditionDownloadStatus.downloaded;
    final isDownloading = status == TafsirEditionDownloadStatus.downloading;
    final sizeMb = toArabicDigits(
      (entry.approxDownloadBytes / (1024 * 1024)).toStringAsFixed(1),
    );
    final spineTop = meta?.spineTop ?? AppColors.green;
    final spineBottom = meta?.spineBottom ?? AppColors.greenDeep;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: isCurrent
                ? accent.withValues(alpha: isDark ? 0.14 : 0.06)
                : AppCard.surface(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isCurrent
                  ? accent
                  : AppCard.border(context),
              width: isCurrent ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // غلاف كتاب مصغّر بكعب مذهّب
              Container(
                width: 44,
                height: 60,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [spineTop, spineBottom],
                  ),
                  borderRadius: const BorderRadiusDirectional.only(
                    topStart: Radius.circular(4),
                    bottomStart: Radius.circular(4),
                    topEnd: Radius.circular(10),
                    bottomEnd: Radius.circular(10),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: spineBottom.withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    // خط كعب الكتاب
                    PositionedDirectional(
                      start: 6,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        width: 1.4,
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    // شريط ذهبي علوي
                    Positioned(
                      top: 9,
                      left: 10,
                      right: 6,
                      child: Container(
                        height: 2,
                        decoration: BoxDecoration(
                          color: AppColors.goldSoft.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                    Center(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 4),
                        child: Icon(
                          isCurrent
                              ? Icons.check_circle_rounded
                              : Icons.auto_stories_rounded,
                          size: 18,
                          color: AppColors.goldSoft,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // بيانات الكتاب
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.nameAr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: isCurrent ? accent : onSurface,
                            ),
                          ),
                        ),
                        if (meta != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: goldColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              meta!.styleTag,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: goldColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (meta != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta!.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: accent.withValues(alpha: 0.9),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        meta!.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.38,
                          color: onSurface.withValues(alpha: 0.66),
                        ),
                      ),
                    ],
                    if (meta?.coverageBadge != null ||
                        entry.coverageNote != null) ...[
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 12.5,
                            color: goldColor,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              meta?.coverageBadge != null
                                  ? '${meta!.coverageBadge} — لم يُتمّه المؤلف رحمه الله'
                                  : 'تغطية جزئية لبعض الآيات',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: goldColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // زر الإجراء / الحالة
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (isDownloading)
                    InkWell(
                      onTap: onCancelDownload,
                      borderRadius: BorderRadius.circular(18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 34,
                            height: 34,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  value: downloadState.downloadProgress > 0
                                      ? downloadState.downloadProgress
                                      : null,
                                  color: accent,
                                ),
                                Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: onSurface.withValues(alpha: 0.7),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${toArabicDigits((downloadState.downloadProgress * 100).round())}٪',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (isDownloaded) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isCurrent ? 0.18 : 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isCurrent) ...[
                            Icon(Icons.check_rounded, size: 13, color: accent),
                            const SizedBox(width: 3),
                          ],
                          Text(
                            isCurrent ? 'مُفعَّل' : 'اختيار',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isCurrent && !entry.embedded) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: onDelete,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: onSurface.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                    ],
                  ] else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: goldColor.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: goldColor.withValues(alpha: 0.42),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cloud_download_outlined,
                            size: 15,
                            color: goldColor,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$sizeMb م.ب',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: goldColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

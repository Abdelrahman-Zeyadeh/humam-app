import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/tafsir_edition_catalog.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../mushaf_settings.dart' show readingTafsirEditionProvider;
import '../tafsir_download_service.dart';

/// الفئات المنظمة لكتب التفسير
enum TafsirCategoryFilter {
  all('الكل'),
  mukhtasar('المختصرات'),
  mutawassit('المتوسطات'),
  tiwal('المطولات'),
  irab('اللغويات والإعراب');

  const TafsirCategoryFilter(this.label);
  final String label;
}

/// نافذة اختيار كتب التفسير بتصميم المكتبة الأندلسية (الزمرد والذهب العتيق)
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
  TafsirCategoryFilter _selectedCategory = TafsirCategoryFilter.all;

  static const Map<String, String> _editionDescriptions = {
    'mukhtasar': 'صياغة معاصرة ميسرة للقراءة السريعة',
    'jalalayn': 'تفسير دقيق وموجز لألفاظ القرآن الكريم',
    'muyassar': 'ألفاظ واضحة أعدها نخبة من العلماء',
    'saadi': 'معانٍ إيمانية وتربوية ميسرة وخالية من الحشو',
    'adwaa': 'بيان القرآن بالقرآن والأحكام الفقهية',
    'baghawi': 'تفسير أهل السنة الجامع بين الرواية والدراية',
    'uthaymeen': 'شرح منهجي مفصل ومفرغ من دروس الشيخ',
    'ibnkathir': 'أشهر كتب التفسير بالمأثور والأحاديث النبوية',
    'tabari': 'إمام المفسرين وجامع الآثار وأقوال السلف',
    'qurtubi': 'الجامع لأحكام القرآن والفقه والاستنباط',
    'irab_jadwal': 'إعراب مفصل لكل آية مع الصرف والبلاغة',
    'irab_darwish': 'إعراب القرآن وبيانه بأسلوب أدبي رفيع',
    'irab_muyassar': 'إعراب موجز وسهل لطلاب العلم',
    'words_meanings': 'بيان مفردات غريب القرآن والألفاظ الصعبة',
  };

  List<TafsirEditionCatalogEntry> _filteredEntries() {
    final all = kTafsirEditionCatalog;
    switch (_selectedCategory) {
      case TafsirCategoryFilter.all:
        return all;
      case TafsirCategoryFilter.mukhtasar:
        return all
            .where((e) =>
                e.key == 'mukhtasar' ||
                e.key == 'jalalayn' ||
                e.key == 'muyassar')
            .toList();
      case TafsirCategoryFilter.mutawassit:
        return all
            .where((e) =>
                e.key == 'saadi' || e.key == 'adwaa' || e.key == 'baghawi')
            .toList();
      case TafsirCategoryFilter.tiwal:
        return all
            .where((e) =>
                e.key == 'uthaymeen' ||
                e.key == 'ibnkathir' ||
                e.key == 'tabari' ||
                e.key == 'qurtubi')
            .toList();
      case TafsirCategoryFilter.irab:
        return all
            .where((e) => e.category == 'irab' || e.category == 'words')
            .toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final currentEdition = ref.watch(readingTafsirEditionProvider);
    final downloadState = ref.watch(tafsirDownloadControllerProvider);
    final filtered = _filteredEntries();
    final sheetBg = Theme.of(context).scaffoldBackgroundColor;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.80,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.45),
          width: 1.2,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. ترويسة المكتبة الأندلسية المتدرجة
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: isDark
                      ? const [Color(0xFF15382E), Color(0xFF0B1F19)]
                      : const [Color(0xFF135B4C), Color(0xFF0A3A2F)],
                ),
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.gold.withValues(alpha: 0.50),
                    width: 1.2,
                  ),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.goldSoft.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.goldSoft.withValues(alpha: 0.65),
                            width: 1.2,
                          ),
                        ),
                        child: const Icon(
                          Icons.auto_stories_rounded,
                          color: AppColors.goldSoft,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'مكتبة التفاسير المعتمدة',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'اختر كتاب التفسير أو الإعراب المصاحب للتلاوة',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.goldSoft.withValues(
                                  alpha: 0.90,
                                ),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(context).pop(),
                          child: const Padding(
                            padding: EdgeInsets.all(7),
                            child: Icon(
                              Icons.close_rounded,
                              size: 19,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 2. شريط التصنيفات المخصص بأسلوب ذهبي أندلسي (بديل الشرائح التقليدية)
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                physics: const BouncingScrollPhysics(),
                children: [
                  for (final cat in TafsirCategoryFilter.values)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 7),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(19),
                        onTap: () => setState(() => _selectedCategory = cat),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedCategory == cat
                                ? (isDark
                                      ? AppColors.goldOnDark
                                      : AppColors.green)
                                : AppCard.surface(context),
                            borderRadius: BorderRadius.circular(19),
                            border: Border.all(
                              color: _selectedCategory == cat
                                  ? AppColors.gold
                                  : AppColors.gold.withValues(alpha: 0.35),
                              width: _selectedCategory == cat ? 1.3 : 1.0,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              cat.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _selectedCategory == cat
                                    ? (isDark
                                          ? AppColors.bgDark
                                          : Colors.white)
                                    : onSurface.withValues(alpha: 0.85),
                              ),
                            ),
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
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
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

            // 3. قائمة الكتب الفخمة بإطارات ذهبية
            Flexible(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final entry = filtered[index];
                  final isCurrent = currentEdition == entry.key;
                  final status = downloadState.statusFor(entry.key);
                  final isDownloaded =
                      status == TafsirEditionDownloadStatus.downloaded;
                  final isDownloading =
                      status == TafsirEditionDownloadStatus.downloading;
                  final desc = _editionDescriptions[entry.key] ?? '';
                  final sizeMb = toArabicDigits(
                    (entry.approxDownloadBytes / (1024 * 1024))
                        .toStringAsFixed(1),
                  );

                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        if (isDownloaded) {
                          ref
                              .read(readingTafsirEditionProvider.notifier)
                              .set(entry.key);
                          Navigator.of(context).pop();
                        } else if (!isDownloading) {
                          ref
                              .read(tafsirDownloadControllerProvider.notifier)
                              .downloadEdition(entry.key);
                        }
                      },
                      borderRadius: BorderRadius.circular(18),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          gradient: isCurrent
                              ? LinearGradient(
                                  begin: AlignmentDirectional.topStart,
                                  end: AlignmentDirectional.bottomEnd,
                                  colors: isDark
                                      ? const [
                                          Color(0xFF1B3A30),
                                          Color(0xFF132922),
                                        ]
                                      : const [
                                          Color(0xFFEAF5F0),
                                          Color(0xFFFDF8EB),
                                        ],
                                )
                              : null,
                          color: isCurrent ? null : AppCard.surface(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isCurrent
                                ? AppColors.gold
                                : AppColors.gold.withValues(
                                    alpha: isDark ? 0.25 : 0.34,
                                  ),
                            width: isCurrent ? 1.5 : 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.goldDeep.withValues(
                                alpha: isDark ? 0.16 : 0.05,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            // كعب الكتاب المزخرف
                            Container(
                              width: 44,
                              height: 50,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: isCurrent
                                      ? const [
                                          AppColors.green,
                                          AppColors.greenDeep,
                                        ]
                                      : isDark
                                      ? const [
                                          Color(0xFF282419),
                                          Color(0xFF1D1A12),
                                        ]
                                      : const [
                                          Color(0xFFF6ECD4),
                                          Color(0xFFEADAB4),
                                        ],
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.gold.withValues(
                                    alpha: isCurrent ? 0.9 : 0.55,
                                  ),
                                ),
                              ),
                              child: Icon(
                                isCurrent
                                    ? Icons.check_circle_rounded
                                    : Icons.menu_book_rounded,
                                color: isCurrent
                                    ? AppColors.goldSoft
                                    : goldColor,
                                size: 21,
                              ),
                            ),
                            const SizedBox(width: 12),

                            // اسم ووصف الكتاب
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          entry.nameAr,
                                          style: TextStyle(
                                            fontFamily: 'Amiri',
                                            fontSize: 16.5,
                                            fontWeight: FontWeight.w800,
                                            color: isCurrent
                                                ? (isDark
                                                      ? AppColors.goldSoft
                                                      : AppColors.green)
                                                : onSurface,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (isCurrent) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.gold.withValues(
                                              alpha: 0.18,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: AppColors.gold.withValues(
                                                alpha: 0.45,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            'المعتمد',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: goldColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (desc.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      desc,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w500,
                                        color: onSurface.withValues(alpha: 0.68),
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                  if (entry.coverageNote != null) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      'تغطية جزئية لبعض الآيات',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: goldColor,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            const SizedBox(width: 10),

                            // حالة التحميل / الجاهزية
                            if (isDownloading)
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.6,
                                  value: downloadState.downloadProgress > 0
                                      ? downloadState.downloadProgress
                                      : null,
                                  color: goldColor,
                                ),
                              )
                            else if (isDownloaded)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: (isDark
                                          ? AppColors.greenOnDark
                                          : AppColors.green)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  isCurrent ? 'مفعل' : 'جاهز',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? AppColors.greenOnDark
                                        : AppColors.green,
                                  ),
                                ),
                              )
                            else
                              InkWell(
                                onTap: () {
                                  ref
                                      .read(
                                        tafsirDownloadControllerProvider
                                            .notifier,
                                      )
                                      .downloadEdition(entry.key);
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: goldColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: goldColor.withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.download_rounded,
                                        size: 14,
                                        color: goldColor,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '$sizeMb م.ب',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: goldColor,
                                        ),
                                      ),
                                    ],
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
            ),
          ],
        ),
      ),
    );
  }
}

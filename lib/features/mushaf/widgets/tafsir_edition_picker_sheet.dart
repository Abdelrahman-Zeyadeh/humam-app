import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/tafsir_edition_catalog.dart';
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

/// شيت اختيار كتب التفسير المنظم والمبسّط (المعتمد)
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
    'jalalayn': 'تفسير دقيق وموجز لألفاظ القرآن',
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

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            // مقبض السحب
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

            // ترويسة الشيت
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.green.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.menu_book_rounded,
                          color: AppColors.green,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'اختيار كتاب التفسير',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // شريط الفئات (الموجزة / المتوسطة / المطولة / الإعراب)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (final cat in TafsirCategoryFilter.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Text(cat.label),
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _selectedCategory == cat
                              ? Colors.white
                              : onSurface.withValues(alpha: 0.75),
                        ),
                        selected: _selectedCategory == cat,
                        selectedColor: AppColors.green,
                        backgroundColor: isDark
                            ? AppCard.surface(context)
                            : AppColors.paper2,
                        side: BorderSide(
                          color: _selectedCategory == cat
                              ? AppColors.green
                              : AppCard.border(context),
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _selectedCategory = cat);
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 8),
            const Divider(height: 1),

            // شريط خطأ التحميل إن حدث
            if (downloadState.errorMessage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded,
                        size: 16, color: Theme.of(context).colorScheme.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        downloadState.errorMessage!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // قائمة كتب التفسير
            Flexible(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final entry = filtered[index];
                  final isCurrent = currentEdition == entry.key;
                  final status = downloadState.statusFor(entry.key);
                  final isDownloaded =
                      status == TafsirEditionDownloadStatus.downloaded;
                  final isDownloading =
                      status == TafsirEditionDownloadStatus.downloading;
                  final desc = _editionDescriptions[entry.key] ?? '';
                  final sizeMb =
                      (entry.approxDownloadBytes / (1024 * 1024)).toStringAsFixed(1);

                  return InkWell(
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
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? (isDark
                                ? AppColors.green.withValues(alpha: 0.22)
                                : const Color(0xFFE7F3EE))
                            : AppCard.surface(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isCurrent
                              ? AppColors.green
                              : AppCard.border(context).withValues(alpha: 0.8),
                          width: isCurrent ? 1.5 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          // أيقونة حالة التحديد
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? AppColors.green
                                  : (isDark
                                      ? AppColors.surface2Dark
                                      : AppColors.goldPale),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isCurrent
                                  ? Icons.check_rounded
                                  : Icons.menu_book_rounded,
                              color: isCurrent
                                  ? Colors.white
                                  : (isDark
                                      ? const Color(0xFFA9B8AF)
                                      : const Color(0xFF6F7E75)),
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 12),

                          // اسم ووصف التفسير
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
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: isCurrent
                                              ? (isDark
                                                  ? AppColors.greenOnDark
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
                                            horizontal: 6, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: AppColors.green
                                              .withValues(alpha: 0.15),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'المعتمد',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: isDark
                                                ? AppColors.greenOnDark
                                                : AppColors.green,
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
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: onSurface.withValues(alpha: 0.6),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                                if (entry.coverageNote != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'تغطية جزئية للقرآن',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? AppColors.goldOnDark
                                          : AppColors.goldDeep,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          const SizedBox(width: 8),

                          // زر وزر حالة التنزيل
                          if (isDownloading)
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                value: downloadState.downloadProgress > 0
                                    ? downloadState.downloadProgress
                                    : null,
                                color: AppColors.green,
                              ),
                            )
                          else if (isDownloaded)
                            Icon(
                              Icons.check_circle_rounded,
                              color: isDark
                                  ? AppColors.greenOnDark
                                  : AppColors.green,
                              size: 20,
                            )
                          else
                            InkWell(
                              onTap: () {
                                ref
                                    .read(
                                        tafsirDownloadControllerProvider.notifier)
                                    .downloadEdition(entry.key);
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.green.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color:
                                        AppColors.green.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.download_rounded,
                                      size: 14,
                                      color: AppColors.green,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$sizeMb م.ب',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.green,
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
            ),
          ],
        ),
      ),
    );
  }
}

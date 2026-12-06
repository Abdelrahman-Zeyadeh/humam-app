import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/text/arabic_normalizer.dart' show normalizeArabicSearch;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/soft_ui.dart';
import 'ayah_share_format.dart';
import 'ayah_share_theme.dart';

/// نافذة اختيار كتاب التفسير المرافق للآية/الآيات المشتركة (ورقة سفلية ناعمة).
void showAyahShareTafsirDialog(
  BuildContext context, {
  required String selectedKey,
  required ValueChanged<String> onSelected,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final onSurface = Theme.of(ctx).colorScheme.onSurface;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppCard.border(ctx),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'اختر التفسير المرافق للبطاقة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
              const SizedBox(height: 10),
              for (final entry in [
                ('none', 'بدون تفسير', 'عرض النص القرآني الكريم فقط'),
                ('mukhtasar', 'المختصر في التفسير', 'صياغة ميسرة وواضحة'),
                ('saadi', 'تفسير السعدي', 'تيسير الكريم الرحمن'),
                ('muyassar', 'التفسير الميسر', 'مجمع الملك فهد لطباعة المصحف الشريف'),
                ('jalalayn', 'تفسير الجلالين', 'للإمامين المحلي والسيوطي'),
                ('en_sahih', 'English', 'Sahih International Translation'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: selectedKey == entry.$1
                            ? AyahShareColors.primaryGreen
                            : AppCard.border(ctx),
                      ),
                    ),
                    tileColor: selectedKey == entry.$1
                        ? AyahShareColors.primaryGreen.withValues(alpha: 0.1)
                        : AppCard.surface(ctx),
                    leading: Icon(
                      selectedKey == entry.$1
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked,
                      color: selectedKey == entry.$1
                          ? AyahShareColors.primaryGreen
                          : onSurface.withValues(alpha: 0.4),
                    ),
                    title: Text(
                      entry.$2,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: onSurface,
                      ),
                    ),
                    subtitle: Text(
                      entry.$3,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                    onTap: () {
                      onSelected(entry.$1);
                      Navigator.pop(ctx);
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

/// نافذة اختيار السورة بخط Amiri لأسماء السور وتباين كامل للوضع الداكن والفاتح.
void showAyahShareSurahPicker(
  BuildContext context,
  WidgetRef ref, {
  required int currentSurahId,
  required ValueChanged<int> onSurahSelected,
}) {
  final surahsAsync = ref.read(allSurahsProvider);
  surahsAsync.whenData((surahs) {
    final searchCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final onSurface = Theme.of(ctx).colorScheme.onSurface;
            final norm = normalizeArabicSearch(query);
            final filtered = norm.isEmpty
                ? surahs
                : surahs
                      .where(
                        (s) =>
                            normalizeArabicSearch(s.nameArPlain).contains(norm) ||
                            normalizeArabicSearch(s.nameAr).contains(norm),
                      )
                      .toList();

            return SafeArea(
              child: DraggableScrollableSheet(
                initialChildSize: 0.78,
                minChildSize: 0.5,
                maxChildSize: 0.92,
                expand: false,
                builder: (ctx, scrollCtrl) => Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppCard.border(ctx),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'اختر السورة',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SoftSearchField(
                      controller: searchCtrl,
                      hint: 'ابحث باسم السورة…',
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      onChanged: (v) => setSheetState(() => query = v.trim()),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (ctx, i) {
                          final s = filtered[i];
                          final isSel = s.id == currentSurahId;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? AyahShareColors.primaryGreen.withValues(
                                      alpha: 0.12,
                                    )
                                  : AppCard.surface(ctx),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSel
                                    ? AyahShareColors.primaryGreen
                                    : AppCard.border(ctx),
                              ),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: isSel
                                    ? AyahShareColors.primaryGreen
                                    : AppColors.gold.withValues(alpha: 0.16),
                                child: Text(
                                  toArabicDigits(s.id),
                                  style: TextStyle(
                                    color: isSel
                                        ? Colors.white
                                        : AppColors.goldDeep,
                                    fontFamily: 'Amiri',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              title: Text(
                                s.nameAr,
                                style: TextStyle(
                                  fontFamily: 'Amiri',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 17,
                                  color: onSurface,
                                ),
                              ),
                              subtitle: Text(
                                '${toArabicDigits(s.ayahCount)} آية · ${s.revelationPlace == 'makkah' ? 'مكية' : 'مدنية'}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                onSurahSelected(s.id);
                              },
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
      },
    ).whenComplete(searchCtrl.dispose);
  });
}

/// نافذة البحث عن آية (بداية أو نهاية نطاق المشاركة) — ورقة سفلية أنيقة بدون تسريب المتحكم.
void showAyahShareSearchPicker(
  BuildContext context, {
  required bool isFrom,
  required List<Ayah> ayahs,
  required int fromAyah,
  required int toAyah,
  required void Function(int newFromAyah, int newToAyah) onRangeChanged,
}) {
  final searchCtrl = TextEditingController();
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      String searchQuery = '';
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final onSurface = Theme.of(ctx).colorScheme.onSurface;
          final normQ = normalizeArabicSearch(searchQuery);
          final filtered = ayahs.where((a) {
            if (searchQuery.isEmpty) return true;
            return a.ayah.toString().contains(searchQuery) ||
                toArabicDigits(a.ayah).contains(searchQuery) ||
                normalizeArabicSearch(a.textUthmani).contains(normQ);
          }).toList();

          return SafeArea(
            child: FractionallySizedBox(
              heightFactor: 0.78,
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppCard.border(ctx),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isFrom ? 'اختر آية البداية' : 'اختر آية النهاية',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SoftSearchField(
                    controller: searchCtrl,
                    hint: 'ابحث برقم الآية أو كلماتها…',
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    onChanged: (val) =>
                        setSheetState(() => searchQuery = val.trim()),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final a = filtered[i];
                        final isSel = isFrom ? a.ayah == fromAyah : a.ayah == toAyah;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: isSel
                                  ? AyahShareColors.primaryGreen
                                  : AppCard.border(ctx),
                              width: isSel ? 1.5 : 1.0,
                            ),
                          ),
                          tileColor: isSel
                              ? AyahShareColors.primaryGreen.withValues(
                                  alpha: 0.12,
                                )
                              : AppCard.surface(ctx),
                          leading: CircleAvatar(
                            backgroundColor: isSel
                                ? AyahShareColors.primaryGreen
                                : AppColors.tealSoft,
                            child: Text(
                              toArabicDigits(a.ayah),
                              style: TextStyle(
                                color: isSel
                                    ? Colors.white
                                    : AyahShareColors.primaryGreen,
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          title: Text(
                            a.textUthmani,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'AmiriQuran',
                              fontSize: 15.5,
                              color: onSurface,
                            ),
                          ),
                          onTap: () {
                            var newFrom = fromAyah;
                            var newTo = toAyah;
                            if (isFrom) {
                              newFrom = a.ayah;
                              if (newTo < newFrom) newTo = newFrom;
                            } else {
                              newTo = a.ayah;
                              if (newFrom > newTo) newFrom = newTo;
                            }
                            onRangeChanged(newFrom, newTo);
                            Navigator.pop(ctx);
                          },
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
    },
  ).whenComplete(searchCtrl.dispose);
}

/// نافذة اختيار رقم صفحة المصحف للمشاركة كصفحة كاملة (١ - ٦٠٤) مع تفريغ المتحكم.
void showAyahSharePagePicker(
  BuildContext context, {
  required int currentPage,
  required ValueChanged<int> onPageSelected,
}) {
  final controller = TextEditingController(text: '$currentPage');
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      int tempPage = currentPage;
      final onSurface = Theme.of(ctx).colorScheme.onSurface;
      return StatefulBuilder(
        builder: (ctx, setDlgState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppCard.border(ctx),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'اختر صفحة المصحف',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'الصفحة السابقة',
                        icon: const Icon(Icons.remove),
                        onPressed: tempPage > 1
                            ? () {
                                setDlgState(() {
                                  tempPage--;
                                  controller.text = '$tempPage';
                                });
                              }
                            : null,
                      ),
                      const SizedBox(width: 14),
                      SizedBox(
                        width: 96,
                        child: TextField(
                          controller: controller,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (val) {
                            final parsed = int.tryParse(val);
                            if (parsed != null && parsed >= 1 && parsed <= 604) {
                              setDlgState(() => tempPage = parsed);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      IconButton.filledTonal(
                        tooltip: 'الصفحة التالية',
                        icon: const Icon(Icons.add),
                        onPressed: tempPage < 604
                            ? () {
                                setDlgState(() {
                                  tempPage++;
                                  controller.text = '$tempPage';
                                });
                              }
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'من صفحة ١ إلى ٦٠٤',
                    style: TextStyle(
                      fontSize: 12,
                      color: onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppPrimaryButton(
                    label: 'تأكيد اختيار الصفحة',
                    onPressed: () {
                      final p = int.tryParse(controller.text) ?? tempPage;
                      if (p >= 1 && p <= 604) {
                        onPageSelected(p);
                      }
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  ).whenComplete(controller.dispose);
}

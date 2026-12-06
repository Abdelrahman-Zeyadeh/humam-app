import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show BookmarkTypes;
import '../../core/text/arabic_normalizer.dart'
    show stripQuranicMarksForDisplay;
import '../../core/theme/app_colors.dart';
import 'ayah_actions_sheet.dart' show kMarkerMeta;
import 'mushaf_screen.dart';

final _bookmarkedAyahsProvider = FutureProvider<List<Ayah>>((ref) async {
  ref.watch(bookmarkVersionProvider);
  final ids = ref.watch(userPrefsProvider).bookmarkedAyahIds;
  final repo = ref.watch(quranRepositoryProvider);
  final ayahs = await Future.wait(ids.map(repo.ayahById));
  ayahs.sort((a, b) => a.id.compareTo(b.id));
  return ayahs;
});

/// آية + اسم سورتها لفاصلة نوع واحد (`null` لو ما ضُبطت بعد) — راجع
/// `BookmarkTypes`.
final _markerAyahProvider =
    FutureProvider.family<({Ayah ayah, String surahName})?, String>((
      ref,
      type,
    ) async {
      ref.watch(activityBookmarkVersionProvider);
      final ayahId = ref.watch(userPrefsProvider).activityBookmarkAyah(type);
      if (ayahId == null) return null;
      final repo = ref.watch(quranRepositoryProvider);
      final ayah = await repo.ayahById(ayahId);
      final surah = await repo.surahById(ayah.surah);
      return (ayah: ayah, surahName: surah.nameArPlain);
    });

/// كل آيات نوع تصنيف ملوَّن واحد (`AyahColorTags`) — بخلاف
/// [_markerAyahProvider] (آية واحدة فقط)، عدد غير محدود مرتَّب بمعرّف
/// الآية.
final _colorTaggedAyahsProvider = FutureProvider.family<List<Ayah>, String>((
  ref,
  type,
) async {
  ref.watch(ayahColorTagVersionProvider);
  final ids = ref.watch(userPrefsProvider).ayahColorTagsFor(type);
  final repo = ref.watch(quranRepositoryProvider);
  final ayahs = await Future.wait(ids.map(repo.ayahById));
  ayahs.sort((a, b) => a.id.compareTo(b.id));
  return ayahs;
});

/// شاشتان بشاشة واحدة: **الفواصل** (٤ فتحات أحادية بنمط المحراب الحريري المذهب — راجع [BookmarkTypes]،
/// كل نوع فاصلة واحدة فقط بأي لحظة، تُضبَط من شيت إجراءات الآية) فوق
/// **العلامات المرجعية** الحرّة القديمة (عدد غير محدود).
class BookmarksScreen extends ConsumerWidget {
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ayahsAsync = ref.watch(_bookmarkedAyahsProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'العلامات والفواصل المرجعية',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 3.5,
                  height: 16,
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'فواصل المصحف الشريف',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: onSurface.withValues(alpha: 0.85),
                  ),
                ),
                const Spacer(),
                Text(
                  '٤ فواصل مذهبة',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
          for (final type in BookmarkTypes.all)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              child: _MarkerRow(type: type),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 4),
            child: Row(
              children: [
                Container(
                  width: 3.5,
                  height: 16,
                  decoration: BoxDecoration(
                    color: AppColors.emeraldPrimary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'التصنيف الملوَّن للآيات',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: onSurface.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(
              'كل تصنيف يسع أي عدد من الآيات (اضغط مطوّلاً على آية بالمصحف ثم "تصنيف وتلوين الآية")',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11.5,
                color: onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
          for (final type in BookmarkTypes.all)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: _ColorTagSection(type: type),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 3.5,
                  height: 16,
                  decoration: BoxDecoration(
                    color: themeAccent(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'العلامات المرجعية الحرة',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: onSurface.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          ayahsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('تعذّر تحميل العلامات')),
            ),
            data: (ayahs) {
              if (ayahs.isEmpty) {
                return Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  padding: const EdgeInsets.symmetric(
                    vertical: 28,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF16202E)
                        : Colors.black.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (isDark ? AppColors.lineDark : AppColors.line)
                          .withValues(alpha: 0.5),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      'ما في علامات مرجعية بعد — اضغط مطوّلاً على أي كلمة بالمصحف لإضافتها',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: onSurface.withValues(alpha: 0.6),
                        fontSize: 13,
                      ),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final a in ayahs)
                    Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF16202E)
                            : AppColors.paper,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.gold.withValues(
                            alpha: isDark ? 0.3 : 0.25,
                          ),
                          width: 1.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.2 : 0.03,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    MushafScreen(initialPage: a.page),
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: themeAccent(
                                          context,
                                        ).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: themeAccent(
                                            context,
                                          ).withValues(alpha: 0.3),
                                        ),
                                      ),
                                      child: Text(
                                        'سورة ${a.surah} · آية ${a.ayah}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: themeAccent(context),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: onSurface.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        'ص ${a.page}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: onSurface.withValues(
                                            alpha: 0.7,
                                          ),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.bookmark_remove_outlined,
                                        size: 20,
                                      ),
                                      tooltip: 'إزالة',
                                      color: onSurface.withValues(alpha: 0.55),
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () async {
                                        await ref
                                            .read(userPrefsProvider)
                                            .toggleBookmark(a.id);
                                        ref
                                            .read(
                                              bookmarkVersionProvider.notifier,
                                            )
                                            .bump();
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  stripQuranicMarksForDisplay(a.textUthmani),
                                  textDirection: TextDirection.rtl,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'AmiriQuran',
                                    color: onSurface,
                                    fontSize: 16.5,
                                    height: 1.85,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// بطاقة فاصلة بنمط "المحراب الحريري المذهب" (Gilded Silk Mihrab Ribbon)
/// زوايا غير متماثلة + إطار شعري مذهب + كبسولة السورة والآية والصفحة.
class _MarkerRow extends ConsumerWidget {
  const _MarkerRow({required this.type});
  final String type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final markerAsync = ref.watch(_markerAyahProvider(type));
    final meta = kMarkerMeta[type]!;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return markerAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => const SizedBox.shrink(),
      data: (marker) {
        final isSet = marker != null;
        final ribbonRadius = const BorderRadius.only(
          topRight: Radius.circular(20),
          bottomLeft: Radius.circular(20),
          topLeft: Radius.circular(8),
          bottomRight: Radius.circular(8),
        );

        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                meta.color.withValues(alpha: isDark ? 0.22 : 0.09),
                isDark ? const Color(0xFF16202E) : Colors.white,
              ],
            ),
            borderRadius: ribbonRadius,
            border: Border.all(
              color: isSet
                  ? AppColors.gold.withValues(alpha: isDark ? 0.45 : 0.4)
                  : (isDark ? AppColors.lineDark : AppColors.line).withValues(
                      alpha: 0.6,
                    ),
              width: isSet ? 1.2 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: ribbonRadius,
            child: InkWell(
              borderRadius: ribbonRadius,
              onTap: isSet
                  ? () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              MushafScreen(initialPage: marker.ayah.page),
                        ),
                      );
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: isSet
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: meta.color.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: meta.color.withValues(alpha: 0.4),
                                    width: 1.0,
                                  ),
                                ),
                                child: Icon(
                                  meta.icon,
                                  size: 20,
                                  color: meta.color,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Row(
                                  children: [
                                    Text(
                                      'فاصلة ${meta.label}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.gold.withValues(
                                          alpha: 0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppColors.gold.withValues(
                                            alpha: 0.35,
                                          ),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: const Text(
                                        'مضبوطة',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.goldDeep,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.redAccent,
                                  size: 19,
                                ),
                                tooltip: 'مسح الفاصلة',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () async {
                                  HapticFeedback.lightImpact();
                                  await ref
                                      .read(userPrefsProvider)
                                      .clearActivityBookmark(type);
                                  ref
                                      .read(
                                        activityBookmarkVersionProvider
                                            .notifier,
                                      )
                                      .bump();
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1B283A)
                                  : AppColors.paper,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.gold.withValues(
                                  alpha: isDark ? 0.25 : 0.2,
                                ),
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              stripQuranicMarksForDisplay(
                                marker.ayah.textUthmani,
                              ),
                              textDirection: TextDirection.rtl,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'AmiriQuran',
                                color: onSurface,
                                fontSize: 15.5,
                                height: 1.85,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: meta.color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${marker.surahName} · آية ${marker.ayah.ayah}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: meta.color,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: onSurface.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'ص ${marker.ayah.page}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: onSurface.withValues(alpha: 0.7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: (isDark ? Colors.white : Colors.black)
                                  .withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    (isDark
                                            ? AppColors.lineDark
                                            : AppColors.line)
                                        .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Icon(
                              meta.icon,
                              size: 20,
                              color: onSurface.withValues(alpha: 0.35),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'فاصلة ${meta.label}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                    color: onSurface.withValues(alpha: 0.95),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'غير مضبوطة بعد — اضغط مطوّلاً على آية بالمصحف لتعيينها',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: onSurface.withValues(alpha: 0.7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// قسم قابل للطي (ExpansionTile) لآيات نوع تصنيف واحد — بتصميم فاخر
class _ColorTagSection extends ConsumerWidget {
  const _ColorTagSection({required this.type});
  final String type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ayahsAsync = ref.watch(_colorTaggedAyahsProvider(type));
    final meta = kMarkerMeta[type]!;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ayahsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => const SizedBox.shrink(),
      data: (ayahs) {
        if (ayahs.isEmpty) return const SizedBox.shrink();
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF16202E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: meta.color.withValues(alpha: 0.3),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: meta.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: meta.color.withValues(alpha: 0.35)),
                ),
                child: Icon(meta.icon, size: 19, color: meta.color),
              ),
              title: Text(
                '${meta.label} (${ayahs.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              children: [
                for (final a in ayahs)
                  Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B283A) : AppColors.paper,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (isDark ? AppColors.lineDark : AppColors.line)
                            .withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: meta.color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'سورة ${a.surah} · آية ${a.ayah} · ص ${a.page}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: meta.color,
                                ),
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                color: meta.color,
                                size: 18,
                              ),
                              tooltip: 'إزالة التصنيف',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () async {
                                HapticFeedback.lightImpact();
                                await ref
                                    .read(userPrefsProvider)
                                    .toggleAyahColorTag(type, a.id);
                                ref
                                    .read(ayahColorTagVersionProvider.notifier)
                                    .bump();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    MushafScreen(initialPage: a.page),
                              ),
                            );
                          },
                          child: Text(
                            stripQuranicMarksForDisplay(a.textUthmani),
                            textDirection: TextDirection.rtl,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'AmiriQuran',
                              color: onSurface,
                              fontSize: 15,
                              height: 1.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }
}

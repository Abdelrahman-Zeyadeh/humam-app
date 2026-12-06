import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/quran_repository.dart' show SimilarAyahResult;
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show BookmarkTypes;
import '../../core/text/arabic_normalizer.dart'
    show stripQuranicMarksForDisplay, sanitizeSurahNameForDisplay;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/text/time_format.dart';
import '../audio/quran_audio_controller.dart'
    show RepeatOption, quranAudioControllerProvider;
import '../audio/ui/detailed_audio_sheet.dart';
import '../shell/root_shell.dart' show rootTabIndexProvider;
import 'ayah_share_sheet.dart';
import 'ayah_text_view_screen.dart';
import '../../core/data/quran/gharib_quran_data.dart';
import '../../core/data/quran/tafsir_edition_catalog.dart';
import 'mushaf_settings.dart'
    show mushafJumpRequestProvider, readingTafsirEditionProvider;
import 'widgets/tafsir_edition_picker_sheet.dart';

const Map<String, ({String label, Color color, IconData icon})> kMarkerMeta = {
  BookmarkTypes.reading: (
    label: 'تلاوة',
    color: AppColors.blue,
    icon: Icons.menu_book_outlined,
  ),
  BookmarkTypes.hifz: (
    label: 'حفظ',
    color: AppColors.purple,
    icon: Icons.school_outlined,
  ),
  BookmarkTypes.review: (
    label: 'مراجعة',
    color: AppColors.tealDeep,
    icon: Icons.refresh,
  ),
  BookmarkTypes.tadabbur: (
    label: 'تدبر',
    color: AppColors.goldDeep,
    icon: Icons.auto_stories_outlined,
  ),
};

final _ayahByIdProvider = FutureProvider.family<Ayah, int>((ref, ayahId) {
  return ref.watch(quranRepositoryProvider).ayahById(ayahId);
});

final _surahByIdProvider = FutureProvider.family<Surah, int>((ref, surahId) {
  return ref.watch(quranRepositoryProvider).surahById(surahId);
});

final _similarAyahsProvider =
    FutureProvider.family<List<SimilarAyahResult>, int>((ref, ayahId) {
      return ref.watch(quranRepositoryProvider).similarAyahsFor(ayahId);
    });

final _noteProvider = FutureProvider.family<String?, int>((ref, ayahId) {
  ref.watch(ayahNoteVersionProvider);
  return ref.watch(userPrefsProvider).noteForAyah(ayahId);
});

/// شيت سفلي متطور لخدمات الآية (مطابق لصور التصميم الحديثة)
class AyahActionsSheet extends ConsumerStatefulWidget {
  const AyahActionsSheet({super.key, required this.ayahId});
  final int ayahId;

  static Future<void> show(BuildContext context, int ayahId) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => AyahActionsSheet(ayahId: ayahId),
    );
  }

  @override
  ConsumerState<AyahActionsSheet> createState() => _AyahActionsSheetState();
}

enum _AyahSheetView {
  main,
  bookmark,
  colorTags,
  note,
  similarAyahs,
  gharibWords,
  tafsir,
}

class _AyahActionsSheetState extends ConsumerState<AyahActionsSheet> {
  late int _currentAyahId = widget.ayahId;
  _AyahSheetView _activeView = _AyahSheetView.main;

  void _stepAyah(int delta) {
    final nextId = _currentAyahId + delta;
    if (nextId >= 1 && nextId <= 6236) {
      setState(() {
        _currentAyahId = nextId;
        _activeView = _AyahSheetView.main;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ayahAsync = ref.watch(_ayahByIdProvider(_currentAyahId));
    ref.watch(bookmarkVersionProvider);
    ref.watch(activityBookmarkVersionProvider);
    ref.watch(ayahColorTagVersionProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final similarAyahsAsync = ref.watch(_similarAyahsProvider(_currentAyahId));
    final similarAyahs = similarAyahsAsync.value ?? const <SimilarAyahResult>[];
    final noteAsync = ref.watch(_noteProvider(_currentAyahId));
    final hasNote = (noteAsync.value ?? '').isNotEmpty;

    final cardBg = isDark
        ? (Theme.of(context).scaffoldBackgroundColor == const Color(0xFF000000)
            ? const Color(0xFF101010)
            : AppColors.surfaceDark)
        : const Color(0xFFFAF6EC);
    final prefs = ref.watch(userPrefsProvider);
    final goldTint = isDark ? AppColors.goldOnDark : const Color(0xFF9E7B3B);

    return PopScope(
      canPop: _activeView == _AyahSheetView.main,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          setState(() => _activeView = _AyahSheetView.main);
        }
      },
      child: GestureDetector(
        onHorizontalDragEnd: _activeView == _AyahSheetView.main
            ? (details) {
                if (details.primaryVelocity != null) {
                  if (details.primaryVelocity! < -100) {
                    // سحب لليسار في العربي -> الآية التالية
                    if (_currentAyahId < 6236) _stepAyah(1);
                  } else if (details.primaryVelocity! > 100) {
                    // سحب لليمين في العربي -> الآية السابقة
                    if (_currentAyahId > 1) _stepAyah(-1);
                  }
                }
              }
            : null,
        child: ayahAsync.when(
          loading: () => const LoadingState(),
          error: (e, _) => const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('تعذّر تحميل الآية — تحقّق من توفر بيانات المصحف'),
            ),
          ),
          data: (ayah) {
            final surahAsync = ref.watch(_surahByIdProvider(ayah.surah));
            final surah = surahAsync.value;

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.58,
              ),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border(
                  top: BorderSide(
                    color: AppColors.gold.withValues(alpha: isDark ? 0.25 : 0.28),
                    width: 1,
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    // مقبض السحب
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: onSurface.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Flexible(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: _activeView == _AyahSheetView.bookmark
                            ? SingleChildScrollView(
                                key: const ValueKey('view_bookmark'),
                                child: _BookmarkPickerSheet(
                                  ayahId: ayah.id,
                                  isEmbedded: true,
                                  onComplete: () => setState(
                                    () => _activeView = _AyahSheetView.main,
                                  ),
                                ),
                              )
                            : _activeView == _AyahSheetView.colorTags
                            ? SingleChildScrollView(
                                key: const ValueKey('view_color_tags'),
                                child: _ColorTagPickerSheet(
                                  ayahId: ayah.id,
                                  isEmbedded: true,
                                  onComplete: () => setState(
                                    () => _activeView = _AyahSheetView.main,
                                  ),
                                ),
                              )
                            : _activeView == _AyahSheetView.note
                            ? SingleChildScrollView(
                                key: const ValueKey('view_note'),
                                child: _NoteSheet(
                                  ayahId: ayah.id,
                                  initialText: noteAsync.value,
                                  isEmbedded: true,
                                  onSaved: () => setState(
                                    () => _activeView = _AyahSheetView.main,
                                  ),
                                ),
                              )
                            : _activeView == _AyahSheetView.similarAyahs
                            ? _SimilarAyahsSheet(
                                similarAyahs,
                                key: const ValueKey('view_similar_ayahs'),
                                isEmbedded: true,
                                onBack: () => setState(
                                  () => _activeView = _AyahSheetView.main,
                                ),
                              )
                            : _activeView == _AyahSheetView.gharibWords
                            ? _EmbeddedGharibWordsView(
                                ayah: ayah,
                                key: const ValueKey('view_gharib_words'),
                                onBack: () => setState(
                                  () => _activeView = _AyahSheetView.main,
                                ),
                              )
                            : _activeView == _AyahSheetView.tafsir
                            ? _EmbeddedTafsirView(
                                ayah: ayah,
                                surahName: surah != null
                                    ? sanitizeSurahNameForDisplay(surah.nameAr)
                                    : '',
                                key: const ValueKey('view_tafsir'),
                                onBack: () => setState(
                                  () => _activeView = _AyahSheetView.main,
                                ),
                              )
                            : SingleChildScrollView(
                                key: const ValueKey('view_main'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // 1. الشريط العلوي مطابق للصورة المرجعية: [ سورة • آية ] — نص الآية — [ ▶ ]
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? const Color(0xFF282419)
                                                : const Color(0xFFF2E8D2),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            surah != null
                                                ? '${sanitizeSurahNameForDisplay(surah.nameAr)} • ${toArabicDigits(ayah.ayah)}'
                                                : 'الآية ${toArabicDigits(ayah.ayah)}',
                                            style: TextStyle(
                                              fontFamily: 'Amiri',
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: goldTint,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            stripQuranicMarksForDisplay(
                                              ayah.textUthmani,
                                            ),
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textDirection: TextDirection.rtl,
                                            style: TextStyle(
                                              fontFamily: 'AmiriQuran',
                                              fontSize: 16.5,
                                              color: onSurface,
                                              height: 1.55,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        InkWell(
                                          onTap: () {
                                            if (surah != null) {
                                              final nav = Navigator.of(context);
                                              final rootCtx = nav.context;
                                              nav.pop();
                                              AyahAudioQuickSheet.show(
                                                rootCtx,
                                                ayah: ayah,
                                                surah: surah,
                                              );
                                            }
                                          },
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          child: Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? const Color(0xFF282419)
                                                  : const Color(0xFFF2E8D2),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons.play_arrow_rounded,
                                              color: goldTint,
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Divider(
                                      height: 1,
                                      color: (isDark
                                              ? Colors.white
                                              : Colors.black)
                                          .withValues(alpha: 0.06),
                                    ),
                                    const SizedBox(height: 14),

                                    // 2. الصف الأول (4 دوائر موحدة اللون والنمط): [ استماع | التفسير | نسخ | مشاركة ]
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceAround,
                                      children: [
                                        Expanded(
                                          child: _CircularActionButton(
                                            icon: Icons.headphones_outlined,
                                            label: 'استماع',
                                            accentColor: goldTint,
                                            onTap: () {
                                              if (surah != null) {
                                                final nav = Navigator.of(context);
                                                final rootCtx = nav.context;
                                                nav.pop();
                                                AyahAudioQuickSheet.show(
                                                  rootCtx,
                                                  ayah: ayah,
                                                  surah: surah,
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: _CircularActionButton(
                                            icon: Icons.menu_book_outlined,
                                            label: 'التفسير',
                                            accentColor: goldTint,
                                            onTap: () {
                                              final nav = Navigator.of(context);
                                              nav.pop();
                                              nav.push(
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      AyahTextViewScreen(
                                                        ayahId: ayah.id,
                                                        kind: AyahTextViewKind
                                                            .tafsir,
                                                      ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: _CircularActionButton(
                                            icon: Icons.copy_rounded,
                                            label: 'نسخ',
                                            accentColor: goldTint,
                                            onTap: () {
                                              Clipboard.setData(
                                                ClipboardData(
                                                  text: ayah.textUthmani,
                                                ),
                                              );
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'تم نسخ نص الآية الكريمة إلى الحافظة',
                                                  ),
                                                  duration: Duration(
                                                    seconds: 2,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: _CircularActionButton(
                                            icon: Icons.share_outlined,
                                            label: 'مشاركة',
                                            accentColor: goldTint,
                                            onTap: () {
                                              final nav = Navigator.of(context);
                                              final rootCtx = nav.context;
                                              nav.pop();
                                              AyahShareSheet.show(
                                                rootCtx,
                                                ayah.id,
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),

                                    // 3. الصف الثاني (3 دوائر موزعة بالتساوي): [ تكرار وتلقين | تدوين ملاحظة | كل الفواصل ]
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        Expanded(
                                          child: _CircularActionButton(
                                            icon: Icons.repeat_rounded,
                                            label: 'تكرار وتلقين',
                                            accentColor: goldTint,
                                            onTap: () {
                                              if (surah != null) {
                                                Navigator.of(context).pop();
                                                ref
                                                    .read(
                                                      quranAudioControllerProvider
                                                          .notifier,
                                                    )
                                                    .setRepeat(
                                                      RepeatOption.infinite,
                                                    );
                                                ref
                                                    .read(
                                                      quranAudioControllerProvider
                                                          .notifier,
                                                    )
                                                    .playAyah(
                                                      surah.id,
                                                      ayah.ayah,
                                                    );
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'تم تكرار الآية (${toArabicDigits(ayah.ayah)}) من ${sanitizeSurahNameForDisplay(surah.nameAr)}',
                                                    ),
                                                    duration: const Duration(
                                                      seconds: 2,
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: _CircularActionButton(
                                            icon: hasNote
                                                ? Icons.edit_note_rounded
                                                : Icons.note_add_outlined,
                                            label: hasNote
                                                ? 'ملاحظتي'
                                                : 'تدوين ملاحظة',
                                            isActive: hasNote,
                                            accentColor: goldTint,
                                            onTap: () {
                                              setState(
                                                () => _activeView =
                                                    _AyahSheetView.note,
                                              );
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: _CircularActionButton(
                                            icon: Icons.bookmark_add_outlined,
                                            label: 'كل الفواصل',
                                            accentColor: goldTint,
                                            onTap: () {
                                              setState(
                                                () => _activeView =
                                                    _AyahSheetView.bookmark,
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),

                                    // 4. شريط العلامات المرجعية السريع (بلا أي Overflow)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppCard.surface(context),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: (isDark
                                                  ? AppColors.lineDark
                                                  : const Color(0xFFE7DEC9)),
                                        ),
                                      ),
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Row(
                                          children: [
                                            Text(
                                              'علامة مرجعية:',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: onSurface.withValues(
                                                  alpha: 0.65,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            for (final entry in kMarkerMeta.entries) ...[
                                              Builder(
                                                builder: (context) {
                                                  final isMarked = prefs
                                                          .activityBookmarkAyah(
                                                            entry.key,
                                                          ) ==
                                                      ayah.id;
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsetsDirectional
                                                            .only(end: 6),
                                                    child: InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            20,
                                                          ),
                                                      onTap: () async {
                                                        await prefs
                                                            .setActivityBookmark(
                                                              entry.key,
                                                              ayah.id,
                                                            );
                                                        ref
                                                            .read(
                                                              activityBookmarkVersionProvider
                                                                  .notifier,
                                                            )
                                                            .bump();
                                                        if (context.mounted) {
                                                          ScaffoldMessenger.of(
                                                            context,
                                                          ).showSnackBar(
                                                            SnackBar(
                                                              content: Text(
                                                                'تم تثبيت علامة «${entry.value.label}» على الآية',
                                                              ),
                                                              duration:
                                                                  const Duration(
                                                                    seconds: 2,
                                                                  ),
                                                            ),
                                                          );
                                                        }
                                                      },
                                                      child: AnimatedContainer(
                                                        duration: const Duration(
                                                          milliseconds: 180,
                                                        ),
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 5,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: isMarked
                                                              ? entry.value.color
                                                                  .withValues(
                                                                    alpha: 0.16,
                                                                  )
                                                              : (isDark
                                                                  ? AppColors
                                                                      .surface2Dark
                                                                  : const Color(
                                                                    0xFFFAF6EC,
                                                                  )),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                20,
                                                              ),
                                                          border: Border.all(
                                                            color: isMarked
                                                                ? entry.value
                                                                    .color
                                                                : (isDark
                                                                    ? AppColors
                                                                        .lineDark
                                                                    : const Color(
                                                                      0xFFE7DEC9,
                                                                    )),
                                                          ),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Container(
                                                              width: 7,
                                                              height: 7,
                                                              decoration:
                                                                  BoxDecoration(
                                                                    color: entry
                                                                        .value
                                                                        .color,
                                                                    shape: BoxShape
                                                                        .circle,
                                                                  ),
                                                            ),
                                                            const SizedBox(
                                                              width: 5,
                                                            ),
                                                            Text(
                                                              entry.value.label,
                                                              style: TextStyle(
                                                                fontSize: 11.5,
                                                                fontWeight: isMarked
                                                                    ? FontWeight.w800
                                                                    : FontWeight.w700,
                                                                color: onSurface,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),

                                    // 5. شريط المتشابهات اللفظية في الأسفل
                                    Center(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () {
                                          setState(
                                            () => _activeView =
                                                _AyahSheetView.similarAyahs,
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 9,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppCard.surface(context),
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            border: Border.all(
                                              color: isDark
                                                  ? AppColors.lineDark
                                                  : const Color(0xFFE7DEC9),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.menu_book_outlined,
                                                size: 16,
                                                color: goldTint,
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                similarAyahs.isNotEmpty
                                                    ? 'المتشابهات اللفظية (${toArabicDigits(similarAyahs.length)})'
                                                    : 'المتشابهات اللفظية',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: onSurface,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Icon(
                                                Icons.chevron_left_rounded,
                                                size: 18,
                                                color: onSurface.withValues(
                                                  alpha: 0.6,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                ),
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
    );
  }
}

class _CircularActionButton extends StatelessWidget {
  const _CircularActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isActive;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final bg = isActive
        ? (isDark ? const Color(0xFF332D1F) : const Color(0xFFF0E4C8))
        : (isDark ? AppColors.surface2Dark : const Color(0xFFF3ECE0));

    final iconColor = isActive
        ? (isDark ? AppColors.goldOnDark : const Color(0xFF7A540D))
        : (accentColor ?? (isDark ? AppColors.goldOnDark : const Color(0xFF8A6516)));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isActive
                          ? iconColor
                          : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                      width: isActive ? 1.4 : 0.8,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color: iconColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: onSurface.withValues(alpha: 0.88),
                fontFamily: 'Cairo',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookmarkPickerSheet extends ConsumerWidget {
  const _BookmarkPickerSheet({
    required this.ayahId,
    this.isEmbedded = false,
    this.onComplete,
  });
  final int ayahId;
  final bool isEmbedded;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(userPrefsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final markers = [
      (
        type: BookmarkTypes.reading,
        label: 'فاصلة التلاوة',
        color: AppColors.blue,
        icon: Icons.menu_book,
      ),
      (
        type: BookmarkTypes.hifz,
        label: 'فاصلة الحفظ',
        color: AppColors.purple,
        icon: Icons.school,
      ),
      (
        type: BookmarkTypes.review,
        label: 'فاصلة المراجعة',
        color: AppColors.tealDeep,
        icon: Icons.refresh,
      ),
      (
        type: BookmarkTypes.tadabbur,
        label: 'فاصلة التدبر',
        color: AppColors.goldDeep,
        icon: Icons.auto_stories,
      ),
    ];

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isEmbedded) ...[
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                tooltip: 'رجوع',
                onPressed: onComplete,
              ),
              const Expanded(
                child: Text(
                  'تعيين فاصلة لهذه الآية',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 8),
        ] else ...[
          const Text(
            'تعيين فاصلة لهذه الآية',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
        ],
        for (final m in markers) ...[
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: m.color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(m.icon, color: m.color, size: 20),
            ),
            title: Text(
              m.label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: prefs.activityBookmarkAyah(m.type) == ayahId
                ? const Icon(Icons.check_circle, color: Color(0xFF1B8A72))
                : null,
            onTap: () async {
              await prefs.setActivityBookmark(m.type, ayahId);
              ref.read(activityBookmarkVersionProvider.notifier).bump();
              if (onComplete != null) {
                onComplete!();
              } else if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          const Divider(height: 1),
        ],
      ],
    );

    if (isEmbedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: content,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B232E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(20),
      child: SafeArea(child: content),
    );
  }
}

/// شيت تصنيف/تلوين الآية — **متعدّد الاختيار** (checkboxes)، بخلاف
/// [_BookmarkPickerSheet] (اختيار واحد يستبدل السابق): نفس الأربعة أنواع
/// (`kMarkerMeta`)، لكن أي عدد منها يمكن تفعيله معاً لنفس الآية، وكل نوع
/// يسع أي عدد من الآيات (`AyahColorTags`، راجع توثيقها). بطلب صريح: "زي
/// نظام العلامات المرجعية بس أكثر من لون وكل لون بيسع أكثر من آية".
class _ColorTagPickerSheet extends ConsumerWidget {
  const _ColorTagPickerSheet({
    required this.ayahId,
    this.isEmbedded = false,
    this.onComplete,
  });
  final int ayahId;
  final bool isEmbedded;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(userPrefsProvider);
    ref.watch(ayahColorTagVersionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeTags = prefs.colorTagsForAyah(ayahId);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isEmbedded) ...[
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                tooltip: 'رجوع',
                onPressed: onComplete,
              ),
              const Expanded(
                child: Text(
                  'تصنيف وتلوين الآية',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 4),
        ] else ...[
          const Text(
            'تصنيف وتلوين الآية',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          'اختر أكثر من تصنيف لنفس الآية — كل تصنيف يسع أي عدد من الآيات',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 16),
        for (final entry in kMarkerMeta.entries) ...[
          CheckboxListTile(
            value: activeTags.contains(entry.key),
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: entry.value.color,
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: entry.value.color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(entry.value.icon, color: entry.value.color, size: 20),
            ),
            title: Text(
              entry.value.label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            onChanged: (_) async {
              await prefs.toggleAyahColorTag(entry.key, ayahId);
              ref.read(ayahColorTagVersionProvider.notifier).bump();
            },
          ),
          const Divider(height: 1),
        ],
      ],
    );

    if (isEmbedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: content,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B232E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(20),
      child: SafeArea(child: content),
    );
  }
}

class _SimilarAyahsSheet extends ConsumerWidget {
  const _SimilarAyahsSheet(
    this.similarList, {
    super.key,
    this.isEmbedded = false,
    this.onBack,
  });
  final List<SimilarAyahResult> similarList;
  final bool isEmbedded;
  final VoidCallback? onBack;

  /// يقفز للمصحف عند موضع المتشابهة ويظلّلها لحظياً — بلا حاجة تصفّح يدوي.
  /// `popUntil(isFirst)` يغلق هذا الشيت وشيت الإجراءات تحته معاً، **وأي
  /// شاشة مدفوعة فوق `RootShell`** (هذا الشيت يُفتح إمّا من داخل المصحف
  /// نفسه أو من `TafsirReadingScreen` المدفوعة فوقه — راجع استدعاءات
  /// `AyahActionsSheet.show`)، فيعمل من الحالتين معاً. ثم [mushafJumpRequestProvider]
  /// (نفس آلية "آية الفترة" بالداشبورد) ينفّذ القفز الفعلي + تظليلاً مؤقتاً.
  void _goToAyah(BuildContext context, WidgetRef ref, Ayah ayah) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    ref
        .read(mushafJumpRequestProvider.notifier)
        .request(page: ayah.page, ayahId: ayah.id);
    ref.read(rootTabIndexProvider.notifier).select(1); // تبويب المصحف
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    const accent = AppColors.teal;
    final borderColor = isDark ? AppColors.lineDark : AppColors.line;

    final body = Column(
      mainAxisSize: isEmbedded ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: isEmbedded ? 'رجوع' : 'إغلاق',
              icon: Icon(
                isEmbedded ? Icons.arrow_forward_ios_rounded : Icons.close,
                size: isEmbedded ? 18 : 24,
              ),
              onPressed: onBack ?? () => Navigator.of(context).pop(),
            ),
            const Expanded(
              child: Text(
                'المتشابهات اللفظية',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        if (similarList.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'اضغط على أي آية متشابهة للانتقال إليها بالمصحف مباشرة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: onSurface.withValues(alpha: 0.55),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Expanded(
          child: similarList.isEmpty
              ? const Center(child: Text('لا توجد متشابهات مسجلة لهذه الآية'))
              : ListView.separated(
                  itemCount: similarList.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = similarList[index];
                    return Material(
                      color: isDark
                          ? const Color(0xFF1E2836)
                          : const Color(0xFFF7F8FA),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _goToAyah(context, ref, item.ayah),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderColor, width: 1),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      // بطلب صاحب المشروع: علامة وقف عثمانية
                                      // طافية كانت تُرسَم منفصلة/معلَّقة فوق
                                      // السطر بخط AmiriQuran العادي (غير
                                      // مصمَّم لتكديسها بدقّة زي خط الصفحة
                                      // QCF المخصَّص) — نفس التنظيف المستخدَم
                                      // بقوائم الملاحظات/المفضّلة.
                                      stripQuranicMarksForDisplay(
                                        item.ayah.textUthmani,
                                      ),
                                      style: const TextStyle(
                                        fontFamily: 'AmiriQuran',
                                        fontSize: 17,
                                        height: 1.7,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.13),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        // `item.surahNameAr` من `surahs.name_ar`
                                        // بقاعدة البيانات — يتضمّن بادئة
                                        // "سورة" أصلاً (راجع `surahShortName`
                                        // بـ`arabic_normalizer.dart`)، فإضافتها
                                        // هون ثانية كانت تكرّرها ("سورة سورة
                                        // المائدة") — بطلب صاحب المشروع.
                                        '${item.surahNameAr} · آية ${item.ayah.ayah}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_left_rounded,
                                color: onSurface.withValues(alpha: 0.35),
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
    );

    if (isEmbedded) {
      return SizedBox(
        height: MediaQuery.of(context).size.height * 0.55,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: body,
        ),
      );
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B232E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(16),
      child: body,
    );
  }
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({
    required this.ayahId,
    this.initialText,
    this.isEmbedded = false,
    this.onSaved,
  });
  final int ayahId;
  final String? initialText;
  final bool isEmbedded;
  final VoidCallback? onSaved;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialText ?? '',
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Consumer(
      builder: (context, ref, _) {
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.isEmbedded) ...[
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                    tooltip: 'رجوع',
                    onPressed: widget.onSaved,
                  ),
                  const Expanded(
                    child: Text(
                      'تدوين ملاحظة وتدبر للآية',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 8),
            ] else ...[
              const Text(
                'تدوين ملاحظة وتدبر للآية',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _ctrl,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'اكتب تدبراتك وملاحظاتك حول هذه الآية...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                await ref
                    .read(userPrefsProvider)
                    .setNoteForAyah(widget.ayahId, _ctrl.text.trim());
                ref.read(ayahNoteVersionProvider.notifier).bump();
                if (widget.onSaved != null) {
                  widget.onSaved!();
                } else if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
              child: const Text('حفظ الملاحظة'),
            ),
          ],
        );

        if (widget.isEmbedded) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            child: content,
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1B232E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: content,
        );
      },
    );
  }
}

class _EmbeddedGharibWordsView extends StatelessWidget {
  const _EmbeddedGharibWordsView({
    super.key,
    required this.ayah,
    required this.onBack,
  });

  final Ayah ayah;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final words = GharibQuranData.hasGharib(ayah.id)
        ? GharibQuranData.getWordsForAyah(ayah.id)
        : GharibQuranData.generateQuickVocabulary(ayahText: ayah.textUthmani);

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                  tooltip: 'رجوع',
                  onPressed: onBack,
                ),
                const Expanded(
                  child: Text(
                    'معاني الكلمات وغريب القرآن',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: words.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'ألفاظ هذه الآية الكريمة واضحة جليّة في التفسير الميسر.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: words.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final word = words[index];
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1E2836)
                                : const Color(0xFFF7F8FA),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(
                                0xFF2E8071,
                              ).withValues(alpha: 0.3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '﴿ ${word.word} ﴾',
                                    style: const TextStyle(
                                      fontFamily: 'AmiriQuran',
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF2E8071),
                                    ),
                                  ),
                                  if (word.root != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF2E8071,
                                        ).withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'جذر: ${word.root}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF2E8071),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                word.meaning,
                                style: TextStyle(
                                  fontFamily: 'AmiriQuran',
                                  fontSize: 15,
                                  height: 1.8,
                                  color: onSurface.withValues(alpha: 0.9),
                                ),
                              ),
                              if (word.benefit != null) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFFC9A24B,
                                    ).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.lightbulb_outline_rounded,
                                        size: 16,
                                        color: AppColors.goldDeep,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          word.benefit!,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: onSurface.withValues(
                                              alpha: 0.85,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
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

class _EmbeddedTafsirView extends ConsumerWidget {
  const _EmbeddedTafsirView({
    super.key,
    required this.ayah,
    required this.surahName,
    required this.onBack,
  });

  final Ayah ayah;
  final String surahName;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final currentEdition = ref.watch(readingTafsirEditionProvider);
    final editionEntry = tafsirEditionCatalogByKey(currentEdition);
    final editionName = editionEntry.nameAr;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.65,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                  tooltip: 'رجوع',
                  onPressed: onBack,
                ),
                Expanded(
                  child: Text(
                    '$editionName • $surahName (${ayah.ayah})',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.open_in_new_rounded, size: 20),
                  tooltip: 'شاشة التفسير الكاملة',
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AyahTextViewScreen(
                          ayahId: ayah.id,
                          kind: AyahTextViewKind.tafsir,
                          initialTab: MainTafsirTab.tafasir,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            // أزرار سريعة للتبديل بين كتب التفسير الشائعة
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final ed in [
                    ('muyassar', 'الميسر'),
                    ('mukhtasar', 'المختصر'),
                    ('saadi', 'السعدي'),
                    ('jalalayn', 'الجلالين'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                        label: Text(ed.$2),
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: currentEdition == ed.$1
                              ? Colors.white
                              : onSurface.withValues(alpha: 0.8),
                        ),
                        selected: currentEdition == ed.$1,
                        selectedColor: const Color(0xFF135B4C),
                        visualDensity: VisualDensity.compact,
                        onSelected: (selected) {
                          if (selected) {
                            ref
                                .read(readingTafsirEditionProvider.notifier)
                                .set(ed.$1);
                          }
                        },
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ActionChip(
                      avatar: const Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: AppColors.green,
                      ),
                      label: const Text(
                        'كل التفاسير...',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.green,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => TafsirEditionPickerSheet.show(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF141F2B)
                    : const Color(0xFFF9F6EE),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(
                    0xFFC5A059,
                  ).withValues(alpha: isDark ? 0.35 : 0.4),
                ),
              ),
              child: Text(
                '﴿ ${stripQuranicMarksForDisplay(ayah.textUthmani)} ﴾',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'AmiriQuran',
                  fontSize: 16.5,
                  height: 1.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),
            // كلمات غريب القرآن المدمجة
            Builder(
              builder: (context) {
                final gharibWords = GharibQuranData.getWordsForAyah(ayah.id);
                if (gharibWords.isEmpty) return const SizedBox.shrink();
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E2D27)
                        : const Color(0xFFF9F5EC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (isDark ? AppColors.goldOnDark : AppColors.gold)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.spellcheck_rounded,
                            size: 15,
                            color: isDark
                                ? AppColors.goldOnDark
                                : AppColors.goldDeep,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'غريب كلمات الآية:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? AppColors.goldOnDark
                                  : AppColors.goldDeep,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      for (final w in gharibWords)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '• ${w.word}: ',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                                TextSpan(
                                  text: w.meaning,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: onSurface.withValues(alpha: 0.85),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Expanded(
              child: FutureBuilder<Tafsir?>(
                future: ref
                    .read(quranRepositoryProvider)
                    .tafsirForAyah(ayah.id, edition: currentEdition),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const LoadingState(label: 'جارٍ تحميل التفسير…');
                  }
                  final tafsirText = snapshot.data?.content ?? '';
                  if (tafsirText.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.menu_book_outlined,
                              size: 38,
                              color: const Color(
                                0xFFC5A059,
                              ).withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'تفسير $editionName غير متوفر دون اتصال حالياً',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'يمكنك اختيار تفسير آخر من الأعلى أو فتحه وتنزيله من الشاشة الكاملة',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => AyahTextViewScreen(
                                      ayahId: ayah.id,
                                      kind: AyahTextViewKind.tafsir,
                                      initialTab: MainTafsirTab.tafasir,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.download_rounded,
                                size: 16,
                              ),
                              label: const Text('فتح وإدارة كتب التفسير'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      child: Text(
                        tafsirText,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.8,
                          color: onSurface.withValues(alpha: 0.9),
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

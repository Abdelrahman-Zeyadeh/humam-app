import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/gharib_quran_data.dart';
import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/quran_repository.dart' show SimilarAyahResult;
import '../../core/data/quran/tafsir_edition_catalog.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show BookmarkTypes;
import '../../core/text/arabic_normalizer.dart'
    show stripQuranicMarksForDisplay, sanitizeSurahNameForDisplay;
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../audio/ui/detailed_audio_sheet.dart';
import '../favorites/favorites_providers.dart';
import '../hifz/clean_tasmee_screen.dart';
import '../shell/root_shell.dart' show rootTabIndexProvider;
import '../story_maker/ui/ayah_story_maker_screen.dart';
import 'ayah_share_sheet.dart';
import 'ayah_text_view_screen.dart';
import 'mushaf_settings.dart'
    show mushafJumpRequestProvider, readingTafsirEditionProvider;
import 'tafsir_download_service.dart';
import 'widgets/tafsir_edition_picker_sheet.dart';
import 'word_audio_meaning_service.dart';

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

/// قائمة إجراءات الآية العائمة بأسلوب «ترتيل» الحقيقي بهوية هُمَام:
/// - تظهر ملتصقةً مباشرة أسفل أو أعلى الآية الملموسة (Popover حقيقي لا شيت سفلي).
/// - خلفية خفيفة جداً تبقي صفحة المصحف كاملة واضحة حولها.
/// - سهم توجيه يشير للآية + تنقّل سريع يمين/يسار أو بالسحب الأفقي.
/// - تفتح العلامات/الملاحظة/التفسير/المشاركة/المتشابهات داخل نفس البطاقة العائمة.
class AyahActionsSheet extends ConsumerStatefulWidget {
  const AyahActionsSheet({
    super.key,
    required this.ayahId,
    this.anchorGlobalPosition,
    this.wordPosition,
  });
  final int ayahId;
  final Offset? anchorGlobalPosition;
  final int? wordPosition;

  static Future<void> show(
    BuildContext context,
    int ayahId, {
    Offset? anchorGlobalPosition,
    int? wordPosition,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق قائمة الآية',
      barrierColor: Colors.black.withValues(alpha: 0.14),
      transitionDuration: const Duration(milliseconds: 170),
      pageBuilder: (dialogCtx, _, _) {
        return AyahActionsSheet(
          ayahId: ayahId,
          anchorGlobalPosition: anchorGlobalPosition,
          wordPosition: wordPosition,
        );
      },
      transitionBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  ConsumerState<AyahActionsSheet> createState() => _AyahActionsSheetState();
}

enum _AyahSheetView {
  main,
  shareAndCard,
  bookmark,
  note,
  similarAyahs,
  tafsir,
}

class _AyahActionsSheetState extends ConsumerState<AyahActionsSheet> {
  late int _currentAyahId = widget.ayahId.clamp(1, 6236);
  _AyahSheetView _activeView = _AyahSheetView.main;
  bool _wordAudioPlaying = false;
  WahyWordInfo? _wordInfo;
  bool _triggeredAutoWordsDownload = false;

  @override
  void initState() {
    super.initState();
    if (widget.wordPosition != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadWordInfo());
    }
  }

  Future<void> _loadWordInfo({bool allowAutoDownload = true}) async {
    final pos = widget.wordPosition;
    if (pos == null) return;
    try {
      final ayah = await ref
          .read(quranRepositoryProvider)
          .ayahById(_currentAyahId);
      if (!mounted) return;

      // 1. عرض فوري للنص والمعنى المتاح بالذاكرة قبل أي قراءة غير متزامنة
      final instant = WordAudioMeaningService.instance.buildInstantPreview(
        ayah: ayah,
        position: pos,
      );
      if (_wordInfo == null || _wordInfo!.ayah != ayah.ayah) {
        setState(() => _wordInfo = instant);
      }

      // 2. قراءة سريعة من القواعد المحلية (`words_meanings` / تفسير مختصر)
      final localInfo = await WordAudioMeaningService.instance.loadLocalWordInfo(
        ref: ref,
        ayah: ayah,
        position: pos,
      );
      if (!mounted) return;
      setState(() => _wordInfo = localInfo);

      // 3. إن لم تكن قاعدة معاني الكلمات (٣٦٧ ك.ب) منزَّلة بعد، ننزّلها تلقائياً مرة واحدة بالخلفية
      if (allowAutoDownload &&
          localInfo.needsWordsDbDownload &&
          !_triggeredAutoWordsDownload) {
        _triggeredAutoWordsDownload = true;
        final dlState = ref.read(tafsirDownloadControllerProvider);
        if (dlState.downloadingKey == null) {
          ref
              .read(tafsirDownloadControllerProvider.notifier)
              .downloadEdition('words_meanings');
        }
      }

      // 4. جلب رابط صوت الكلمة الدقيق من QDC v4 بالخلفية دون حجب العرض
      final remoteMeta = await WordAudioMeaningService.instance
          .fetchRemoteWordAudioMeta(
            surah: ayah.surah,
            ayah: ayah.ayah,
            position: pos,
          );
      if (!mounted) return;
      if (remoteMeta.audioUrl != null || remoteMeta.textUthmani != null) {
        setState(() {
          final current = _wordInfo ?? localInfo;
          _wordInfo = current.copyWith(
            audioUrl: remoteMeta.audioUrl ?? current.audioUrl,
            textUthmani: remoteMeta.textUthmani ?? current.textUthmani,
          );
        });
      }
    } catch (_) {}
  }

  Future<void> _playWordAudio([WahyWordInfo? fallbackInfo]) async {
    final info = _wordInfo ?? fallbackInfo;
    if (info == null) return;
    setState(() => _wordAudioPlaying = true);
    final ok = await WordAudioMeaningService.instance.playWordAudio(info);
    if (!mounted) return;
    setState(() => _wordAudioPlaying = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تعذّر تشغيل صوت الكلمة — تحقّق من الاتصال بالإنترنت'),
        ),
      );
    }
  }

  void _stepAyah(int delta) {
    final nextId = (_currentAyahId + delta).clamp(1, 6236);
    if (nextId == _currentAyahId) return;
    setState(() {
      _currentAyahId = nextId;
      _activeView = _AyahSheetView.main;
      _wordInfo = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ayahAsync = ref.watch(_ayahByIdProvider(_currentAyahId));
    final prefs = ref.watch(userPrefsProvider);
    ref.watch(bookmarkVersionProvider);
    ref.watch(activityBookmarkVersionProvider);
    ref.watch(ayahColorTagVersionProvider);
    ref.watch(favoritesVersionProvider);
    final tafsirDl = ref.watch(tafsirDownloadControllerProvider);
    final isWordsDownloading = tafsirDl.downloadingKey == 'words_meanings';

    // فور اكتمال تنزيل `words_meanings` بالخلفية، نعيد قراءة معنى الكلمة تلقائياً
    ref.listen<TafsirDownloadState>(tafsirDownloadControllerProvider, (prev, next) {
      if (widget.wordPosition == null || _currentAyahId != widget.ayahId) return;
      final had = prev?.downloadedKeys.contains('words_meanings') ?? false;
      final has = next.downloadedKeys.contains('words_meanings');
      if (!had && has) {
        _loadWordInfo(allowAutoDownload: false);
      }
    });

    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final goldTint = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    final similarAyahsAsync = ref.watch(_similarAyahsProvider(_currentAyahId));
    final similarAyahs = similarAyahsAsync.value ?? const <SimilarAyahResult>[];
    final noteText = (ref.watch(_noteProvider(_currentAyahId)).value ?? '').trim();
    final hasNote = noteText.isNotEmpty;

    final pinnedMarkerLabels = <String>[
      for (final entry in kMarkerMeta.entries)
        if (prefs.activityBookmarkAyah(entry.key) == _currentAyahId)
          entry.value.label,
    ];
    final activeColorTags = prefs.colorTagsForAyah(_currentAyahId);
    final hasAnyBookmark =
        pinnedMarkerLabels.isNotEmpty || activeColorTags.isNotEmpty;

    final cardBg = isDark
        ? (Theme.of(context).scaffoldBackgroundColor == const Color(0xFF000000)
            ? const Color(0xFF101211)
            : const Color(0xFF161F1C))
        : const Color(0xFFFCF9F2);

    final media = MediaQuery.of(context);
    final screenW = media.size.width;
    final screenH = media.size.height;
    final topSafe = media.padding.top + 8;
    final bottomSafe = media.padding.bottom + media.viewInsets.bottom + 10;

    final isMain = _activeView == _AyahSheetView.main;
    final double maxCardWidth = math.max(120.0, screenW - 24.0);
    final double cardWidth = isMain
        ? maxCardWidth.clamp(math.min(260.0, maxCardWidth), 312.0).toDouble()
        : maxCardWidth.clamp(math.min(280.0, maxCardWidth), 360.0).toDouble();

    final anchor = widget.anchorGlobalPosition;
    final showBelow = anchor != null && anchor.dy < screenH * 0.50;
    final double maxLeftPos = math.max(14.0, screenW - cardWidth - 14.0);
    final double leftPos = anchor != null
        ? (anchor.dx - cardWidth / 2).clamp(14.0, maxLeftPos).toDouble()
        : (screenW - cardWidth) / 2;
    final double maxCaretX = math.max(22.0, cardWidth - 22.0);
    final double caretOffsetX = anchor != null
        ? (anchor.dx - leftPos).clamp(22.0, maxCaretX).toDouble()
        : cardWidth / 2;

    Widget buildCard(Ayah ayah, Surah? surah, String surahLabel) {
      final cardShape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: AppColors.gold.withValues(alpha: isDark ? 0.34 : 0.42),
          width: 1.0,
        ),
      );
      return Material(
        color: cardBg,
        shape: cardShape,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.55 : 0.22),
        clipBehavior: Clip.antiAlias,
        child: Container(
          width: cardWidth,
          constraints: BoxConstraints(
            maxHeight: () {
              final double available = math.max(
                120.0,
                screenH - topSafe - bottomSafe - 24.0,
              );
              return isMain
                  ? available.clamp(math.min(260.0, available), 520.0).toDouble()
                  : available.clamp(math.min(260.0, available), 540.0).toDouble();
            }(),
          ),
          child: switch (_activeView) {
              _AyahSheetView.shareAndCard => SingleChildScrollView(
                  key: const ValueKey('view_share_card'),
                  child: _ShareAndCardView(
                    ayah: ayah,
                    surahName: surahLabel,
                    onBack: () => setState(() => _activeView = _AyahSheetView.main),
                  ),
                ),
              _AyahSheetView.bookmark => SingleChildScrollView(
                  key: const ValueKey('view_bookmark'),
                  child: _BookmarkAndTagsView(
                    ayahId: ayah.id,
                    onBack: () => setState(() => _activeView = _AyahSheetView.main),
                  ),
                ),
              _AyahSheetView.note => SingleChildScrollView(
                  key: const ValueKey('view_note'),
                  child: _NoteSheet(
                    ayahId: ayah.id,
                    initialText: noteText,
                    isEmbedded: true,
                    onSaved: () => setState(() => _activeView = _AyahSheetView.main),
                  ),
                ),
              _AyahSheetView.similarAyahs => _SimilarAyahsSheet(
                  similarAyahs,
                  key: const ValueKey('view_similar_ayahs'),
                  isEmbedded: true,
                  onBack: () => setState(() => _activeView = _AyahSheetView.main),
                ),
              _AyahSheetView.tafsir => _EmbeddedTafsirView(
                  ayah: ayah,
                  surahName: surahLabel,
                  key: const ValueKey('view_tafsir'),
                  onBack: () => setState(() => _activeView = _AyahSheetView.main),
                ),
              _AyahSheetView.main => GestureDetector(
                  onHorizontalDragEnd: (details) {
                    final v = details.primaryVelocity ?? 0;
                    // اتجاه تقليب المصحف العربي (RTL): السحب لليمين = الآية التالية، لليسار = السابقة
                    if (v > 220) {
                      _stepAyah(1);
                    } else if (v < -220) {
                      _stepAyah(-1);
                    }
                  },
                  child: SingleChildScrollView(
                    key: const ValueKey('view_main'),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // رأس مدمج بنمط ترتيل مع تنقل سريع بين الآيات (مطابق لاتجاه المصحف العربي)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(
                              alpha: isDark ? 0.12 : 0.11,
                            ),
                            border: Border(
                              bottom: BorderSide(
                                color: onSurface.withValues(alpha: 0.08),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Tooltip(
                                message: 'الآية السابقة',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(99),
                                  onTap: _currentAyahId > 1
                                      ? () => _stepAyah(-1)
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.chevron_right_rounded,
                                      size: 20,
                                      color: _currentAyahId > 1
                                          ? goldTint
                                          : onSurface.withValues(alpha: 0.2),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  surahLabel.isNotEmpty
                                      ? '$surahLabel · آية ${toArabicDigits(ayah.ayah)}'
                                      : 'آية ${toArabicDigits(ayah.ayah)}',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: goldTint,
                                  ),
                                ),
                              ),
                              Tooltip(
                                message: 'الآية التالية',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(99),
                                  onTap: _currentAyahId < 6236
                                      ? () => _stepAyah(1)
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.chevron_left_rounded,
                                      size: 20,
                                      color: _currentAyahId < 6236
                                          ? goldTint
                                          : onSurface.withValues(alpha: 0.2),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // بطاقة الكلمة المفردة بأسلوب «وحي» (معناها الفوري + استماع)
                        if (widget.wordPosition != null &&
                            _currentAyahId == widget.ayahId)
                          _WahyWordCard(
                            info: _wordInfo ??
                                WordAudioMeaningService.instance
                                    .buildInstantPreview(
                                      ayah: ayah,
                                      position: widget.wordPosition!,
                                    ),
                            accent: accent,
                            goldTint: goldTint,
                            isDark: isDark,
                            isPlaying: _wordAudioPlaying,
                            isDownloadingDict: isWordsDownloading,
                            downloadProgress: tafsirDl.downloadProgress,
                            onPlay: () => _playWordAudio(
                              WordAudioMeaningService.instance
                                  .buildInstantPreview(
                                    ayah: ayah,
                                    position: widget.wordPosition!,
                                  ),
                            ),
                            onDownloadDict: isWordsDownloading
                                ? null
                                : () {
                                    _triggeredAutoWordsDownload = true;
                                    ref
                                        .read(
                                          tafsirDownloadControllerProvider
                                              .notifier,
                                        )
                                        .downloadEdition('words_meanings');
                                  },
                          ),
                        const SizedBox(height: 6),
                        // شبكة مدمجة (4×2) رشيقة تظهر كاملة بجانب الآية بدون تمرير أو قصّ
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  _CompactGridAction(
                                    icon: Icons.play_arrow_rounded,
                                    color: accent,
                                    label: 'استماع',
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
                                  _CompactGridAction(
                                    icon: Icons.mic_rounded,
                                    color: accent,
                                    label: 'تسميع هنا',
                                    onTap: () {
                                      final nav = Navigator.of(context);
                                      nav.pop();
                                      nav.push(
                                        MaterialPageRoute(
                                          builder: (_) => CleanTasmeeScreen(
                                            initialSurah: ayah.surah,
                                            firstAyah: ayah.ayah,
                                            initialPage: ayah.page,
                                            autoStart: true,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  _CompactGridAction(
                                    icon: Icons.menu_book_rounded,
                                    color: accent,
                                    label: 'تفسير',
                                    onTap: () {
                                      final nav = Navigator.of(context);
                                      nav.pop();
                                      nav.push(
                                        MaterialPageRoute(
                                          builder: (_) => AyahTextViewScreen(
                                            ayahId: ayah.id,
                                            kind: AyahTextViewKind.tafsir,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  _CompactGridAction(
                                    icon: hasAnyBookmark
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_add_outlined,
                                    color: hasAnyBookmark ? goldTint : accent,
                                    label: 'علامة',
                                    onTap: () => setState(
                                      () => _activeView =
                                          _AyahSheetView.bookmark,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  _CompactGridAction(
                                    icon: hasNote
                                        ? Icons.edit_note_rounded
                                        : Icons.note_add_outlined,
                                    color: hasNote ? goldTint : accent,
                                    label: hasNote ? 'ملاحظتي' : 'ملاحظة',
                                    onTap: () => setState(
                                      () => _activeView = _AyahSheetView.note,
                                    ),
                                  ),
                                  _CompactGridAction(
                                    icon: Icons.ios_share_rounded,
                                    color: accent,
                                    label: 'مشاركة',
                                    onTap: () => setState(
                                      () => _activeView =
                                          _AyahSheetView.shareAndCard,
                                    ),
                                  ),
                                  _CompactGridAction(
                                    icon: Icons.compare_arrows_rounded,
                                    color: similarAyahs.isNotEmpty
                                        ? goldTint
                                        : onSurface.withValues(alpha: 0.62),
                                    label: similarAyahs.isNotEmpty
                                        ? 'متشابه (${toArabicDigits(similarAyahs.length)})'
                                        : 'متشابهات',
                                    onTap: () => setState(
                                      () => _activeView =
                                          _AyahSheetView.similarAyahs,
                                    ),
                                  ),
                                  _CompactGridAction(
                                    icon: Icons.translate_rounded,
                                    color: accent,
                                    label: 'ترجمة',
                                    onTap: () {
                                      final nav = Navigator.of(context);
                                      nav.pop();
                                      nav.push(
                                        MaterialPageRoute(
                                          builder: (_) => AyahTextViewScreen(
                                            ayahId: ayah.id,
                                            kind: AyahTextViewKind.translation,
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
                        const SizedBox(height: 4),
                        // شريط سفلي أنيق ومضغوط للمفضلة (بدل ازدحام أعلى القائمة)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: onSurface.withValues(
                              alpha: isDark ? 0.045 : 0.03,
                            ),
                            border: Border(
                              top: BorderSide(
                                color: onSurface.withValues(alpha: 0.07),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _CompactFavPill(
                                  isSaved: ref
                                          .watch(
                                            isFavoriteProvider((
                                              itemType: FavoriteItemTypes.ayah,
                                              itemKey: 'ayah_${ayah.id}',
                                            )),
                                          )
                                          .value ??
                                      false,
                                  savedIcon: Icons.star_rounded,
                                  unsavedIcon: Icons.star_outline_rounded,
                                  label: 'مفضلة الآية',
                                  accent: accent,
                                  goldTint: goldTint,
                                  onTap: () async {
                                    final added = await ref
                                        .read(favoritesRepositoryProvider)
                                        .toggleFavorite(
                                          itemType: FavoriteItemTypes.ayah,
                                          itemKey: 'ayah_${ayah.id}',
                                          title:
                                              '$surahLabel · آية ${toArabicDigits(ayah.ayah)}',
                                          bodyText: stripQuranicMarksForDisplay(
                                            ayah.textUthmani,
                                          ),
                                          sourceMeta:
                                              'صفحة ${toArabicDigits(ayah.page)}',
                                          refId: ayah.page,
                                          refSubId: ayah.id,
                                        );
                                    ref
                                        .read(favoritesVersionProvider.notifier)
                                        .bump();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        duration: const Duration(seconds: 2),
                                        content: Text(
                                          added
                                              ? 'أُضيفت الآية إلى المفضلة'
                                              : 'أُزيلت الآية من المفضلة',
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              if (surah != null) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _CompactFavPill(
                                    isSaved: ref
                                            .watch(
                                              isFavoriteProvider((
                                                itemType:
                                                    FavoriteItemTypes.surah,
                                                itemKey: 'surah_${surah.id}',
                                              )),
                                            )
                                            .value ??
                                        false,
                                    savedIcon: Icons.bookmark_rounded,
                                    unsavedIcon:
                                        Icons.bookmark_outline_rounded,
                                    label: 'مفضلة السورة',
                                    accent: accent,
                                    goldTint: goldTint,
                                    onTap: () async {
                                      final added = await ref
                                          .read(favoritesRepositoryProvider)
                                          .toggleFavorite(
                                            itemType: FavoriteItemTypes.surah,
                                            itemKey: 'surah_${surah.id}',
                                            title: surahLabel,
                                            bodyText:
                                                '${surah.revelationPlace == 'makkah' ? 'مكية' : 'مدنية'} · ${toArabicDigits(surah.ayahCount)} آية',
                                            sourceMeta:
                                                'صفحة ${toArabicDigits(ayah.page)}',
                                            refId: ayah.page,
                                            refSubId: ayah.id,
                                          );
                                      ref
                                          .read(
                                            favoritesVersionProvider.notifier,
                                          )
                                          .bump();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          behavior: SnackBarBehavior.floating,
                                          duration: const Duration(seconds: 2),
                                          content: Text(
                                            added
                                                ? 'أُضيفت السورة إلى المفضلة'
                                                : 'أُزيلت السورة من المفضلة',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          },
        ),
      );
    }

    return PopScope(
      canPop: _activeView == _AyahSheetView.main,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          setState(() => _activeView = _AyahSheetView.main);
        }
      },
      child: ayahAsync.when(
        loading: () => const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (_, _) => Center(
          child: Material(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text('تعذّر تحميل الآية — تحقّق من بيانات المصحف'),
            ),
          ),
        ),
        data: (ayah) {
          final surah = ref.watch(_surahByIdProvider(ayah.surah)).value;
          final surahLabel = surah != null
              ? sanitizeSurahNameForDisplay(surah.nameAr)
              : '';
          final card = buildCard(ayah, surah, surahLabel);

          // عند فتح قائمة فرعية أو عدم توفر إحداثيات لمسة: توسّط القائمة برقي
          if (!isMain || anchor == null) {
            return Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, topSafe, 12, bottomSafe),
                child: card,
              ),
            );
          }

          // تموضع Popover حقيقي ملتصق أسفل أو أعلى الآية الملموسة مع سهم توجيه
          final arrow = SizedBox(
            width: cardWidth,
            height: 8,
            child: CustomPaint(
              painter: _PopoverArrowPainter(
                offsetX: caretOffsetX,
                pointUp: showBelow,
                fillColor: showBelow
                    ? Color.alphaBlend(
                        AppColors.gold.withValues(alpha: isDark ? 0.12 : 0.11),
                        cardBg,
                      )
                    : cardBg,
                borderColor: AppColors.gold.withValues(
                  alpha: isDark ? 0.34 : 0.42,
                ),
              ),
            ),
          );

          final double maxAvailBelow =
              math.max(180.0, screenH - bottomSafe - (anchor.dy + 22));
          final double maxAvailAbove =
              math.max(180.0, (anchor.dy - 22) - topSafe);
          final double constrainedMaxH = showBelow ? maxAvailBelow : maxAvailAbove;

          final topAnchor = (anchor.dy + 14).clamp(
            topSafe,
            (screenH - bottomSafe - 200).clamp(topSafe, screenH),
          );
          final bottomAnchor = (screenH - anchor.dy + 14).clamp(
            bottomSafe,
            (screenH - topSafe - 200).clamp(bottomSafe, screenH),
          );

          return Stack(
            children: [
              Positioned(
                left: leftPos,
                top: showBelow ? topAnchor : null,
                bottom: showBelow ? null : bottomAnchor,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: showBelow
                      ? [
                          arrow,
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: constrainedMaxH),
                            child: card,
                          ),
                        ]
                      : [
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: constrainedMaxH),
                            child: card,
                          ),
                          arrow,
                        ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PopoverArrowPainter extends CustomPainter {
  const _PopoverArrowPainter({
    required this.offsetX,
    required this.pointUp,
    required this.fillColor,
    required this.borderColor,
  });

  final double offsetX;
  final bool pointUp;
  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final x = offsetX.clamp(16.0, size.width - 16.0);
    final path = Path();
    if (pointUp) {
      path
        ..moveTo(x - 7, size.height)
        ..lineTo(x, 0)
        ..lineTo(x + 7, size.height)
        ..close();
    } else {
      path
        ..moveTo(x - 7, 0)
        ..lineTo(x, size.height)
        ..lineTo(x + 7, 0)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = fillColor);
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
  }

  @override
  bool shouldRepaint(covariant _PopoverArrowPainter oldDelegate) =>
      oldDelegate.offsetX != offsetX ||
      oldDelegate.pointUp != pointUp ||
      oldDelegate.fillColor != fillColor;
}

/// بطاقة الكلمة المفردة بأسلوب «وحي»: تعرض الكلمة ومعناها فوراً بمساحة مريحة وزر استماع واضح.
class _WahyWordCard extends StatelessWidget {
  const _WahyWordCard({
    required this.info,
    required this.accent,
    required this.goldTint,
    required this.isDark,
    required this.isPlaying,
    required this.isDownloadingDict,
    required this.downloadProgress,
    required this.onPlay,
    required this.onDownloadDict,
  });

  final WahyWordInfo info;
  final Color accent;
  final Color goldTint;
  final bool isDark;
  final bool isPlaying;
  final bool isDownloadingDict;
  final double downloadProgress;
  final VoidCallback onPlay;
  final VoidCallback? onDownloadDict;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final hasMeaning = info.meaningAr != null && info.meaningAr!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 10, 10, 6),
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.14 : 0.065),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      info.textUthmani,
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFFE7F3EE) : accent,
                        height: 1.35,
                      ),
                    ),
                    if (hasMeaning && info.meaningSourceLabel == 'معنى الكلمة') ...[
                      Text(
                        '—',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: goldTint,
                        ),
                      ),
                      Text(
                        info.meaningAr!,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: onSurface.withValues(alpha: 0.9),
                        ),
                      ),
                    ] else if (!hasMeaning && !isDownloadingDict && !info.needsWordsDbDownload) ...[
                      Text(
                        '— لفظ واضح',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: onSurface.withValues(alpha: 0.62),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: accent.withValues(alpha: isDark ? 0.28 : 0.14),
                borderRadius: BorderRadius.circular(99),
                child: InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: isPlaying ? null : onPlay,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isPlaying)
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isDark ? Colors.white : accent,
                            ),
                          )
                        else
                          Icon(
                            Icons.volume_up_rounded,
                            size: 16,
                            color: isDark ? const Color(0xFFDFF4EC) : accent,
                          ),
                        const SizedBox(width: 4),
                        Text(
                          isPlaying ? 'جارٍ' : 'استماع',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? const Color(0xFFDFF4EC) : accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (isDownloadingDict) ...[
            const SizedBox(height: 6),
            Text(
              'جارٍ تجهيز قاموس المعاني (٣٦٧ ك.ب)…',
              style: TextStyle(
                fontSize: 11,
                color: onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                minHeight: 3,
                value: downloadProgress > 0 ? downloadProgress : null,
                backgroundColor: accent.withValues(alpha: 0.14),
                color: accent,
              ),
            ),
          ] else if (!hasMeaning && info.needsWordsDbDownload) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'حمّل قاموس المعاني ليظهر فوراً دون إنترنت',
                    style: TextStyle(
                      fontSize: 11,
                      color: onSurface.withValues(alpha: 0.68),
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 26),
                  ),
                  onPressed: onDownloadDict,
                  child: Text(
                    'تنزيل',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactGridAction extends StatelessWidget {
  const _CompactGridAction({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 18.5, color: color),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10.2,
                    fontWeight: FontWeight.w700,
                    color: onSurface.withValues(alpha: 0.88),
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

class _CompactFavPill extends StatelessWidget {
  const _CompactFavPill({
    required this.isSaved,
    required this.savedIcon,
    required this.unsavedIcon,
    required this.label,
    required this.accent,
    required this.goldTint,
    required this.onTap,
  });

  final bool isSaved;
  final IconData savedIcon;
  final IconData unsavedIcon;
  final String label;
  final Color accent;
  final Color goldTint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final fg = isSaved ? goldTint : onSurface.withValues(alpha: 0.78);
    return Material(
      color: isSaved
          ? goldTint.withValues(alpha: 0.14)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(isSaved ? savedIcon : unsavedIcon, size: 15, color: fg),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TarteelMenuRow extends StatelessWidget {
  const _TarteelMenuRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8.5),
        child: Row(
          children: [
            Container(
              width: 31,
              height: 31,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: onSurface,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: onSurface.withValues(alpha: 0.56),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: onSurface.withValues(alpha: 0.34),
            ),
          ],
        ),
      ),
    );
  }
}

/// شاشة موحّدة تدمج المشاركة والنسخ وتصميم بطاقة المحراب 9:16 بدون تكرار.
class _ShareAndCardView extends StatelessWidget {
  const _ShareAndCardView({
    required this.ayah,
    required this.surahName,
    required this.onBack,
  });

  final Ayah ayah;
  final String surahName;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldTint = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 17),
                tooltip: 'رجوع',
                onPressed: onBack,
              ),
              const Expanded(
                child: Text(
                  'مشاركة الآية وبطاقة المحراب',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.white.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: onSurface.withValues(alpha: 0.07)),
            ),
            child: Column(
              children: [
                _TarteelMenuRow(
                  icon: Icons.share_rounded,
                  iconColor: accent,
                  title: 'مشاركة بالشكل الحالي (صورة / نص / صوت)',
                  subtitle: 'تحديد نطاق آيات أو مشاركة صفحة كاملة',
                  onTap: () {
                    final nav = Navigator.of(context);
                    final rootCtx = nav.context;
                    nav.pop();
                    AyahShareSheet.show(rootCtx, ayah.id);
                  },
                ),
                Divider(
                  height: 1,
                  indent: 50,
                  color: onSurface.withValues(alpha: 0.07),
                ),
                _TarteelMenuRow(
                  icon: Icons.wallpaper_rounded,
                  iconColor: goldTint,
                  title: 'تصميم بطاقة محراب 9:16',
                  subtitle: 'تخصيص الألوان والخط وإظهار التفسير المختصر',
                  onTap: () {
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push(
                      MaterialPageRoute(
                        builder: (_) =>
                            AyahStoryMakerScreen(initialAyahId: ayah.id),
                      ),
                    );
                  },
                ),
                Divider(
                  height: 1,
                  indent: 50,
                  color: onSurface.withValues(alpha: 0.07),
                ),
                _TarteelMenuRow(
                  icon: Icons.copy_rounded,
                  iconColor: accent,
                  title: 'نسخ الآية مع اسم السورة',
                  subtitle: 'نسخ فوري إلى الحافظة',
                  onTap: () async {
                    final clean = stripQuranicMarksForDisplay(ayah.textUthmani);
                    final text =
                        '﴿ $clean ﴾ [$surahName: ${toArabicDigits(ayah.ayah)}]';
                    await Clipboard.setData(ClipboardData(text: text));
                    if (!context.mounted) return;
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text('تم نسخ الآية مع المرجع'),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// شاشة موحّدة للعلامات المرجعية (فاصلة تنقّل) والتصنيف اللوني المتعدد،
/// دون أي تعارض أو تعديل على علامات أو ملاحظات الآيات الأخرى.
class _BookmarkAndTagsView extends ConsumerStatefulWidget {
  const _BookmarkAndTagsView({
    required this.ayahId,
    required this.onBack,
  });

  final int ayahId;
  final VoidCallback onBack;

  @override
  ConsumerState<_BookmarkAndTagsView> createState() =>
      _BookmarkAndTagsViewState();
}

class _BookmarkAndTagsViewState extends ConsumerState<_BookmarkAndTagsView> {
  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(userPrefsProvider);
    ref.watch(activityBookmarkVersionProvider);
    ref.watch(ayahColorTagVersionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final activeTags = prefs.colorTagsForAyah(widget.ayahId);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios_rounded, size: 17),
                tooltip: 'رجوع',
                onPressed: widget.onBack,
              ),
              const Expanded(
                child: Text(
                  'العلامة والتصنيف اللوني',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'يُلوّن الآية على الصفحة ويثبّت فاصلة للرجوع إليها فوراً — يمكنك اختيار أكثر من فاصلة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: onSurface.withValues(alpha: 0.62),
            ),
          ),
          const SizedBox(height: 10),
          for (final entry in kMarkerMeta.entries)
            Builder(
              builder: (_) {
                final isSelected = activeTags.contains(entry.key) ||
                    prefs.activityBookmarkAyah(entry.key) == widget.ayahId;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: isSelected
                        ? entry.value.color
                            .withValues(alpha: isDark ? 0.18 : 0.1)
                        : AppCard.surface(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: isSelected
                            ? entry.value.color
                            : onSurface.withValues(alpha: 0.09),
                        width: isSelected ? 1.4 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 17,
                        backgroundColor:
                            entry.value.color.withValues(alpha: 0.16),
                        child: Icon(
                          entry.value.icon,
                          color: entry.value.color,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        'فاصلة ${entry.value.label}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(
                        isSelected
                            ? 'مُعلّمة وملوّنة على هذه الآية'
                            : 'اضغط لتلوين الآية وحفظ الفاصلة',
                        style: TextStyle(
                          fontSize: 11,
                          color: onSurface.withValues(alpha: 0.58),
                        ),
                      ),
                      trailing: Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.bookmark_add_outlined,
                        color: isSelected ? entry.value.color : accent,
                        size: 21,
                      ),
                      onTap: () async {
                        final added = !activeTags.contains(entry.key);
                        await prefs.toggleAyahColorTag(
                          entry.key,
                          widget.ayahId,
                        );
                        if (added) {
                          await prefs.setActivityBookmark(
                            entry.key,
                            widget.ayahId,
                          );
                        }
                        ref
                            .read(ayahColorTagVersionProvider.notifier)
                            .bump();
                        ref
                            .read(activityBookmarkVersionProvider.notifier)
                            .bump();
                      },
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _MiniSegTab extends StatelessWidget {
  const _MiniSegTab({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? accent.withValues(alpha: 0.24) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected
                ? accent
                : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
      ),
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

  void _goToAyah(BuildContext context, WidgetRef ref, Ayah ayah) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    ref
        .read(mushafJumpRequestProvider.notifier)
        .request(page: ayah.page, ayahId: ayah.id);
    ref.read(rootTabIndexProvider.notifier).select(1);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    const accent = AppColors.teal;
    final borderColor = isDark ? AppColors.lineDark : AppColors.line;

    final body = Column(
      mainAxisSize: MainAxisSize.max,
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
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        if (similarList.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            'اضغط على أي آية متشابهة للانتقال إليها بالمصحف مباشرة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: onSurface.withValues(alpha: 0.55),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Expanded(
          child: similarList.isEmpty
              ? const Center(child: Text('لا توجد متشابهات مسجّلة لهذه الآية'))
              : ListView.separated(
                  itemCount: similarList.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = similarList[index];
                    return Material(
                      color: isDark
                          ? const Color(0xFF1A2521)
                          : const Color(0xFFF6F3EB),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _goToAyah(context, ref, item.ayah),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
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
                                      stripQuranicMarksForDisplay(
                                        item.ayah.textUthmani,
                                      ),
                                      style: const TextStyle(
                                        fontFamily: 'AmiriQuran',
                                        fontSize: 17,
                                        height: 1.75,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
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
                                        '${item.surahNameAr} · آية ${toArabicDigits(item.ayah.ayah)}',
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
                                Icons.chevron_right_rounded,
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
        height: MediaQuery.of(context).size.height * 0.48,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: body,
        ),
      );
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      decoration: BoxDecoration(
        color: AppCard.surface(context),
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
    final hasExisting = (widget.initialText ?? '').trim().isNotEmpty;
    final accent = themeAccent(context);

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
                    icon: const Icon(Icons.arrow_forward_ios_rounded, size: 17),
                    tooltip: 'رجوع',
                    onPressed: widget.onSaved,
                  ),
                  const Expanded(
                    child: Text(
                      'تدوين ملاحظة وتدبر للآية',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 6),
            ],
            TextField(
              controller: _ctrl,
              maxLines: 4,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'اكتب تدبرك وملاحظاتك الخاصة بهذه الآية...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (hasExisting) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFB3261E),
                      side: const BorderSide(color: Color(0xFFB3261E), width: 1),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      await ref
                          .read(userPrefsProvider)
                          .setNoteForAyah(widget.ayahId, '');
                      ref.read(ayahNoteVersionProvider.notifier).bump();
                      if (widget.onSaved != null) {
                        widget.onSaved!();
                      } else if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('حذف'),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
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
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('حفظ الملاحظة'),
                  ),
                ),
              ],
            ),
          ],
        );

        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: content,
        );
      },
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
      height: MediaQuery.of(context).size.height * 0.62,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_forward_ios_rounded, size: 17),
                  tooltip: 'رجوع',
                  onPressed: onBack,
                ),
                Expanded(
                  child: Text(
                    '$editionName · $surahName (${toArabicDigits(ayah.ayah)})',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.open_in_new_rounded, size: 19),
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
            const SizedBox(height: 6),
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final ed in [
                    ('muyassar', 'الميسر'),
                    ('mukhtasar', 'المختصر'),
                    ('saadi', 'السعدي'),
                    ('jalalayn', 'الجلالين'),
                    ('ibnkathir', 'ابن كثير'),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(99),
                        onTap: () => ref
                            .read(readingTafsirEditionProvider.notifier)
                            .set(ed.$1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: currentEdition == ed.$1
                                ? (isDark
                                    ? AppColors.goldOnDark
                                    : AppColors.green)
                                : AppCard.surface(context),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: currentEdition == ed.$1
                                  ? (isDark
                                      ? AppColors.goldOnDark
                                      : AppColors.gold)
                                  : AppCard.border(context),
                            ),
                          ),
                          child: Text(
                            ed.$2,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: currentEdition == ed.$1
                                  ? (isDark ? AppColors.bgDark : Colors.white)
                                  : onSurface.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ),
                    ),
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => TafsirEditionPickerSheet.show(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        'كل التفاسير',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? AppColors.goldOnDark
                              : AppColors.goldDeep,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  Builder(
                    builder: (context) {
                      final gharibWords = GharibQuranData.getWordsForAyah(ayah.id);
                      if (gharibWords.isEmpty) return const SizedBox.shrink();
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1D2A25)
                              : const Color(0xFFF6F2E6),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'معاني الكلمات وغريب القرآن',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? AppColors.goldOnDark
                                    : AppColors.goldDeep,
                              ),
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
                  FutureBuilder<Tafsir?>(
                    future: ref
                        .read(quranRepositoryProvider)
                        .tafsirForAyah(ayah.id, edition: currentEdition),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: LoadingState(label: 'جارٍ تحميل التفسير…'),
                        );
                      }
                      final tafsirText = snapshot.data?.content ?? '';
                      if (tafsirText.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'تفسير $editionName غير متوفر دون اتصال حالياً',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 10),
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
                                icon: const Icon(Icons.download_rounded, size: 16),
                                label: const Text('فتح وتنزيل التفسير'),
                              ),
                            ],
                          ),
                        );
                      }
                      return Text(
                        tafsirText,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.9,
                          color: onSurface.withValues(alpha: 0.92),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

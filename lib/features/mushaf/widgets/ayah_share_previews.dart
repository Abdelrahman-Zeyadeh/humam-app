import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/text/arabic_normalizer.dart'
    show sanitizeSurahNameForDisplay, surahShortName;
import '../../../core/text/time_format.dart' show toArabicDigits;
import '../font_download_service.dart';
import '../mushaf_font_service.dart';
import '../mushaf_settings.dart' show MushafFontEdition;
import 'ayah_end_circle.dart';
import 'ayah_share_theme.dart';
import 'surah_frame_ornaments.dart';

typedef _ShareQcfKey = ({
  int surahId,
  int fromAyah,
  int toAyah,
  bool isFullPage,
  int pageNumber,
});

class _QcfLineChunk {
  const _QcfLineChunk({
    required this.lineType,
    required this.fontFamily,
    required this.glyphText,
    required this.surahId,
    required this.isCentered,
    required this.page,
  });

  final String lineType;
  final String fontFamily;
  final String glyphText;
  final int? surahId;
  final bool isCentered;
  final int page;
}

class _ShareQcfPayload {
  const _ShareQcfPayload({
    required this.chunks,
    required this.basmallahFont,
  });

  final List<_QcfLineChunk> chunks;
  final String? basmallahFont;
}

/// يحمّل سطور المصحف بالرسم العثماني الحقيقي (QCF V2) للآيات المحددة أو الصفحة الكاملة،
/// مع تنزيل كسول تلقائي للخط عبر HTTP Range إن لم يكن محمّلاً بعد.
final _shareQcfPayloadProvider =
    FutureProvider.family<_ShareQcfPayload?, _ShareQcfKey>((ref, key) async {
  final repo = ref.watch(quranRepositoryProvider);
  final fontService = ref.watch(mushafFontServiceProvider);
  final downloader = ref.read(fontDownloadControllerProvider.notifier);

  final List<int> pages;
  final Set<int> targetAyahIds = {};

  if (key.isFullPage) {
    pages = [key.pageNumber];
  } else {
    final allAyahs = await repo.ayahsForSurah(key.surahId);
    final selected = allAyahs
        .where((a) => a.ayah >= key.fromAyah && a.ayah <= key.toAyah)
        .toList();
    if (selected.isEmpty) return null;
    for (final a in selected) {
      targetAyahIds.add(a.id);
    }
    pages = selected.map((a) => a.page).toSet().toList()..sort();
    // لحفظ جمالية بطاقة الصورة، نقصر الرسم بالصفحات الكاملة على أول 3 صفحات
    if (pages.length > 3) return null;
  }

  String? basmallahFont;
  try {
    basmallahFont = await fontService.ensureLoaded(1, MushafFontEdition.v2);
  } catch (_) {}

  final chunks = <_QcfLineChunk>[];

  for (final p in pages) {
    String family;
    try {
      family = await fontService.ensureLoaded(p, MushafFontEdition.v2);
    } catch (_) {
      final downloaded = await downloader.downloadPage(p, MushafFontEdition.v2);
      if (!downloaded) return null;
      try {
        family = await fontService.ensureLoaded(p, MushafFontEdition.v2);
      } catch (_) {
        return null;
      }
    }

    final pageLayout = await repo.pageLayout(p);
    for (final line in pageLayout.lines) {
      if (line.lineType == 'surah_name') {
        if (key.isFullPage) {
          chunks.add(_QcfLineChunk(
            lineType: 'surah_name',
            fontFamily: family,
            glyphText: '',
            surahId: line.surahRef ?? key.surahId,
            isCentered: true,
            page: p,
          ));
        }
        continue;
      }
      if (line.lineType == 'basmallah') {
        if (key.isFullPage || key.fromAyah == 1) {
          chunks.add(_QcfLineChunk(
            lineType: 'basmallah',
            fontFamily: basmallahFont ?? 'AmiriQuran',
            glyphText: basmallahFont != null
                ? 'ﱁ ﱂ ﱃ ﱄ'
                : 'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ',
            surahId: line.surahRef,
            isCentered: true,
            page: p,
          ));
        }
        continue;
      }

      final words = pageLayout.wordsByLine[line.lineNo] ?? const [];
      final matching = key.isFullPage
          ? words
          : words.where((w) => targetAyahIds.contains(w.ayahId)).toList();
      if (matching.isEmpty) continue;

      chunks.add(_QcfLineChunk(
        lineType: 'ayah',
        fontFamily: family,
        glyphText: matching.map((w) => w.glyph).join(),
        surahId: null,
        isCentered: line.isCentered == 1 || !key.isFullPage,
        page: p,
      ));
    }
  }

  if (chunks.isEmpty) return null;
  return _ShareQcfPayload(chunks: chunks, basmallahFont: basmallahFont);
});

/// معاينة بطاقة النص لتبويب «نص»
class AyahTextCardPreview extends StatelessWidget {
  final bool isDark;
  final List<Ayah> ayahs;
  final String cleanSurahName;
  final int fromAyah;
  final int toAyah;
  final String selectedTafsirKey;
  final WidgetRef ref;

  const AyahTextCardPreview({
    super.key,
    required this.isDark,
    required this.ayahs,
    required this.cleanSurahName,
    required this.fromAyah,
    required this.toAyah,
    required this.selectedTafsirKey,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    final rangeStr = fromAyah == toAyah ? '$fromAyah' : '$fromAyah - $toAyah';
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12251F) : const Color(0xFFFFFCF4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF28433B) : AyahShareColors.borderTan,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.topEnd,
            child: InkWell(
              onTap: () async {
                final buffer = StringBuffer();
                for (final a in ayahs) {
                  buffer.write('${a.textUthmani} ﴿${toArabicDigits(a.ayah)}﴾ ');
                }
                await Clipboard.setData(
                  ClipboardData(
                    text: '{ ${buffer.toString().trim()} }\n[ سورة $cleanSurahName : $rangeStr ]',
                  ),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم نسخ نص الآية بنجاح')),
                  );
                }
              },
              child: const Icon(
                Icons.copy_rounded,
                color: AyahShareColors.primaryGreen,
                size: 20,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: '﴿ '),
                for (final a in ayahs) ...[
                  TextSpan(text: '${a.textUthmani} '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: AyahEndCircle(
                      ayahId: a.id,
                      ayahNumber: a.ayah,
                      pageNumber: a.page,
                      size: 22,
                    ),
                  ),
                  const TextSpan(text: ' '),
                ],
                const TextSpan(text: '﴾'),
              ],
            ),
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 18,
              height: 2.15,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '[ سُورَةُ $cleanSurahName : ${toArabicDigits(rangeStr)} ]',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: onSurface.withValues(alpha: 0.7),
            ),
          ),
          if (selectedTafsirKey != 'none' && ayahs.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            FutureBuilder<Tafsir?>(
              future: ref
                  .read(quranRepositoryProvider)
                  .tafsirForAyah(ayahs.first.id, edition: selectedTafsirKey),
              builder: (ctx, snap) {
                final content = snap.data?.content ?? '';
                if (content.isEmpty) return const SizedBox.shrink();
                return Text(
                  content,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: onSurface.withValues(alpha: 0.8),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'بواسطة تطبيق هُمَام',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              color: onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// معاينة بطاقة المصحف الشريف لمشاركة الآيات أو الصفحة كاملة بخط المصحف العثماني الحقيقي (QCF)
/// وترويسة السورة المزخرفة الأصيلة بدون تلوين مزعج.
class AyahMushafImagePreview extends ConsumerWidget {
  final bool isDark;
  final List<Ayah> ayahs;
  final String cleanSurahName;
  final int surahId;
  final int fromAyah;
  final int? toAyah;
  final String selectedTafsirKey;
  final double fontSize;
  final WidgetRef ref;

  final bool isFullPage;
  final int? pageNumber;
  final int? juzNumber;
  final String? hizbFraction;
  final String? customBgPath;
  final MushafShareBgTheme bgTheme;
  final double overlayDarkness;
  final Map<int, String>? surahNamesMap;
  final bool showWatermark;

  const AyahMushafImagePreview({
    super.key,
    required this.isDark,
    required this.ayahs,
    required this.cleanSurahName,
    required this.surahId,
    required this.fromAyah,
    this.toAyah,
    required this.selectedTafsirKey,
    required this.fontSize,
    required this.ref,
    this.isFullPage = false,
    this.pageNumber,
    this.juzNumber,
    this.hizbFraction,
    this.customBgPath,
    this.bgTheme = MushafShareBgTheme.parchment,
    this.overlayDarkness = 0.55,
    this.surahNamesMap,
    this.showWatermark = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final hasCustomBg = customBgPath != null && File(customBgPath!).existsSync();
    final effectiveIsDark = hasCustomBg ? true : bgTheme.isDark;
    final textColor = hasCustomBg ? const Color(0xFFFFFBF2) : bgTheme.textColor;
    final frameColor = hasCustomBg ? const Color(0xFFE0C070) : bgTheme.frameBorderColor;
    final bannerTextColor = hasCustomBg ? const Color(0xFFFFDF88) : bgTheme.bannerTextColor;
    final endCircleColor = hasCustomBg ? const Color(0xFFE0C070) : bgTheme.endCircleColor;

    final effectiveTo = toAyah ?? fromAyah;
    final rangeStr = fromAyah != effectiveTo
        ? '${toArabicDigits(fromAyah)} - ${toArabicDigits(effectiveTo)}'
        : toArabicDigits(fromAyah);

    final qcfAsync = widgetRef.watch(
      _shareQcfPayloadProvider((
        surahId: surahId,
        fromAyah: fromAyah,
        toAyah: effectiveTo,
        isFullPage: isFullPage,
        pageNumber: pageNumber ?? (ayahs.isNotEmpty ? ayahs.first.page : 1),
      )),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          Positioned.fill(
            child: hasCustomBg
                ? Image.file(File(customBgPath!), fit: BoxFit.cover)
                : Container(decoration: bgTheme.backgroundDecoration),
          ),
          if (hasCustomBg)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: overlayDarkness),
              ),
            ),

          // الإطار المزدوج الهادئ والمحتوى
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: frameColor.withValues(alpha: 0.72),
                width: 1.6,
              ),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: frameColor.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isFullPage && pageNumber != null) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'سُورَةُ ${surahShortName(cleanSurahName)}',
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: bannerTextColor,
                          ),
                        ),
                        Text(
                          'الجُزْءُ ${toArabicDigits(juzNumber ?? 1)}${hizbFraction != null && hizbFraction!.isNotEmpty ? ' · $hizbFraction' : ''}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: textColor.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],

                  // 1. إذا توفّر خط صفحة المصحف (QCF) نرسم بالخط العثماني الأصيل للمصحف الشريف
                  qcfAsync.when(
                    data: (payload) {
                      if (payload != null) {
                        return _buildQcfContent(
                          payload: payload,
                          textColor: textColor,
                          bannerTextColor: bannerTextColor,
                          isDarkCard: effectiveIsDark,
                        );
                      }
                      return _buildFallbackContent(
                        textColor: textColor,
                        bannerTextColor: bannerTextColor,
                        endCircleColor: endCircleColor,
                        isDarkCard: effectiveIsDark,
                      );
                    },
                    loading: () => _buildFallbackContent(
                      textColor: textColor,
                      bannerTextColor: bannerTextColor,
                      endCircleColor: endCircleColor,
                      isDarkCard: effectiveIsDark,
                    ),
                    error: (_, _) => _buildFallbackContent(
                      textColor: textColor,
                      bannerTextColor: bannerTextColor,
                      endCircleColor: endCircleColor,
                      isDarkCard: effectiveIsDark,
                    ),
                  ),

                  if (selectedTafsirKey != 'none' && ayahs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Divider(color: frameColor.withValues(alpha: 0.35), height: 1),
                    const SizedBox(height: 8),
                    FutureBuilder<Tafsir?>(
                      future: widgetRef
                          .read(quranRepositoryProvider)
                          .tafsirForAyah(ayahs.first.id, edition: selectedTafsirKey),
                      builder: (ctx, snap) {
                        final content = snap.data?.content ?? '';
                        if (content.isEmpty) return const SizedBox.shrink();
                        return Text(
                          content,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: textColor.withValues(alpha: 0.85),
                          ),
                        );
                      },
                    ),
                  ],

                  const SizedBox(height: 12),
                  Divider(color: frameColor.withValues(alpha: 0.25), height: 1),
                  const SizedBox(height: 6),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isFullPage && pageNumber != null
                            ? '— صفحة ${toArabicDigits(pageNumber!)} —'
                            : '${sanitizeSurahNameForDisplay(cleanSurahName)} · $rangeStr',
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: bannerTextColor,
                        ),
                      ),
                      if (showWatermark)
                        Text(
                          'بواسطة تطبيق هُمَام',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: textColor.withValues(alpha: 0.55),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQcfContent({
    required _ShareQcfPayload payload,
    required Color textColor,
    required Color bannerTextColor,
    required bool isDarkCard,
  }) {
    final hasSurahBannerInPayload =
        payload.chunks.any((c) => c.lineType == 'surah_name');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasSurahBannerInPayload) ...[
          _OrnateShareSurahBanner(
            surahId: surahId,
            bannerTextColor: bannerTextColor,
            isDarkCard: isDarkCard,
          ),
          const SizedBox(height: 10),
        ],
        for (final chunk in payload.chunks)
          if (chunk.lineType == 'surah_name') ...[
            const SizedBox(height: 4),
            _OrnateShareSurahBanner(
              surahId: chunk.surahId ?? surahId,
              bannerTextColor: bannerTextColor,
              isDarkCard: isDarkCard,
            ),
            const SizedBox(height: 8),
          ] else if (chunk.lineType == 'basmallah') ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  chunk.glyphText,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: chunk.fontFamily,
                    fontSize: 28,
                    height: 1.15,
                    color: textColor,
                  ),
                ),
              ),
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.5),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  chunk.glyphText,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: chunk.fontFamily,
                    fontSize: 26,
                    height: 1.28,
                    color: textColor,
                  ),
                ),
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildFallbackContent({
    required Color textColor,
    required Color bannerTextColor,
    required Color endCircleColor,
    required bool isDarkCard,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _OrnateShareSurahBanner(
          surahId: surahId,
          bannerTextColor: bannerTextColor,
          isDarkCard: isDarkCard,
        ),
        const SizedBox(height: 10),
        if (!isFullPage && fromAyah == 1 && surahId != 9 && surahId != 1) ...[
          Text(
            'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 16.5,
              color: textColor,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text.rich(
          TextSpan(
            children: [
              for (final a in ayahs) ...[
                TextSpan(text: '${a.textUthmani} '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: AyahEndCircle(
                    ayahId: a.id,
                    ayahNumber: a.ayah,
                    pageNumber: a.page,
                    size: 24,
                    color: endCircleColor,
                  ),
                ),
                const TextSpan(text: ' '),
              ],
            ],
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontFamily: 'AmiriQuran',
            fontSize: fontSize,
            height: 2.2,
            leadingDistribution: TextLeadingDistribution.even,
            color: textColor,
          ),
        ),
      ],
    );
  }
}

/// لافتة السورة المزخرفة الأصيلة بالخط الخطي (SurahNameV4) المطابقة لرسم المصحف
class _OrnateShareSurahBanner extends StatelessWidget {
  const _OrnateShareSurahBanner({
    required this.surahId,
    required this.bannerTextColor,
    required this.isDarkCard,
  });

  final int surahId;
  final Color bannerTextColor;
  final bool isDarkCard;

  @override
  Widget build(BuildContext context) {
    final glyphs = 'surah${surahId.toString().padLeft(3, '0')}';
    final nameStyle = TextStyle(
      color: isDarkCard ? const Color(0xFFF6E2A8) : const Color(0xFF4F380C),
      fontSize: 20,
      height: 1.05,
      fontFamily: 'SurahNameV4',
      fontFeatures: const [FontFeature.enable('liga')],
    );

    return SizedBox(
      height: 34,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: isDarkCard ? 0.55 : 0.92,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  Image.asset(
                    'assets/images/surah_frame_end_l.png',
                    fit: BoxFit.fitHeight,
                  ),
                  Expanded(
                    child: Image.asset(
                      'assets/images/surah_frame_mid.png',
                      fit: BoxFit.fill,
                    ),
                  ),
                  Image.asset(
                    'assets/images/surah_frame_end_r.png',
                    fit: BoxFit.fitHeight,
                  ),
                ],
              ),
            ),
          ),
          const Positioned.fill(
            child: CustomPaint(
              painter: SurahFrameFinialPainter(scale: 34.0 / 42.0),
            ),
          ),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('surah-icon', style: nameStyle),
                    const SizedBox(width: 4),
                    Text(glyphs, style: nameStyle),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

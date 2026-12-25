import 'package:flutter/gestures.dart'
    show GestureRecognizer, LongPressGestureRecognizer, TapGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/quran/quran_providers.dart';
import '../../core/data/quran/quran_repository.dart'
    show MushafPageLineInfo, MushafWord;
import '../../core/data/user/user_prefs.dart';
import '../../core/text/arabic_normalizer.dart'
    show sanitizeSurahNameForDisplay;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/mushaf_palettes.dart';
import '../audio/quran_audio_controller.dart';
import 'ayah_actions_sheet.dart';
import 'font_download_service.dart';
import 'mushaf_font_service.dart';
import 'mushaf_page_provider.dart';
import 'mushaf_settings.dart';
import 'widgets/surah_frame_ornaments.dart';

/// وسم مؤقّت (لا Riverpod، لا يستحق ودجت حالة لأجله) يمنع ازدواج ضغطة كلمة
/// **بوضعَي كشف الحفظ واختيار نطاق الحفظ فقط** (كلاهما يستخدم `onTap`
/// عادياً، فيتعارض مع `onTap` تبديل القوائم العائمة بمُغلِّف الصفحة
/// الخارجي — تابَّان متطابقان يقعان معاً بنفس اللمسة). **لا علاقة له بفتح
/// شيت إجراءات الآية العادي** (ذاك بضغطة مطوّلة منفصلة تماماً بحلبة
/// الإيماءات، لا تعارض معها أصلاً). كل كلمة تُعلِّمه `true` بـ`onTap`
/// **قبل** تنفيذ فعلها؛ اختبار الإصابة بفلَتر يستدعي معالِج العنصر الأعمق
/// أولاً دائماً (الكلمة قبل مُغلِّف الصفحة الخارجي) فالقيمة تكون جاهزة حين
/// يتحقّق منها المُغلِّف لاحقاً بنفس دورة اللمسة، فيتجاهل تبديل القوائم
/// ويُصفّر الوسم لللمسة التالية.
bool wordTapConsumedThisGesture = false;

/// بيانات السورة الكاملة (الاسم، مكان النزول، عدد الآيات، ترتيب النزول)
/// لإطار ترويسة السورة الفاخر
final _surahHeaderProvider =
    FutureProvider.family<
      ({String name, String place, int ayahCount, int? revelationOrder}),
      int
    >((ref, surahId) async {
      final surah = await ref.watch(quranRepositoryProvider).surahById(surahId);
      return (
        name: surahId == 5
            ? 'سُورَةُ الْمَائِدَةِ'
            : sanitizeSurahNameForDisplay(surah.nameAr),
        place: surah.revelationPlace,
        ayahCount: surah.ayahCount,
        revelationOrder: surah.revelationOrder,
      );
    });

/// تحويل الأرقام إلى الأرقام العربية المشرقية (الهندية)
String _toArabicIndicDigits(int number) {
  const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return number.toString().split('').map((c) {
    final digit = int.tryParse(c);
    return digit != null ? arabicDigits[digit] : c;
  }).join();
}

/// معرّفات الآيات التي عليها ملاحظة — لعلامة صغيرة تُرسَم عند رمز نهاية
/// الآية (`Word.charType == 'ayah_marker'`) مباشرة، فتظهر بمجرد فتح
/// الصفحة بلا حاجة للضغط عليها (بطلب صاحب المشروع). `ayahNoteVersionProvider`
/// يجبر إعادة القراءة بعد أي حفظ/حذف ملاحظة (نفس نمط `_noteProvider` بـ
/// `ayah_actions_sheet.dart`).
final _notedAyahIdsProvider = FutureProvider<Set<int>>((ref) async {
  ref.watch(ayahNoteVersionProvider);
  return ref.watch(userPrefsProvider).notedAyahIds();
});

/// آية → لون تصنيفها (راجع `AyahColorTags`/`kMarkerMeta` بـ
/// `ayah_actions_sheet.dart`) — بطلب صريح "نظام تصنيف ملوَّن يسع أكثر من
/// آية لكل لون". قراءة مباشرة (لا `Future` حقيقي، `colorTagsForAyah`
/// بالذاكرة أصلاً) لكن `Provider` عادي كافٍ — مصدر واحد يُبنى مرة واحدة
/// لكل صفحة بدل تكرار المنطق بكل سطر. لو تعدَّدت تصنيفات نفس الآية، يفوز
/// أول نوع بترتيب `kMarkerMeta` (لا مزج ألوان — أبسط بصرياً).
final _ayahColorTagMapProvider = Provider<Map<int, Color>>((ref) {
  ref.watch(ayahColorTagVersionProvider);
  final prefs = ref.watch(userPrefsProvider);
  final map = <int, Color>{};
  for (final entry in kMarkerMeta.entries.toList().reversed) {
    for (final ayahId in prefs.ayahColorTagsFor(entry.key)) {
      map[ayahId] = entry.value.color;
    }
  }
  return map;
});

/// رسم صفحة مصحف واحدة: يحمّل تخطيطها وخطها الخاص (`p{page}.ttf`)، ثم
/// يرسم أسطرها الخمسة عشر بالترتيب. حالة تحميل/خطأ مستقلة عن باقي التطبيق.
class MushafPageWidget extends ConsumerWidget {
  const MushafPageWidget({super.key, required this.page});
  final int page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<bool>(
      fontDownloadControllerProvider.select((s) => s.downloadedPages.contains(page)),
      (prev, next) {
        if (next && prev != true) {
          ref.invalidate(pageFontFamilyProvider(page));
        }
      },
    );

    final pickingHifz = ref.watch(hifzPickerProvider.select((s) => s.active));
    final layoutAsync = ref.watch(mushafPageProvider(page));
    final fontAsync = ref.watch(pageFontFamilyProvider(page));

    if (fontAsync.hasError) {
      final error = fontAsync.error;
      final notBundled = error is PageFontNotBundledException;
      if (!notBundled) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'تعذّر تحميل خط الصفحة',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.inkSoft, fontSize: 13),
            ),
          ),
        );
      }
      return _PageDownloadPrompt(page: page);
    }

    if (!fontAsync.hasValue || !layoutAsync.hasValue) {
      // أثناء تنزيل حزمة الخطوط الكاملة نعرض تقدّماً حقيقياً وزر إيقاف
      // مؤقت بدل الدائرة الصامتة — راجع `_BulkDownloadProgress`.
      final isBulkRunning = ref.watch(
        fontDownloadControllerProvider.select((s) => s.isBulkRunning),
      );
      if (isBulkRunning) {
        return const _BulkDownloadProgress();
      }
      return const LoadingState(label: 'جارٍ تجهيز الصفحة…');
    }

    if (layoutAsync.hasError) {
      return const Center(child: Text('تعذّر تحميل بيانات هذه الصفحة'));
    }

    final family = fontAsync.value!;
    final mushafPage = layoutAsync.value!;
    final textSize = ref.watch(mushafTextSizeProvider);
    final noteAyahIds = ref.watch(_notedAyahIdsProvider).value ?? const <int>{};
    final ayahTagColors = ref.watch(_ayahColorTagMapProvider);
    ref.watch(mushafPaletteVersionProvider);
    ref.watch(accentColorVersionProvider);

    final padding = EdgeInsets.fromLTRB(
      textSize.horizontalPadding,
      6,
      textSize.horizontalPadding,
      4,
    );

    final linesColumn = Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in mushafPage.lines)
          Expanded(
            child: _PageLineWidget(
              line: line,
              words: mushafPage.wordsByLine[line.lineNo] ?? const [],
              fontFamily: family,
              pickingHifz: pickingHifz,
              noteAyahIds: noteAyahIds,
              ayahTagColors: ayahTagColors,
            ),
          ),
      ],
    );

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final needsScroll =
            constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxHeight < constraints.maxWidth * 1.05;
        if (!needsScroll) {
          return Padding(padding: padding, child: linesColumn);
        }
        final fullHeight = (constraints.maxWidth * 1.32).clamp(
          constraints.maxHeight,
          1400.0,
        );
        return SingleChildScrollView(
          primary: false,
          physics: const BouncingScrollPhysics(),
          child: SizedBox(
            height: fullHeight,
            width: constraints.maxWidth,
            child: Padding(padding: padding, child: linesColumn),
          ),
        );
      },
    );

    // "المصحف الليلي" — يعرض مباشرةً بألوان الوضع الداكن النظيفة (خط أبيض
    // ناعم موحّد + خلفية هادئة + إطار سورة داكن أنيق) بدل مصفوفة قلب
    // الألوان القديمة التي كانت تقلب الخط لبني وإطار السورة لأسود مصمت.
    return content;
  }
}

bool _effectivePaletteIsDark(BuildContext context, UserPrefs userPrefs) {
  final themeDark = Theme.of(context).brightness == Brightness.dark;
  final nightMode = userPrefs.mushafNightMode;
  return nightMode == 'on' || (nightMode == 'auto' && themeDark);
}

class _PageLineWidget extends ConsumerWidget {
  const _PageLineWidget({
    required this.line,
    required this.words,
    required this.fontFamily,
    this.pickingHifz = false,
    this.noteAyahIds = const {},
    this.ayahTagColors = const {},
  });
  final MushafPageLineInfo line;
  final List<MushafWord> words;
  final String fontFamily;
  final bool pickingHifz;

  /// معرّفات آيات عليها ملاحظة — راجع `_notedAyahIdsProvider` أعلى الملف.
  final Set<int> noteAyahIds;

  /// آية → لون تصنيفها — راجع `_ayahColorTagMapProvider` أعلى الملف.
  final Map<int, Color> ayahTagColors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (line.lineType) {
      case 'surah_name':
        final headerAsync = ref.watch(_surahHeaderProvider(line.surahRef ?? 1));
        final headerDark = _effectivePaletteIsDark(context, ref.watch(userPrefsProvider));
        return Semantics(
          label: headerAsync.value?.name ?? '',
          child: MushafSurahHeaderBanner(
            surahNumber: line.surahRef ?? 1,
            surahName: headerAsync.value?.name ?? '',
            revelationPlace: headerAsync.value?.place,
            ayahCount: headerAsync.value?.ayahCount,
            revelationOrder: headerAsync.value?.revelationOrder,
            isDark: headerDark,
          ),
        );
      case 'basmallah':
        ref.watch(mushafPaletteVersionProvider);
        ref.watch(accentColorVersionProvider);
        final userPrefs = ref.watch(userPrefsProvider);
        final isDark = _effectivePaletteIsDark(context, userPrefs);
        final palette = mushafPaletteById(
          userPrefs.mushafPaletteId,
          accentId: userPrefs.accentColorId,
        );
        final fg = palette.fg(isDark);
        final edition = ref.watch(mushafFontEditionProvider);
        final p1FontAsync = ref.watch(pageFontFamilyProvider(1));
        final p1FontFamily = p1FontAsync.value;
        final String basmallahText;
        if (p1FontFamily != null) {
          switch (edition) {
            case MushafFontEdition.v1:
              basmallahText = '\ufb51 \ufb52 \ufb53 \ufb54';
              break;
            case MushafFontEdition.v4Tajweed:
              basmallahText = '\ufc41 \ufc42 \ufc43 \ufc44';
              break;
            case MushafFontEdition.v2:
              basmallahText = 'ﱁ ﱂ ﱃ ﱄ';
              break;
          }
        } else {
          basmallahText = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
        }

        final basmallahFontSize = (line.page <= 2)
            ? 36.0
            : (p1FontFamily != null ? 30.0 : 23.0);
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              basmallahText,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                color: fg,
                fontSize: basmallahFontSize,
                height: 1.0,
                fontFamily: p1FontFamily ?? 'AmiriQuran',
                fontWeight: FontWeight.normal,
              ),
            ),
          ),
        );
      case 'ayah':
      default:
        ref.watch(mushafPaletteVersionProvider);
        ref.watch(accentColorVersionProvider);
        final userPrefs = ref.watch(userPrefsProvider);
        final isDark = _effectivePaletteIsDark(context, userPrefs);
        final palette = mushafPaletteById(
          userPrefs.mushafPaletteId,
          accentId: userPrefs.accentColorId,
        );
        // أسطر `is_centered` (قصيرة بطبعها — غالباً آخر سطر بالسورة، وكل
        // أسطر الفاتحة) لا تُمطّ لملء العرض بالمصحف الحقيقي، بل تُرسم
        // بحجمها الطبيعي مُوسّطة. تجاهلنا هالعلامة سابقاً ففرضنا
        // BoxFit.fitWidth على الكل، فسطر من ٤ كلمات بس كان يتمطّط بعنف
        // ليملأ العرض كاملاً — والارتفاع يكبر مع العرض بنفس النسبة
        // (fitWidth يكبّر البعدين معاً) فيفيض ويتراكب مع السطر يلي جنبه.
        final isCentered = line.isCentered == 1;
        final baseFontSize = (line.page <= 2) ? 35.0 : 28.0;
        // آية التلاوة الحالية (لو في تشغيل صوتي جارٍ) — لتظليلها بالسطر.
        // `select` يمنع إعادة بناء كل سطور الصفحة لمجرّد تبديل تشغيل/إيقاف
        // أو تغيير السرعة؛ فقط تغيّر معرّف الآية نفسه يعيد البناء هون.
        // تظليل التلاوة الصوتية أو تظليل القفز اليدوي المؤقت (متشابهات) —
        // أيّهما مضبوط يُظهَر بنفس اللون؛ الصوتي أولى لو تعارضا (نادر جداً
        // عملياً: قفز متشابهات أثناء تشغيل صوتي فعلي بنفس اللحظة).
        final highlightAyahId =
            ref.watch(
              quranAudioControllerProvider.select((s) => s.currentAyahId),
            ) ??
            ref.watch(highlightedAyahProvider);
        final memorizationOn = ref.watch(memorizationModeProvider);
        final revealedAyahs = ref.watch(revealedAyahsProvider);
        return Center(
          child: FittedBox(
            fit: isCentered ? BoxFit.scaleDown : BoxFit.contain,
            child: _TappableAyahLine(
              words: words,
              highlightAyahId: highlightAyahId,
              memorizationOn: memorizationOn,
              revealedAyahs: revealedAyahs,
              pickingHifz: pickingHifz,
              noteAyahIds: noteAyahIds,
              noteMarkerColor: themeAccent(context),
              ayahTagColors: ayahTagColors,
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: baseFontSize,
                color: palette.fg(isDark),
                height: 1.22,
              ),
            ),
          ),
        );
    }
  }
}

/// نفس نص السطر تماماً (نفس الخط والحجم واللون) — بس مفكّك لـ `TextSpan`
/// لكل كلمة بدل نص واحد متّصل، ليدعم **الضغط المطوّل** على كلمة ففتح شيت
/// إجراءات آيتها (تفسير/تشغيل/نسخ/مشاركة/علامة) — الضغطة العادية مقصودة
/// لتبديل رؤية القوائم العائمة فقط (`mushaf_screen.dart`)، لا لفتح الشيت
/// (بطلب صاحب المشروع صراحة، راجع سجل القرار بتعليق الفرع أسفل). أما
/// وضعا كشف الحفظ/اختيار نطاق الحفظ فيبقيان ضغطة عادية فورية — يُعلِّمان
/// [wordTapConsumedThisGesture] لمنع تعارضهما مع تبديل القوائم بنفس
/// اللمسة (تابَّان متطابقان بنفس السلسلة يتعارضان، بخلاف تاب/ضغط-مطوّل
/// اللذين يتفكّكان طبيعياً بحلبة الإيماءات). **لا يغيّر أي شيء بصري
/// بالخط نفسه**، فقط يضيف كاشف ضغط لكل كلمة.
class _TappableAyahLine extends ConsumerStatefulWidget {
  const _TappableAyahLine({
    required this.words,
    required this.style,
    this.highlightAyahId,
    this.memorizationOn = false,
    this.revealedAyahs = const {},
    this.pickingHifz = false,
    this.noteAyahIds = const {},
    this.noteMarkerColor,
    this.ayahTagColors = const {},
  });
  final List<MushafWord> words;
  final TextStyle style;

  /// آية → لون تصنيفها — راجع `_ayahColorTagMapProvider` أعلى الملف. خلفية
  /// دائمة (بلا انتظار تشغيل صوتي أو قفز مؤقت)، أضعف شفافية من
  /// [highlightAyahId] (`0.22`) كي لا تطغى على التمييز اللحظي لو تصادفا
  /// بنفس الآية.
  final Map<int, Color> ayahTagColors;

  /// معرّفات آيات عليها ملاحظة — تُرسَم علامة صغيرة عند رمز نهاية الآية
  /// لكل واحدة منها (راجع `_notedAyahIdsProvider`).
  final Set<int> noteAyahIds;
  final Color? noteMarkerColor;

  /// معرّف الآية المشغَّلة صوتياً الآن — كلماتها بهالسطر تُلوَّن بخلفية
  /// مميّزة. `null` = لا تظليل (لا تشغيل جارٍ، أو قارئ بلا تقسيم بالآية).
  final int? highlightAyahId;

  /// وضع الحفظ مفعَّل؟ لو نعم، كل كلمة آيتها ليست بـ [revealedAyahs] تُستبدل
  /// بغطاء (■) يكشف آيته بالضغط عليه بدل فتح شيت الإجراءات — راجع
  /// `mushaf_settings.dart`.
  final bool memorizationOn;
  final Set<int> revealedAyahs;

  /// اختيار نطاق حفظ من المصحف نشط (`hifzPickerProvider.active`)؟ لو نعم،
  /// الضغط على كلمة يختار آيتها كطرف نطاق بدل فتح شيت الإجراءات — راجع
  /// `mushaf_settings.dart` (`HifzPickerNotifier.pick`).
  final bool pickingHifz;

  @override
  ConsumerState<_TappableAyahLine> createState() => _TappableAyahLineState();
}

class _TappableAyahLineState extends ConsumerState<_TappableAyahLine> {
  final List<GestureRecognizer> _recognizers = [];

  @override
  void didUpdateWidget(covariant _TappableAyahLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    _disposeRecognizers();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final highlightColor = themeAccent(context).withValues(alpha: 0.28);
    final pendingFrom = widget.pickingHifz
        ? ref.watch(hifzPickerProvider.select((s) => s.pendingFrom))
        : null;
    final pendingColor = AppColors.teal.withValues(alpha: 0.28);
    final spans = <InlineSpan>[];

    for (var i = 0; i < widget.words.length; i++) {
      final word = widget.words[i];
      final isHighlighted =
          widget.highlightAyahId != null &&
          word.ayahId == widget.highlightAyahId;
      final isPendingStart = pendingFrom != null && word.ayahId == pendingFrom;
      // لون التصنيف الدائم لهذه الآية (لو مصنَّفة) — يُعرَض فقط لو ما في
      // تظليل لحظي أقوى (تشغيل/قفز) أو بداية اختيار نطاق حفظ فوقه، بنفس
      // ترتيب أولوية `buildWordSpan` أدناه.
      final tagColor = widget.ayahTagColors[word.ayahId];
      final isHidden =
          widget.memorizationOn && !widget.revealedAyahs.contains(word.ayahId);

      // اختيار glyph الطبعة الصحيحة (glyph_v1 لو V1 ومُعبَّأ، وإلا V2) صار
      // مسؤولية `QuranRepository.pageLayout`/`pageLayoutV4` — `word.glyph`
      // هون دايماً الرمز النهائي الجاهز للرسم مباشرة، بلا فرع طبعة هون.
      final glyphText = word.glyph;

      InlineSpan buildWordSpan(GestureRecognizer? recognizer) {
        return TextSpan(
          text: glyphText,
          recognizer: recognizer,
          style: TextStyle(
            backgroundColor: isPendingStart
                ? pendingColor
                : (isHighlighted
                      ? highlightColor
                      : (tagColor?.withValues(alpha: 0.22))),
          ),
        );
      }

      if (isHidden) {
        // غطاء ناعم وأنيق يحفظ تناسق واصطفاف أسطر المصحف بالكامل:
        // نستخدم نفس الغليف الأصلي [glyphText] مع تعتيمه كحجاب خفيف
        // واللمسة الواحدة تكشف الآية بأكملها بسلاسة تامة.
        final recognizer = TapGestureRecognizer()
          ..onTap = () {
            wordTapConsumedThisGesture = true;
            ref.read(revealedAyahsProvider.notifier).reveal(word.ayahId);
          };
        _recognizers.add(recognizer);
        spans.add(
          TextSpan(
            text: glyphText,
            recognizer: recognizer,
            style: TextStyle(
              color: (widget.style.color ?? Colors.black).withValues(
                alpha: 0.04,
              ),
              backgroundColor: (widget.style.color ?? Colors.black).withValues(
                alpha: 0.12,
              ),
            ),
          ),
        );
      } else if (widget.memorizationOn) {
        // الآية مكشوفة في وضع الحفظ: لمسة تعيد إخفاءها للاختبار والتكرار
        final recognizer = TapGestureRecognizer()
          ..onTap = () {
            wordTapConsumedThisGesture = true;
            ref.read(revealedAyahsProvider.notifier).hide(word.ayahId);
          };
        _recognizers.add(recognizer);
        spans.add(buildWordSpan(recognizer));
      } else if (widget.pickingHifz) {
        // وضع اختيار نطاق الحفظ: يبقى ضغطة عادية فورية (لا مطوّلة) — وضع
        // مقصود مُفعَّل صراحة أصلاً، لا تعارض مع لمسة إخفاء/إظهار القوائم.
        final recognizer = TapGestureRecognizer()
          ..onTap = () {
            wordTapConsumedThisGesture = true;
            ref.read(hifzPickerProvider.notifier).pick(word.ayahId);
          };
        _recognizers.add(recognizer);
        spans.add(buildWordSpan(recognizer));
      } else {
        // القراءة العادية: **ضغطة مطوّلة** تفتح شيت إجراءات الآية (تفسير/
        // تشغيل/نسخ/مشاركة/علامة) — بطلب صاحب المشروع صراحة بعد تجربة
        // الضغطة العادية فعلياً: فتحها بسهولة أثناء أي محاولة لمس عادية
        // بالصفحة (لتصفّح/تبديل القوائم) كان مزعجاً أكتر ممّا كان مفيداً.
        // الضغطة العادية على كلمة تبقى بلا أثر خاص بها — تُترك بالكامل
        // لـ`GestureDetector` الأب بـ`mushaf_screen.dart` لتبديل رؤية
        // القوائم العائمة (لا حاجة لـ[wordTapConsumedThisGesture] هون: تاب
        // وضغطة مطوّلة نوعا إيماءة مختلفان يتفكّكان طبيعياً بحلبة الإيماءات
        // حسب مدة الضغط، بخلاف تعارض تابَّين متطابقين بالفرعين أعلاه).
        final recognizer = LongPressGestureRecognizer()
          ..onLongPressStart = (details) => AyahActionsSheet.show(
                context,
                word.ayahId,
                anchorGlobalPosition: details.globalPosition,
                wordPosition: word.charType == 'word' ? word.position : null,
              );
        _recognizers.add(recognizer);
        spans.add(buildWordSpan(recognizer));
      }

      // علامة "عندي ملاحظة" — تُرسَم مباشرة بعد رمز نهاية الآية الزخرفي
      // (`charType == 'ayah_marker'`، عنصر وحيد لكل آية بكامل المصحف) فتظهر
      // بمجرد فتح الصفحة بلا حاجة للضغط عليها. أيقونة بخط النظام لا QCF
      // (نفس سبب غطاء وضع الحفظ أعلاه) — الغليف المخصَّص لا يحوي رمزاً كهذا.
      if (word.charType == 'ayah_marker' &&
          widget.noteAyahIds.contains(word.ayahId)) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Icon(
                Icons.edit_note_rounded,
                size: 18,
                color: widget.noteMarkerColor ?? widget.style.color,
              ),
            ),
          ),
        );
      }

      if (i != widget.words.length - 1) {
        // نلوّن الفاصلة بلون الكلمة قبلها — يخلّي التظليل شريطاً متّصلاً
        // بدل فجوات بيضاء بين كلمات نفس الآية المشغَّلة.
        spans.add(
          TextSpan(
            text: ' ',
            style: isHighlighted
                ? TextStyle(backgroundColor: highlightColor)
                : (tagColor != null
                      ? TextStyle(
                          backgroundColor: tagColor.withValues(alpha: 0.22),
                        )
                      : null),
          ),
        );
      }
    }
    return Text.rich(
      TextSpan(children: spans, style: widget.style),
      textDirection: TextDirection.rtl,
    );
  }
}

/// عرض بديل لصفحة غير مضمَّنة (٥١-٦٠٤). **الحالة الطبيعية الآن**: التنزيل
/// الكسول بالأولوية (`MushafScreen.requestPageWithPriority`) يبدأ تلقائياً
/// فور فتح هذه الصفحة (أو الاقتراب منها)، فمؤشر خافت بزاوية الشاشة فقط
/// كافٍ (لا شرح/زر يدوي — بلا داعٍ طالما التنزيل جارٍ فعلاً بالخلفية).
/// **الحالة الاستثنائية**: لو لم يبدأ تنزيل تلقائي أصلاً لهذه الصفحة بعد
/// (مثلاً قفزة مباشرة من فهرس/بحث بعيدة عن مدى الأولوية، أو فشل التنزيل
/// التلقائي سابقاً) يظهر الزر اليدوي كخيار احتياطي واضح.
/// تقدّم تنزيل حزمة خطوط المصحف — يظهر أثناء `isBulkRunning` بدل الدائرة
/// الصامتة، مع نسبة مئوية وزر «إيقاف مؤقت» (لا إلغاء: الاستئناف يكمل من
/// حيث توقّف، راجع `FontDownloadController.cancelBulk`).
class _BulkDownloadProgress extends ConsumerWidget {
  const _BulkDownloadProgress();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(fontDownloadControllerProvider);
    final progress = state.downloadProgress.clamp(0.0, 1.0);
    final percent = (progress * 100).round();

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.downloading_rounded,
              size: 34,
              color: AppColors.inkSoft,
            ),
            const SizedBox(height: 10),
            const Text(
              'جارٍ تنزيل خطوط المصحف',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.inkSoft,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress > 0 ? progress : null,
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$percent٪',
              style: const TextStyle(
                color: AppColors.inkSoft,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => ref
                  .read(fontDownloadControllerProvider.notifier)
                  .cancelBulk(),
              icon: const Icon(Icons.pause_rounded, size: 18),
              label: const Text('إيقاف مؤقت'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageDownloadPrompt extends ConsumerWidget {
  const _PageDownloadPrompt({required this.page});
  final int page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alreadyDownloading = ref.watch(
      fontDownloadControllerProvider.select((s) => s.isBulkRunning),
    );
    final autoDownloading = ref.watch(
      fontDownloadControllerProvider.select((s) => s.inFlightPages.contains(page)),
    );

    // حزمة كاملة جارية: التقدّم الحقيقي + إيقاف مؤقت أهم من مؤشر صغير
    // بزاوية الشاشة، حتى لو كانت هذه الصفحة ضمن طابور الأولوية.
    if (alreadyDownloading) {
      return const _BulkDownloadProgress();
    }

    if (autoDownloading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: themeAccent(context),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'جارٍ تحميل خط صفحة $page…',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.inkSoft, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_download_outlined,
              size: 36,
              color: themeAccent(context),
            ),
            const SizedBox(height: 10),
            Text(
              'خط صفحة $page غير منزَّل محلياً بعد',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.inkSoft,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('تنزيل هذه الصفحة الآن'),
              onPressed: () async {
                final edition = ref.read(mushafFontEditionProvider);
                final ok = await ref
                    .read(fontDownloadControllerProvider.notifier)
                    .downloadPage(page, edition);
                if (!context.mounted) return;
                if (ok) {
                  ref.invalidate(pageFontFamilyProvider(page));
                }
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.download_for_offline_outlined, size: 17),
              label: const Text('تنزيل باقي المصحف تدريجياً'),
              onPressed: alreadyDownloading
                  ? null
                  : () async {
                      final edition = ref.read(mushafFontEditionProvider);
                      await ref
                          .read(fontDownloadControllerProvider.notifier)
                          .downloadRemaining(edition);
                      ref.invalidate(pageFontFamilyProvider(page));
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class MushafSurahHeaderBanner extends StatelessWidget {
  const MushafSurahHeaderBanner({
    super.key,
    required this.surahNumber,
    required this.surahName,
    this.revelationPlace,
    this.ayahCount,
    this.revelationOrder,
    this.isDark,
  });

  final int surahNumber;
  final String surahName;
  final bool? isDark;

  /// مكان النزول من قاعدة البيانات (makkah/madinah) — يُعرض «مَكِّيَّةٌ/مَدَنِيَّةٌ»
  final String? revelationPlace;

  /// عدد آيات السورة
  final int? ayahCount;

  /// ترتيب نزول السورة
  final int? revelationOrder;

  static const String _frameEndL = 'assets/images/surah_frame_end_l_emerald.webp';
  static const String _frameEndR = 'assets/images/surah_frame_end_r_emerald.webp';
  static const String _frameMid = 'assets/images/surah_frame_mid_emerald.png';

  static const Color _inkName = Color(0xFF0E4A3D);
  static const Color _inkSide = Color(0xFF6B531A);

  /// ارتفاع اللوحة — مخفّض إلى 27.0 لشكل رشيق متناسق مع هوية التطبيق الخضراء
  static const double _bannerHeight = 27.0;

  /// عرض الطرف الزخرفي المنسوب لارتفاع الترويسة: 455/297 × 27 ≈ 41.4
  static double get _endWidthLog => _bannerHeight * 455 / 297;

  @override
  Widget build(BuildContext context) {
    // الهامش السالب ممنوع في `Container` (assertion في Flutter الحديث) —
    // نوسّع اللوحة ٦px من كل جهة عبر `OverflowBox` بدل `margin` سالب،
    // فتحافظ على امتدادها داخل هامش صفحة المصحف بلا كسر التخطيط.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.0),
      child: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          height: _bannerHeight,
          child: OverflowBox(
            minWidth: constraints.maxWidth + 12,
            maxWidth: constraints.maxWidth + 12,
            child: SizedBox(
              height: _bannerHeight,
              child: Builder(
                builder: (ctx) {
                  final darkBanner =
                      isDark ?? Theme.of(ctx).brightness == Brightness.dark;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // 1) الإطار الكلاسيكي الأصلي بعد تحويله للأخضر الزمردي والذهبي
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Image.asset(_frameEndL, fit: BoxFit.fitHeight),
                            Expanded(
                              child: Image.asset(_frameMid, fit: BoxFit.fill),
                            ),
                            Image.asset(_frameEndR, fit: BoxFit.fitHeight),
                          ],
                        ),
                      ),
                      if (darkBanner)
                        IgnorePointer(
                          child: Container(
                            color: const Color(0xFF0E1614).withValues(alpha: 0.42),
                          ),
                        ),
                      // 2) الشمصتان المركزيتان
                      Positioned.fill(
                        child: CustomPaint(
                          painter: SurahFrameFinialPainter(
                            scale: _bannerHeight / 42.0,
                          ),
                        ),
                      ),
                      // 3) المحتوى داخل الإطار
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: _endWidthLog * 0.72,
                        ),
                        child: _BannerContent(
                          surahNumber: surahNumber,
                          revelationPlace: revelationPlace,
                          ayahCount: ayahCount,
                          revelationOrder: revelationOrder,
                          isDark: darkBanner,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerContent extends StatelessWidget {
  const _BannerContent({
    required this.surahNumber,
    required this.revelationPlace,
    required this.ayahCount,
    this.revelationOrder,
    this.isDark = false,
  });

  final bool isDark;

  TextStyle get _nameGlyphStyle => TextStyle(
    color: isDark ? const Color(0xFFEAECE9) : MushafSurahHeaderBanner._inkName,
    fontSize: 18.5,
    height: 1.05,
    fontFamily: 'SurahNameV4',
    fontFeatures: const [FontFeature.enable('liga')],
  );

  TextStyle get _sideStyle => TextStyle(
    color: isDark ? const Color(0xFFD5C496) : MushafSurahHeaderBanner._inkSide,
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    height: 1.15,
    fontFamily: 'AmiriQuran',
  );

  TextStyle get _subSideStyle => TextStyle(
    color: isDark ? const Color(0xFFAAB5B0) : const Color(0xFFB3923B),
    fontSize: 8.0,
    fontWeight: FontWeight.w600,
    height: 1.1,
    fontFamily: 'AmiriQuran',
  );

  TextStyle get _rosetteStyle => TextStyle(
    color: isDark ? const Color(0xFFCBB173) : const Color(0xFFC9A85C),
    fontSize: 11.5,
    fontFamily: 'AmiriQuran',
  );

  final int surahNumber;
  final String? revelationPlace;
  final int? ayahCount;
  final int? revelationOrder;

  Widget _buildNameRun(String glyphs) => Directionality(
    textDirection: TextDirection.rtl,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('surah-icon', style: _nameGlyphStyle),
        const SizedBox(width: 4),
        Text(glyphs, style: _nameGlyphStyle),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final glyphs = 'surah${surahNumber.toString().padLeft(3, '0')}';

        if (revelationPlace == null || ayahCount == null) {
          return Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _buildNameRun(glyphs),
            ),
          );
        }

        final revelPlaceLabel = revelationPlace == 'madinah'
            ? 'مَدَنِيَّةٌ'
            : 'مَكِّيَّةٌ';
        final revelOrderLabel = revelationOrder != null
            ? 'نُزُولُهَا ${_toArabicIndicDigits(revelationOrder!)}'
            : null;
        final surahOrderLabel =
            'تَرْتِيبُهَا ${_toArabicIndicDigits(surahNumber)}';
        final versesLabel = 'وَآيَاتُهَا ${_toArabicIndicDigits(ayahCount!)}';

        final revelWidth = measureTextWidth(revelPlaceLabel, _sideStyle);
        final versesWidth = measureTextWidth(versesLabel, _sideStyle);
        final nameWidth =
            measureTextWidth('surah-icon', _nameGlyphStyle) +
            4 +
            measureTextWidth(glyphs, _nameGlyphStyle);

        const sideInset = 56.0;
        final innerGapR = (w - nameWidth) / 2 - revelWidth - sideInset;
        final innerGapL = (w - nameWidth) / 2 - versesWidth - sideInset;

        // الوضع الضيق: صف متلاصق بالوسط مع فواصل الزهور القرآنية ۞
        if (innerGapR < 6 || innerGapL < 6) {
          return Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(revelPlaceLabel, style: _sideStyle),
                    const SizedBox(width: 4),
                    Text('۞', style: _rosetteStyle),
                    const SizedBox(width: 4),
                    Text('surah-icon', style: _nameGlyphStyle),
                    const SizedBox(width: 4),
                    Text(glyphs, style: _nameGlyphStyle),
                    const SizedBox(width: 4),
                    Text('۞', style: _rosetteStyle),
                    const SizedBox(width: 4),
                    Text(versesLabel, style: _sideStyle),
                  ],
                ),
              ),
            ),
          );
        }

        // الوضع المتسع: مكان وترتيب النزول يميناً، والآيات وترتيب المصحف يساراً، والاسم بالوسط
        // مع إزاحة كافية (56px) عن طرفي الإطار الذهبيين ليبقى النص في الجزء الفارغ الصافي تماماً
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // اليمين: مكان النزول + ترتيب النزول (في الجزء الصافي المريح)
              Positioned(
                right: sideInset,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(revelPlaceLabel, style: _sideStyle),
                      if (revelOrderLabel != null)
                        Text(revelOrderLabel, style: _subSideStyle),
                    ],
                  ),
                ),
              ),
              // اليسار: عدد الآيات + ترتيب السورة في المصحف (في الجزء الصافي المريح)
              Positioned(
                left: sideInset,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(versesLabel, style: _sideStyle),
                      Text(surahOrderLabel, style: _subSideStyle),
                    ],
                  ),
                ),
              ),
              // المنتصف: اسم السورة
              Positioned.fill(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _buildNameRun(glyphs),
                  ),
                ),
              ),
              // فاصل الزهرة القرآنية في الفراغ الأيمن
              if (innerGapR >= 14)
                Positioned(
                  right: sideInset + revelWidth,
                  width: innerGapR,
                  top: 0,
                  bottom: 0,
                  child: Center(child: Text('۞', style: _rosetteStyle)),
                ),
              // فاصل الزهرة القرآنية في الفراغ الأيسر
              if (innerGapL >= 14)
                Positioned(
                  left: sideInset + versesWidth,
                  width: innerGapL,
                  top: 0,
                  bottom: 0,
                  child: Center(child: Text('۞', style: _rosetteStyle)),
                ),
            ],
          ),
        );
      },
    );
  }
}

class MushafPageBorderPainter extends CustomPainter {
  const MushafPageBorderPainter({required this.accent, required this.isDark});
  final Color accent;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final gold = isDark
        ? const Color(0xFFD4AF67).withValues(alpha: 0.62)
        : const Color(0xFFA8802D).withValues(alpha: 0.72);
    final inkBand = isDark
        ? const Color(0xFF4CA88B).withValues(alpha: 0.24)
        : accent.withValues(alpha: 0.16);
    final innerLine = isDark
        ? const Color(0xFFCBB173).withValues(alpha: 0.36)
        : const Color(0xFF9E7A2A).withValues(alpha: 0.45);

    const outer = 2.0;
    const mid = 5.0;
    const inner = 7.5;

    final outerRect = Rect.fromLTWH(outer, outer, size.width - outer * 2, size.height - outer * 2);
    final midRect = Rect.fromLTWH(mid, mid, size.width - mid * 2, size.height - mid * 2);
    final innerRect = Rect.fromLTWH(inner, inner, size.width - inner * 2, size.height - inner * 2);

    // شريط هامشي رقيق كإطارات المصحف المطبوع
    canvas.drawRect(
      outerRect,
      Paint()
        ..color = gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawRect(
      midRect,
      Paint()
        ..color = inkBand
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawRect(
      innerRect,
      Paint()
        ..color = innerLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7,
    );

    // عقد زاوية مربعة صغيرة على الطراز العثماني المطبوع
    const k = 7.5;
    final corners = [
      Offset(outer, outer),
      Offset(size.width - outer - k, outer),
      Offset(outer, size.height - outer - k),
      Offset(size.width - outer - k, size.height - outer - k),
    ];
    final knotFill = Paint()..color = gold.withValues(alpha: 0.28);
    final knotStroke = Paint()
      ..color = gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;
    for (final c in corners) {
      final r = Rect.fromLTWH(c.dx, c.dy, k, k);
      canvas.drawRect(r, knotFill);
      canvas.drawRect(r, knotStroke);
      canvas.drawCircle(r.center, 1.15, Paint()..color = gold);
    }
  }

  @override
  bool shouldRepaint(covariant MushafPageBorderPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.isDark != isDark;
}


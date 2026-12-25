import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/data/user/user_prefs.dart' show sharedPreferencesProvider;
import '../../../core/platform/gallery_saver.dart';
import '../../../core/text/arabic_normalizer.dart'
    show sanitizeSurahNameForDisplay;
import '../../../core/text/time_format.dart' show toArabicDigits;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/islamic_pattern.dart';
import '../../wallpapers/wallpapers_screen.dart';
import '../models/story_content.dart';
import 'widgets/islamic_luxury_card.dart';

final _ayahByIdProvider = FutureProvider.family<Ayah, int>((ref, id) {
  return ref.watch(quranRepositoryProvider).ayahById(id);
});

final _surahByIdProvider = FutureProvider.family<Surah, int>((ref, id) {
  return ref.watch(quranRepositoryProvider).surahById(id);
});

enum StoryRatio { story, square }

enum _StudioSection { wallpapers, designer }

class _InspiringPreset {
  const _InspiringPreset({
    required this.title,
    required this.badge,
    required this.mainText,
  });

  final String title;
  final String badge;
  final String mainText;
  String get topTitle => 'هُمَام';
  String get footer => 'ذكّر غيرك';
}

const List<_InspiringPreset> _kPresets = [
  _InspiringPreset(
    title: 'الصلاة على النبي',
    badge: 'كرر تؤجر',
    mainText: 'اللَّهُمَّ صَلِّ وَسَلِّمْ وَبَارِكْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
  ),
  _InspiringPreset(
    title: 'سيد الاستغفار',
    badge: 'صحيح البخاري',
    mainText:
        'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ',
  ),
  _InspiringPreset(
    title: 'كنز الجنة',
    badge: 'الباقيات الصالحات',
    mainText: 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ الْعَلِيِّ الْعَظِيمِ',
  ),
  _InspiringPreset(
    title: 'التسبيح والتحميد',
    badge: 'متفق عليه',
    mainText: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ',
  ),
  _InspiringPreset(
    title: 'دعاء الهداية والثبات',
    badge: 'دعاء نبوي مأثور',
    mainText: 'يَا مُقَلِّبَ الْقُلُوبِ ثَبِّتْ قَلْبِي عَلَى دِينِكَ',
  ),
  _InspiringPreset(
    title: 'دعاء الجوامع',
    badge: 'حصن المسلم',
    mainText:
        'اللَّهُمَّ إِنِّي أَسْأَلُكَ الْهُدَى وَالتُّقَى وَالْعَفَافَ وَالْغِنَى',
  ),
  _InspiringPreset(
    title: 'توحيد الله',
    badge: 'خير الدعاء',
    mainText:
        'لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ',
  ),
];

/// خلفيات هُمَام واستوديو بطاقات المحراب (9:16):
/// - يفتح افتراضياً على «خلفيات هُمَام» بأسلوب معرض متدرّج هادئ (Pinterest-style)
///   مع معاينة الألوان المتعددة فورياً على كل خلفية محراب 9:16.
/// - يتيح اختيار أي آية من المصحف وتعديل النص والألوان والضبابية والتعتيم
///   مع خيار إظهار التفسير المختصر (بأسلوب هادئ وأدب توثيق تلقائي للسورة).
class AyahStoryMakerScreen extends ConsumerStatefulWidget {
  const AyahStoryMakerScreen({
    super.key,
    this.initialAyahId,
    this.initialContent,
    this.openWallpapersTab = false,
  });

  final int? initialAyahId;
  final StoryContent? initialContent;
  final bool openWallpapersTab;

  @override
  ConsumerState<AyahStoryMakerScreen> createState() =>
      _AyahStoryMakerScreenState();
}

class _AyahStoryMakerScreenState extends ConsumerState<AyahStoryMakerScreen> {
  final GlobalKey _previewKey = GlobalKey();

  late _StudioSection _section = (widget.openWallpapersTab ||
          (widget.initialAyahId == null && widget.initialContent == null))
      ? _StudioSection.wallpapers
      : _StudioSection.designer;

  int? _selectedAyahId;
  StoryRatio _ratio = StoryRatio.story;
  String _fontFamily = 'AmiriQuran';
  double _fontSize = 24.0;
  bool _isExporting = false;
  bool _showFrame = true;
  bool _showMihrab = true;
  HumamCardTemplate _template = HumamCardTemplate.mihrab;
  bool _showTopBrand = true;
  bool _showFooter = true;
  bool _showLockPreview = false;
  List<FathakkirWallpaperItem> _savedCustomWallpapers = const [];
  static const String _kCustomWallpapersKey = 'humam_custom_wallpapers_v1';
  bool _showShortTafsir = false;
  String? _loadedTafsirText;
  double _overlayDarkness = 0.48;
  double _bgBlur = 0.0;

  HumamWallpaperPalette _activePalette = kHumamWallpaperPalettes.first;
  HumamWallpaperPalette? _galleryOverridePalette;
  String _galleryCategory = 'الكل';

  String? _customMainText;
  String? _customBadgeText;
  String? _customSubText;
  String _topTitle = 'هُمَام';
  String _footerText = 'ذكّر غيرك';
  String? _customBgPath;

  @override
  void initState() {
    super.initState();
    _selectedAyahId = widget.initialAyahId;

    if (widget.initialContent != null) {
      final c = widget.initialContent!;
      _customMainText = c.mainText;
      _customSubText = c.subText.isNotEmpty ? c.subText : null;
      _customBadgeText = c.sourceReference.isNotEmpty
          ? c.sourceReference
          : 'كرر تؤجر';
    } else if (_selectedAyahId == null) {
      final fallback = kFathakkirWallpapers.first;
      _customMainText = fallback.mainText;
      _customBadgeText = fallback.badgeText;
      _topTitle = fallback.topTitle;
      _footerText = fallback.footerText;
    } else {
      _prefetchTafsir(_selectedAyahId!);
    }
    _loadSavedCustomWallpapers();
  }

  void _loadSavedCustomWallpapers() {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final raw = prefs.getString(_kCustomWallpapersKey);
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map((m) {
            final colorsRaw = (m['colors'] as List<dynamic>? ?? const [])
                .map((e) => Color((e as num).toInt()))
                .toList();
            return FathakkirWallpaperItem(
              id: (m['id'] as String?) ?? '',
              title: (m['title'] as String?) ?? 'تصميمي',
              caption: (m['badge'] as String?) ?? '',
              badgeText: (m['badge'] as String?) ?? '',
              mainText: (m['main'] as String?) ?? '',
              topTitle: (m['top'] as String?) ?? 'هُمَام',
              footerText: (m['footer'] as String?) ?? 'ذكّر غيرك',
              colors: colorsRaw.length >= 2
                  ? colorsRaw
                  : kHumamWallpaperPalettes.first.colors,
              textColor: Color((m['textColor'] as num?)?.toInt() ?? 0xFFFBF6EA),
              accentColor: Color((m['accent'] as num?)?.toInt() ?? 0xFFDFC487),
              isLight: (m['isLight'] as bool?) ?? false,
              category: 'تصاميمي',
            );
          })
          .toList();
      if (mounted) setState(() => _savedCustomWallpapers = list);
    } catch (_) {}
  }

  Future<void> _saveCurrentToMyGallery(String mainText, String badgeText) async {
    final item = FathakkirWallpaperItem(
      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      title: badgeText.isNotEmpty ? badgeText : 'تصميم مخصص',
      caption: badgeText,
      badgeText: badgeText,
      mainText: mainText,
      topTitle: _topTitle,
      footerText: _footerText,
      colors: _activePalette.colors,
      textColor: _activePalette.textColor,
      accentColor: _activePalette.accentColor,
      isLight: _activePalette.isLight,
      category: 'تصاميمي',
    );
    final updated = [item, ..._savedCustomWallpapers];
    setState(() => _savedCustomWallpapers = updated);
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final encoded = jsonEncode(
        updated
            .map(
              (w) => {
                'id': w.id,
                'title': w.title,
                'badge': w.badgeText,
                'main': w.mainText,
                'top': w.topTitle,
                'footer': w.footerText,
                'colors': w.colors.map((c) => c.toARGB32()).toList(),
                'textColor': w.textColor.toARGB32(),
                'accent': w.accentColor.toARGB32(),
                'isLight': w.isLight,
              },
            )
            .toList(),
      );
      await prefs.setString(_kCustomWallpapersKey, encoded);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تمت إضافة تصميمك إلى «خلفياتي» بنجاح'),
        ),
      );
    } catch (_) {}
  }

  Future<void> _prefetchTafsir(int ayahId) async {
    try {
      final repo = ref.read(quranRepositoryProvider);
      final tafsir =
          await repo.tafsirForAyah(ayahId, edition: 'mukhtasar') ??
          await repo.tafsirForAyah(ayahId, edition: 'muyassar');
      if (!mounted || _selectedAyahId != ayahId) return;
      final text = tafsir?.content.trim();
      setState(() {
        _loadedTafsirText = (text != null && text.isNotEmpty) ? text : null;
      });
    } catch (_) {
      // التفسير اختياري إن لم يكن محمّلاً بعد.
    }
  }

  HumamWallpaperPalette _paletteFromWallpaper(FathakkirWallpaperItem item) {
    return _galleryOverridePalette ??
        kHumamWallpaperPalettes.firstWhere(
          (p) =>
              p.colors.first == item.colors.first &&
              p.colors.last == item.colors.last,
          orElse: () => HumamWallpaperPalette(
            id: item.id,
            name: item.title,
            colors: item.colors,
            textColor: item.textColor,
            accentColor: item.accentColor,
            isLight: item.isLight,
          ),
        );
  }

  void _loadWallpaperIntoDesigner(FathakkirWallpaperItem item) {
    setState(() {
      _selectedAyahId = null;
      _loadedTafsirText = null;
      _showShortTafsir = false;
      _customMainText = item.mainText;
      _customBadgeText = item.badgeText;
      _customSubText = null;
      _topTitle = item.topTitle;
      _footerText = item.footerText;
      _activePalette = _paletteFromWallpaper(item);
      _customBgPath = null;
      _ratio = StoryRatio.story;
      _showMihrab = true;
      _section = _StudioSection.designer;
    });
  }

  Future<void> _openAyahPicker({bool switchToDesigner = true}) async {
    final surahs = await ref.read(allSurahsProvider.future);
    if (!mounted || surahs.isEmpty) return;

    final chosen = await showModalBottomSheet<({Surah surah, Ayah ayah})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WallpaperAyahPickerSheet(surahs: surahs),
    );
    if (chosen == null || !mounted) return;

    setState(() {
      _selectedAyahId = chosen.ayah.id;
      _customMainText = chosen.ayah.textUthmani;
      _customBadgeText =
          '${sanitizeSurahNameForDisplay(chosen.surah.nameAr)} · آية ${toArabicDigits(chosen.ayah.ayah)}';
      _customSubText = null;
      _loadedTafsirText = null;
      if (_galleryOverridePalette != null && switchToDesigner) {
        _activePalette = _galleryOverridePalette!;
      }
      if (switchToDesigner) {
        _section = _StudioSection.designer;
      }
    });
    _prefetchTafsir(chosen.ayah.id);
  }

  Future<void> _pickCustomBackground() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.image);
      final path = picked?.path;
      if (path != null && mounted) {
        setState(() {
          _customBgPath = path;
          _overlayDarkness = 0.45;
          _bgBlur = 0.0;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('تم تعيين صورتك خلفيةً للبطاقة'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('تعذّر اختيار الصورة: $e'),
          ),
        );
      }
    }
  }

  Future<Uint8List?> _captureImageBytes() async {
    final boundary =
        _previewKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 4.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _saveToGallery() async {
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureImageBytes();
      if (bytes == null) return;
      final filename = 'humam_card_${DateTime.now().millisecondsSinceEpoch}.png';
      final res = await savePngToGallery(bytes, displayName: filename);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            !res.saved
                ? 'تعذّر حفظ البطاقة — تحقّق من مساحة التخزين وإذن الصور'
                : res.inGallery
                ? 'تم حفظ البطاقة (9:16) في ألبوم الصور بنجاح'
                : 'حُفظت البطاقة داخل مجلد التطبيق',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('تعذّر حفظ البطاقة: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _shareCard(String textShare) async {
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureImageBytes();
      if (bytes == null) return;
      final tempDir = await getTemporaryDirectory();
      final filePath =
          '${tempDir.path}/humam_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(filePath).writeAsBytes(bytes);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text:
              '$textShare\n\n﴿وَذَكِّرْ فَإِنَّ الذِّكْرَىٰ تَنفَعُ الْمُؤْمِنِينَ﴾ — عبر تطبيق هُمَام',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('تعذّر مشاركة البطاقة: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showTextEditorSheet(String currentMain, String currentBadge) {
    final textCtrl = TextEditingController(text: currentMain);
    final badgeCtrl = TextEditingController(text: currentBadge);
    final titleCtrl = TextEditingController(text: _topTitle);
    final footerCtrl = TextEditingController(text: _footerText);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 14,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppCard.border(ctx),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'تعديل نصوص البطاقة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: textCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'النص الرئيسي',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: badgeCtrl,
                decoration: InputDecoration(
                  labelText: 'المصدر أو المرجع',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'الترويسة',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: footerCtrl,
                      decoration: InputDecoration(
                        labelText: 'التذييل',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AppPrimaryButton(
                label: 'تطبيق النصوص',
                icon: Icons.check_rounded,
                expanded: true,
                onPressed: () {
                  setState(() {
                    _customMainText = textCtrl.text.trim();
                    _customBadgeText = badgeCtrl.text.trim();
                    _topTitle = titleCtrl.text.trim();
                    _footerText = footerCtrl.text.trim();
                  });
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      textCtrl.dispose();
      badgeCtrl.dispose();
      titleCtrl.dispose();
      footerCtrl.dispose();
    });
  }

  void _showPresetsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppCard.border(ctx),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'نصوص جاهزة مختارة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _kPresets.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: AppCard.border(ctx)),
                  itemBuilder: (_, i) {
                    final preset = _kPresets[i];
                    return ListTile(
                      title: Text(
                        preset.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        preset.badge,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: themeAccent(ctx),
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        setState(() {
                          _selectedAyahId = null;
                          _loadedTafsirText = null;
                          _showShortTafsir = false;
                          _customMainText = preset.mainText;
                          _customBadgeText = preset.badge;
                          _customSubText = null;
                          _topTitle = preset.topTitle;
                          _footerText = preset.footer;
                        });
                        Navigator.pop(ctx);
                      },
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

  @override
  Widget build(BuildContext context) {
    if (_selectedAyahId == null) {
      return _buildEditorScaffold(
        context,
        defaultMainText: kFathakkirWallpapers.first.mainText,
        defaultBadgeText: kFathakkirWallpapers.first.badgeText,
      );
    }

    final ayahAsync = ref.watch(_ayahByIdProvider(_selectedAyahId!));
    return ayahAsync.when(
      loading: () => const Scaffold(
        body: LoadingState(label: 'جارٍ تجهيز البطاقة…'),
      ),
      error: (e, _) => Scaffold(
        appBar: const GradientAppBar(title: 'استوديو البطاقات'),
        body: ErrorState(
          title: 'تعذّر تحميل الآية',
          subtitle: '$e',
        ),
      ),
      data: (ayah) {
        final rawSurah =
            ref.watch(_surahByIdProvider(ayah.surah)).value?.nameAr ?? '';
        final surahName = sanitizeSurahNameForDisplay(rawSurah);
        return _buildEditorScaffold(
          context,
          defaultMainText: ayah.textUthmani,
          defaultBadgeText: '$surahName · آية ${toArabicDigits(ayah.ayah)}',
        );
      },
    );
  }

  Widget _buildEditorScaffold(
    BuildContext context, {
    required String defaultMainText,
    required String defaultBadgeText,
  }) {
    final mainText = _customMainText ?? defaultMainText;
    final badgeText = _customBadgeText ?? defaultBadgeText;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: GradientAppBar(
          title: _section == _StudioSection.wallpapers
              ? 'خلفيات هُمَام'
              : 'استوديو المحراب',
          centerTitle: true,
          actions: [
            if (_section == _StudioSection.wallpapers)
              IconButton(
                tooltip: 'اختيار آية للخلفية',
                icon: const Icon(Icons.menu_book_rounded),
                onPressed: () => _openAyahPicker(switchToDesigner: true),
              )
            else ...[
              IconButton(
                tooltip: 'معاينة شاشة القفل',
                icon: Icon(
                  _showLockPreview
                      ? Icons.visibility_rounded
                      : Icons.phone_android_rounded,
                ),
                onPressed: () =>
                    setState(() => _showLockPreview = !_showLockPreview),
              ),
              IconButton(
                tooltip: 'مشاركة البطاقة',
                icon: const Icon(Icons.share_rounded),
                onPressed: _isExporting ? null : () => _shareCard(mainText),
              ),
              IconButton(
                tooltip: 'حفظ في المعرض',
                icon: _isExporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.download_rounded),
                onPressed: _isExporting ? null : _saveToGallery,
              ),
            ],
          ],
        ),
        body: IslamicPatternBackground(
          child: Column(
            children: [
              // مبدّل القسم العلوي: خلفيات هُمَام (الافتراضي) | تصميم بطاقة
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceDark
                        : const Color(0xFFECE8DE),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppCard.border(context)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _TopSegmentButton(
                          label: 'خلفيات هُمَام',
                          icon: Icons.wallpaper_rounded,
                          selected: _section == _StudioSection.wallpapers,
                          accent: accent,
                          onTap: () => setState(
                            () => _section = _StudioSection.wallpapers,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _TopSegmentButton(
                          label: 'استوديو البطاقة',
                          icon: Icons.auto_awesome_mosaic_outlined,
                          selected: _section == _StudioSection.designer,
                          accent: accent,
                          onTap: () => setState(
                            () => _section = _StudioSection.designer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _section == _StudioSection.wallpapers
                      ? _EmbeddedMihrabGallery(
                          key: const ValueKey('studio_wallpapers'),
                          overridePalette: _galleryOverridePalette,
                          category: _galleryCategory,
                          customWallpapers: _savedCustomWallpapers,
                          onPaletteChanged: (p) =>
                              setState(() => _galleryOverridePalette = p),
                          onCategoryChanged: (c) =>
                              setState(() => _galleryCategory = c),
                          onPickForDesigner: _loadWallpaperIntoDesigner,
                          onPickAyah: () =>
                              _openAyahPicker(switchToDesigner: true),
                        )
                      : _buildDesignerBody(
                          key: const ValueKey('studio_designer'),
                          context: context,
                          mainText: mainText,
                          badgeText: badgeText,
                          isDark: isDark,
                          accent: accent,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesignerBody({
    required Key key,
    required BuildContext context,
    required String mainText,
    required String badgeText,
    required bool isDark,
    required Color accent,
  }) {
    final isStory = _ratio == StoryRatio.story;
    // 270×480 = 9:16 بالضبط (عند pixelRatio 4.0 ينتج 1080×1920 Full HD).
    final cardWidth = isStory ? 270.0 : 320.0;
    final cardHeight = isStory ? 480.0 : 320.0;
    final effectiveSubText = _customSubText ??
        (_showShortTafsir ? _loadedTafsirText : null);

    return Column(
      key: key,
      children: [
        // ١. مساحة معاينة البطاقة / خلفية المحراب 9:16
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
            child: Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: GestureDetector(
                  onTap: () => _showTextEditorSheet(mainText, badgeText),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.5 : 0.16,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        RepaintBoundary(
                          key: _previewKey,
                          child: IslamicLuxuryCard(
                            mainText: mainText,
                            badgeText: badgeText,
                            topTitle: _topTitle,
                            footerText: _footerText,
                            gradientColors: _activePalette.colors,
                            textColor: _activePalette.textColor,
                            accentGold: _activePalette.accentColor,
                            isLightPalette: _activePalette.isLight,
                            fontSize: _fontSize,
                            width: cardWidth,
                            height: cardHeight,
                            fontFamily: _fontFamily,
                            subText: effectiveSubText,
                            customImagePath: _customBgPath,
                            overlayDarkness: _overlayDarkness,
                            backgroundBlur: _bgBlur,
                            showDecorativeFrame: _showFrame,
                            showMihrabArch: _template == HumamCardTemplate.mihrab,
                            template: _template,
                            showTopBrand: _showTopBrand && !(_showLockPreview && isStory),
                            showFooter: _showFooter,
                          ),
                        ),
                        if (_showLockPreview && isStory)
                          Positioned(
                            top: 24,
                            child: IgnorePointer(
                              child: Text(
                                '9:41',
                                style: TextStyle(
                                  fontSize: 38,
                                  fontWeight: FontWeight.w300,
                                  color: (_customBgPath != null
                                          ? Colors.white
                                          : _activePalette.textColor)
                                      .withValues(alpha: 0.78),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),

        // ٢. شريط قوالب التصميم الأربعة (المحراب · تحريري · شمسة · صفاء)
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
            itemCount: HumamCardTemplate.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final t = HumamCardTemplate.values[i];
              final selected = _template == t;
              return ChoiceChip(
                label: Text(
                  t.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                selected: selected,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() {
                  _template = t;
                  _showMihrab = t == HumamCardTemplate.mihrab;
                }),
              );
            },
          ),
        ),
        const SizedBox(height: 2),

        // ٣. شريط اقتراحات الألوان السريعة مباشرة أسفل القوالب
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
            itemCount: kHumamWallpaperPalettes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 9),
            itemBuilder: (_, i) {
              final p = kHumamWallpaperPalettes[i];
              final isSelected =
                  _customBgPath == null && _activePalette.id == p.id;
              return GestureDetector(
                onTap: () => setState(() {
                  _customBgPath = null;
                  _activePalette = p;
                }),
                child: Tooltip(
                  message: p.name,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? accent : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [p.colors.first, p.colors.last],
                        ),
                        border: Border.all(
                          color: Colors.black.withValues(alpha: 0.14),
                          width: 0.7,
                        ),
                      ),
                      child: isSelected
                          ? Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: p.isLight
                                  ? const Color(0xFF2B2114)
                                  : Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // ٣. شريط أدوات الاستوديو المبسّط والمنظّم
        SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: BoxDecoration(
              color: AppCard.surface(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppCard.border(context)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _EditorDockButton(
                  icon: Icons.palette_outlined,
                  label: 'الخلفية',
                  accent: accent,
                  onTap: () => _showBackgroundSheet(accent),
                ),
                _EditorDockButton(
                  icon: Icons.menu_book_rounded,
                  label: 'آية',
                  accent: accent,
                  active: _selectedAyahId != null,
                  onTap: () => _openAyahPicker(switchToDesigner: true),
                ),
                _EditorDockButton(
                  icon: Icons.text_fields_rounded,
                  label: 'النص',
                  accent: accent,
                  onTap: () =>
                      _showTextOptionsSheet(mainText, badgeText, accent),
                ),
                _EditorDockButton(
                  icon: Icons.font_download_outlined,
                  label: 'الخط',
                  accent: accent,
                  onTap: () => _showFontSheet(accent),
                ),
                _EditorDockButton(
                  icon: Icons.bookmark_add_outlined,
                  label: 'خلفياتي',
                  accent: accent,
                  onTap: () => _saveCurrentToMyGallery(mainText, badgeText),
                ),
                _EditorDockButton(
                  icon: isStory
                      ? Icons.stay_current_portrait_rounded
                      : Icons.crop_square_rounded,
                  label: isStory ? '9:16' : 'مربع',
                  accent: accent,
                  active: !isStory,
                  onTap: () => setState(() {
                    _ratio = isStory ? StoryRatio.square : StoryRatio.story;
                  }),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showBackgroundSheet(Color accent) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppCard.border(ctx),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'خلفية المحراب والألوان',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 70,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kHumamWallpaperPalettes.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, i) {
                      final p = kHumamWallpaperPalettes[i];
                      final selected =
                          _customBgPath == null && _activePalette.id == p.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() {
                            _customBgPath = null;
                            _activePalette = p;
                          });
                          setSheetState(() {});
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selected ? accent : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [p.colors.first, p.colors.last],
                                  ),
                                  border: Border.all(
                                    color: Colors.black.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: selected
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: p.isLight
                                            ? const Color(0xFF2B2114)
                                            : Colors.white,
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              p.name,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'إظهار «هُمَام»',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        value: _showTopBrand,
                        activeTrackColor: accent,
                        onChanged: (v) {
                          setState(() => _showTopBrand = v);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'إظهار التذييل',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        value: _showFooter,
                        activeTrackColor: accent,
                        onChanged: (v) {
                          setState(() => _showFooter = v);
                          setSheetState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'قوس المحراب',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        value: _showMihrab,
                        activeTrackColor: accent,
                        onChanged: (v) {
                          setState(() => _showMihrab = v);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'الإطار الدقيق',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        value: _showFrame,
                        activeTrackColor: accent,
                        onChanged: (v) {
                          setState(() => _showFrame = v);
                          setSheetState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                if (_customBgPath != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Text(
                        'تعتيم الخلفية',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _overlayDarkness,
                          min: 0.0,
                          max: 0.85,
                          activeColor: accent,
                          onChanged: (v) {
                            setState(() => _overlayDarkness = v);
                            setSheetState(() {});
                          },
                        ),
                      ),
                      Text(
                        '${toArabicDigits((_overlayDarkness * 100).round())}٪',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text(
                        'ضبابية الخلفية',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: _bgBlur,
                          min: 0.0,
                          max: 12.0,
                          activeColor: accent,
                          onChanged: (v) {
                            setState(() => _bgBlur = v);
                            setSheetState(() {});
                          },
                        ),
                      ),
                      Text(
                        toArabicDigits(_bgBlur.round()),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _pickCustomBackground();
                        },
                        icon: const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 18,
                        ),
                        label: const Text('صورة من جهازك'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() => _section = _StudioSection.wallpapers);
                        },
                        icon: Icon(
                          Icons.wallpaper_rounded,
                          size: 18,
                          color: accent,
                        ),
                        label: const Text('خلفيات هُمَام'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTextOptionsSheet(String mainText, String badgeText, Color accent) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppCard.border(ctx),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'نصوص البطاقة',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                if (_loadedTafsirText != null) ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'إظهار التفسير المختصر أسفل الآية',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    value: _showShortTafsir,
                    activeTrackColor: accent,
                    onChanged: (v) {
                      setState(() {
                        _showShortTafsir = v;
                        _customSubText = null;
                      });
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: accent),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showTextEditorSheet(mainText, badgeText);
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('تعديل النص'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showPresetsSheet();
                        },
                        icon: Icon(
                          Icons.auto_stories_outlined,
                          size: 18,
                          color: accent,
                        ),
                        label: const Text('نصوص جاهزة'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showFontSheet(Color accent) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppCard.border(ctx),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'الخط والحجم',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('الخط الأميري القرآني')),
                        selected: _fontFamily == 'AmiriQuran',
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _fontFamily = 'AmiriQuran');
                          setSheetState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('الخط العصري')),
                        selected: _fontFamily == 'IBMPlexSansArabic',
                        showCheckmark: false,
                        onSelected: (_) {
                          setState(() => _fontFamily = 'IBMPlexSansArabic');
                          setSheetState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.format_size_rounded, size: 18),
                    Expanded(
                      child: Slider(
                        value: _fontSize,
                        min: 16,
                        max: 34,
                        divisions: 9,
                        activeColor: accent,
                        onChanged: (v) {
                          setState(() => _fontSize = v);
                          setSheetState(() {});
                        },
                      ),
                    ),
                    Text(
                      toArabicDigits(_fontSize.round()),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopSegmentButton extends StatelessWidget {
  const _TopSegmentButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? accent.withValues(alpha: 0.22) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected && !isDark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected
                  ? accent
                  : Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? accent
                      : Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorDockButton extends StatelessWidget {
  const _EditorDockButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? accent.withValues(alpha: 0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 21,
              color: active ? accent : onSurface.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? accent : onSurface.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// معرض خلفيات هُمَام بأسلوب متدرّج هادئ (Pinterest-style) مع محراب 9:16
/// واقتراحات ألوان فورية + زر اختيار آية من المصحف مباشرة.
class _EmbeddedMihrabGallery extends StatelessWidget {
  const _EmbeddedMihrabGallery({
    super.key,
    required this.overridePalette,
    required this.category,
    this.customWallpapers = const [],
    required this.onPaletteChanged,
    required this.onCategoryChanged,
    required this.onPickForDesigner,
    required this.onPickAyah,
  });

  final HumamWallpaperPalette? overridePalette;
  final String category;
  final List<FathakkirWallpaperItem> customWallpapers;
  final ValueChanged<HumamWallpaperPalette?> onPaletteChanged;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<FathakkirWallpaperItem> onPickForDesigner;
  final VoidCallback onPickAyah;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final allItems = [...customWallpapers, ...kFathakkirWallpapers];
    final items = category == 'الكل'
        ? allItems
        : allItems.where((w) => w.category == category).toList();

    // توزيع على عمودين بإيقاع Pinterest هادئ مع الحفاظ على نسبة 9:16 داخل كل خلفية.
    final rightCol = <FathakkirWallpaperItem>[];
    final leftCol = <FathakkirWallpaperItem>[];
    for (var i = 0; i < items.length; i++) {
      if (i.isEven) {
        rightCol.add(items[i]);
      } else {
        leftCol.add(items[i]);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        // ١. شريط اقتراحات الألوان لتلوين جميع الخلفيات بلمسة واحدة
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _PaletteFilterChip(
                label: 'منوّع',
                selected: overridePalette == null,
                swatch: null,
                accent: accent,
                onTap: () => onPaletteChanged(null),
              ),
              for (final p in kHumamWallpaperPalettes)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: _PaletteFilterChip(
                    label: p.name,
                    selected: overridePalette?.id == p.id,
                    swatch: p.colors.first,
                    accent: accent,
                    onTap: () => onPaletteChanged(p),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // ٢. شريط التصنيفات السريعة + زر تصميم خلفية من أي آية
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in [
                      'الكل',
                      if (customWallpapers.isNotEmpty) 'تصاميمي',
                      'آيات',
                      'أذكار',
                      'أدعية',
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(99),
                          onTap: () => onCategoryChanged(c),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: category == c
                                  ? accent
                                  : onSurface.withValues(
                                      alpha: isDark ? 0.08 : 0.06,
                                    ),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              c,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: category == c
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: category == c
                                    ? (isDark ? AppColors.bgDark : Colors.white)
                                    : onSurface.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                backgroundColor: accent.withValues(alpha: isDark ? 0.22 : 0.14),
                foregroundColor: accent,
              ),
              onPressed: onPickAyah,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'من آية',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // ٣. شبكة عمودين متدرّجة بأسلوب Pinterest — كل خلفية 9:16 كاملة داخل محراب
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  for (final item in rightCol)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _WallpaperTile9x16(
                        item: item,
                        overridePalette: overridePalette,
                        onTap: () => onPickForDesigner(item),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                children: [
                  // إزاحة علوية لطيفة تمنح إيقاع Pinterest دون تشويه نسبة 9:16
                  const SizedBox(height: 22),
                  for (final item in leftCol)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _WallpaperTile9x16(
                        item: item,
                        overridePalette: overridePalette,
                        onTap: () => onPickForDesigner(item),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _WallpaperTile9x16 extends StatelessWidget {
  const _WallpaperTile9x16({
    required this.item,
    required this.overridePalette,
    required this.onTap,
  });

  final FathakkirWallpaperItem item;
  final HumamWallpaperPalette? overridePalette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = overridePalette?.colors ?? item.colors;
    final textColor = overridePalette?.textColor ?? item.textColor;
    final accentGold = overridePalette?.accentColor ?? item.accentColor;
    final isLight = overridePalette?.isLight ?? item.isLight;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 9 / 16,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FittedBox(
                    fit: BoxFit.cover,
                    child: IslamicLuxuryCard(
                      mainText: item.mainText,
                      badgeText: item.badgeText,
                      topTitle: item.topTitle,
                      footerText: item.footerText,
                      gradientColors: colors,
                      textColor: textColor,
                      accentGold: accentGold,
                      isLightPalette: isLight,
                      fontSize: 24,
                      width: 270,
                      height: 480,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  item.title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.85),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.edit_outlined,
                size: 12,
                color: themeAccent(context).withValues(alpha: 0.75),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaletteFilterChip extends StatelessWidget {
  const _PaletteFilterChip({
    required this.label,
    required this.selected,
    required this.swatch,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color? swatch;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.22 : 0.14)
              : AppCard.surface(context),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected ? accent : AppCard.border(context),
            width: selected ? 1.2 : 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (swatch != null) ...[
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: onSurface.withValues(alpha: 0.25),
                    width: 0.7,
                  ),
                ),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? accent : onSurface.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

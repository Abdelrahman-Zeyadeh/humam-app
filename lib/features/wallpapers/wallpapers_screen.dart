import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/quran/quran_database.dart';
import '../../core/data/quran/quran_providers.dart';
import '../../core/platform/gallery_saver.dart';
import '../../core/text/arabic_normalizer.dart'
    show sanitizeSurahNameForDisplay;
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../story_maker/ui/widgets/islamic_luxury_card.dart';

/// نموذج خلفية هُمَام بنسبة 9:16 مع تصميم المحراب المعماري.
class FathakkirWallpaperItem {
  final String id;
  final String title;
  final String caption;
  final String badgeText;
  final String mainText;
  final String topTitle;
  final String footerText;
  final List<Color> colors;
  final Color textColor;
  final Color accentColor;
  final bool isLight;
  final String category;

  const FathakkirWallpaperItem({
    required this.id,
    required this.title,
    required this.caption,
    required this.badgeText,
    required this.mainText,
    this.topTitle = 'هُمَام',
    this.footerText = 'ذكّر غيرك',
    required this.colors,
    this.textColor = const Color(0xFFFBF6EA),
    this.accentColor = const Color(0xFFDFC487),
    this.isLight = false,
    this.category = 'آيات',
  });
}

/// للتوافق مع الاستدعاءات السابقة.
const List<List<Color>> kLuxuryColorThemes = [
  [Color(0xFF17453A), Color(0xFF0C2B23), Color(0xFF061712)],
  [Color(0xFF3A2111), Color(0xFF241309), Color(0xFF130904)],
  [Color(0xFF243447), Color(0xFF15212E), Color(0xFF0B121A)],
  [Color(0xFF222523), Color(0xFF161817), Color(0xFF0C0D0D)],
  [Color(0xFF47202D), Color(0xFF2D121B), Color(0xFF17080D)],
];

/// تشكيلة خلفيات هُمَام المنسّقة — كل منها بنسبة 9:16 داخل محراب هادئ.
const List<FathakkirWallpaperItem> kFathakkirWallpapers = [
  FathakkirWallpaperItem(
    id: 'itmeenan',
    title: 'طمأنينة القلب',
    caption: 'سورة الرعد · آية ٢٨',
    badgeText: 'سورة الرعد · آية ٢٨',
    mainText: 'أَلَا بِذِكْرِ اللَّهِ\nتَطْمَئِنُّ\nالْقُلُوبُ',
    colors: [Color(0xFF17453A), Color(0xFF0C2B23), Color(0xFF061712)],
    textColor: Color(0xFFFBF6EA),
    accentColor: Color(0xFFDFC487),
    category: 'آيات',
  ),
  FathakkirWallpaperItem(
    id: 'yusr',
    title: 'مع العسر يسراً',
    caption: 'سورة الشرح · آية ٦',
    badgeText: 'سورة الشرح · آية ٦',
    mainText: 'إِنَّ مَعَ\nالْعُسْرِ\nيُسْرًا',
    colors: [Color(0xFFF7F0E2), Color(0xFFEBDDC0), Color(0xFFDCC69D)],
    textColor: Color(0xFF2B2114),
    accentColor: Color(0xFF8C6B28),
    isLight: true,
    category: 'آيات',
  ),
  FathakkirWallpaperItem(
    id: 'tawakkul',
    title: 'التوكل على الحي',
    caption: 'سورة الفرقان · آية ٥٨',
    badgeText: 'سورة الفرقان · آية ٥٨',
    mainText: 'وَتَوَكَّلْ\nعَلَى الْحَيِّ\nالَّذِي\nلَا يَمُوتُ',
    colors: [Color(0xFF243447), Color(0xFF15212E), Color(0xFF0B121A)],
    textColor: Color(0xFFF3EFE6),
    accentColor: Color(0xFFE0C892),
    category: 'آيات',
  ),
  FathakkirWallpaperItem(
    id: 'salawat',
    title: 'الصلاة على النبي',
    caption: 'كرر تؤجر · الصلاة على النبي',
    badgeText: 'كرر تؤجر',
    mainText: 'اللَّهُمَّ صَلِّ\nوَسَلِّمْ\nعَلَى نَبِيِّنَا\nمُحَمَّدٍ',
    colors: [Color(0xFF3A2111), Color(0xFF241309), Color(0xFF130904)],
    textColor: Color(0xFFFBF3E4),
    accentColor: Color(0xFFDAB764),
    category: 'أذكار',
  ),
  FathakkirWallpaperItem(
    id: 'qareeb',
    title: 'فإني قريب',
    caption: 'سورة البقرة · آية ١٨٦',
    badgeText: 'سورة البقرة · آية ١٨٦',
    mainText: 'فَإِنِّي قَرِيبٌ\nأُجِيبُ دَعْوَةَ\nالدَّاعِ إِذَا دَعَانِ',
    colors: [Color(0xFF56665A), Color(0xFF39453D), Color(0xFF222A24)],
    textColor: Color(0xFFF7F4EC),
    accentColor: Color(0xFFE0CFA5),
    category: 'آيات',
  ),
  FathakkirWallpaperItem(
    id: 'faraj',
    title: 'دعاء الكرب والفرج',
    caption: 'دعاء ذي النون عليه السلام',
    badgeText: 'سورة الأنبياء · آية ٨٧',
    mainText: 'لَا إِلَهَ إِلَّا أَنْتَ\nسُبْحَانَكَ إِنِّي\nكُنْتُ مِنَ\nالظَّالِمِينَ',
    colors: [Color(0xFF47202D), Color(0xFF2D121B), Color(0xFF17080D)],
    textColor: Color(0xFFF9EFF1),
    accentColor: Color(0xFFE0B8A4),
    category: 'أدعية',
  ),
  FathakkirWallpaperItem(
    id: 'hasbi',
    title: 'حسبنا الله',
    caption: 'سورة آل عمران · آية ١٧٣',
    badgeText: 'سورة آل عمران · آية ١٧٣',
    mainText: 'حَسْبُنَا اللَّهُ\nوَنِعْمَ\nالْوَكِيلُ',
    colors: [Color(0xFFE8EFEC), Color(0xFFD2DDD8), Color(0xFFB9C9C2)],
    textColor: Color(0xFF182C26),
    accentColor: Color(0xFF7D6326),
    isLight: true,
    category: 'آيات',
  ),
  FathakkirWallpaperItem(
    id: 'duha',
    title: 'ولسوف يعطيك ربك',
    caption: 'سورة الضحى · آية ٥',
    badgeText: 'سورة الضحى · آية ٥',
    mainText: 'وَلَسَوْفَ\nيُعْطِيكَ رَبُّكَ\nفَتَرْضَىٰ',
    colors: [Color(0xFF6B4C3F), Color(0xFF473027), Color(0xFF291B16)],
    textColor: Color(0xFFFAF2E8),
    accentColor: Color(0xFFEBC89E),
    category: 'آيات',
  ),
  FathakkirWallpaperItem(
    id: 'hawqalah',
    title: 'كنز الجنة',
    caption: 'الباقيات الصالحات · الحوقلة',
    badgeText: 'كنز الجنة',
    mainText: 'لَا حَوْلَ\nوَلَا قُوَّةَ\nإِلَّا بِاللَّهِ\nالْعَلِيِّ الْعَظِيمِ',
    colors: [Color(0xFF222523), Color(0xFF161817), Color(0xFF0C0D0D)],
    textColor: Color(0xFFF6F2E9),
    accentColor: Color(0xFFD8B665),
    category: 'أذكار',
  ),
  FathakkirWallpaperItem(
    id: 'istighfar',
    title: 'الاستغفار',
    caption: 'كرر تؤجر · الاستغفار',
    badgeText: 'كرر تؤجر',
    mainText: 'أَسْتَغْفِرُ\nاللَّهَ وَأَتُوبُ\nإِلَيْهِ',
    colors: [Color(0xFF17453A), Color(0xFF0C2B23), Color(0xFF061712)],
    textColor: Color(0xFFFBF6EA),
    accentColor: Color(0xFFDFC487),
    category: 'أذكار',
  ),
  FathakkirWallpaperItem(
    id: 'ilm',
    title: 'طلب العلم',
    caption: 'سورة طه · آية ١١٤',
    badgeText: 'سورة طه · آية ١١٤',
    mainText: 'وَقُلْ رَبِّ\nزِدْنِي\nعِلْمًا',
    colors: [Color(0xFFF7F0E2), Color(0xFFEBDDC0), Color(0xFFDCC69D)],
    textColor: Color(0xFF2B2114),
    accentColor: Color(0xFF8C6B28),
    isLight: true,
    category: 'أدعية',
  ),
  FathakkirWallpaperItem(
    id: 'shukr',
    title: 'ذكر وشكر',
    caption: 'سورة البقرة · آية ١٥٢',
    badgeText: 'سورة البقرة · آية ١٥٢',
    mainText: 'فَاذْكُرُونِي\nأَذْكُرْكُمْ\nوَاشْكُرُوا لِي\nوَلَا تَكْفُرُونِ',
    colors: [Color(0xFF243447), Color(0xFF15212E), Color(0xFF0B121A)],
    textColor: Color(0xFFF3EFE6),
    accentColor: Color(0xFFE0C892),
    category: 'آيات',
  ),
];

/// شاشة خلفيات هُمَام المستقلة (بنسبة 9:16 + محراب + تلوين فوري).
class WallpapersScreen extends StatefulWidget {
  const WallpapersScreen({super.key});

  @override
  State<WallpapersScreen> createState() => _WallpapersScreenState();
}

class _WallpapersScreenState extends State<WallpapersScreen> {
  HumamWallpaperPalette? _overridePalette;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final scaffoldBg = isDark ? AppColors.bgDark : AppColors.cream;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: scaffoldBg,
        appBar: const GradientAppBar(
          title: 'خلفيات هُمَام',
          centerTitle: true,
        ),
        body: IslamicPatternBackground(
          child: Column(
            children: [
              // شريط اقتراحات الألوان الموحّد لأسلوب المحراب 9:16
              SizedBox(
                height: 54,
                child: ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.transparent,
                      Colors.white,
                      Colors.white,
                      Colors.transparent,
                    ],
                    stops: [0.0, 0.05, 0.95, 1.0],
                  ).createShader(bounds),
                  blendMode: BlendMode.dstIn,
                  child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  children: [
                    _GalleryPaletteChip(
                      label: 'منوّع',
                      selected: _overridePalette == null,
                      swatch: null,
                      accent: accent,
                      onTap: () => setState(() => _overridePalette = null),
                    ),
                    for (final p in kHumamWallpaperPalettes)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: _GalleryPaletteChip(
                          label: p.name,
                          selected: _overridePalette?.id == p.id,
                          swatch: p.colors.first,
                          accent: accent,
                          onTap: () => setState(() => _overridePalette = p),
                        ),
                      ),
                  ],
                ),
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 18,
                    childAspectRatio: 0.51,
                  ),
                  itemCount: kFathakkirWallpapers.length,
                  itemBuilder: (context, index) {
                    final item = kFathakkirWallpapers[index];
                    final palette = _overridePalette;
                    final colors = palette?.colors ?? item.colors;
                    final textColor = palette?.textColor ?? item.textColor;
                    final accentGold = palette?.accentColor ?? item.accentColor;
                    final isLight = palette?.isLight ?? item.isLight;

                    return InkWell(
                      onTap: () => _openWallpaperDetail(
                        context,
                        item,
                        overridePalette: palette,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: FittedBox(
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
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.caption,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'IBMPlexSansArabic',
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF2C2416),
                            ),
                          ),
                        ],
                      ),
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

  void _openWallpaperDetail(
    BuildContext context,
    FathakkirWallpaperItem initialItem, {
    HumamWallpaperPalette? overridePalette,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _WallpaperDetailViewer(
          item: initialItem,
          initialPalette: overridePalette,
        ),
      ),
    );
  }
}

class _GalleryPaletteChip extends StatelessWidget {
  const _GalleryPaletteChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
              : AppCard.surface(context),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected ? accent : AppCard.border(context),
            width: selected ? 1.3 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (swatch != null) ...[
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: onSurface.withValues(alpha: 0.24),
                    width: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? accent : onSurface.withValues(alpha: 0.82),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// عارض ومحرر الخلفية الفاخر بملء الشاشة (9:16 = 1080×1920 عند التصدير).
class _WallpaperDetailViewer extends ConsumerStatefulWidget {
  final FathakkirWallpaperItem item;
  final HumamWallpaperPalette? initialPalette;

  const _WallpaperDetailViewer({
    required this.item,
    this.initialPalette,
  });

  @override
  ConsumerState<_WallpaperDetailViewer> createState() =>
      _WallpaperDetailViewerState();
}

class _WallpaperDetailViewerState
    extends ConsumerState<_WallpaperDetailViewer> {
  final GlobalKey _cardBoundaryKey = GlobalKey();
  late String _mainText;
  late String _badgeText;
  late String _topTitle;
  late String _footerText;
  late List<Color> _colors;
  late Color _textColor;
  late Color _accentColor;
  late bool _isLight;
  bool _isExporting = false;
  bool _showLockPreview = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initialPalette;
    _mainText = widget.item.mainText;
    _badgeText = widget.item.badgeText;
    _topTitle = widget.item.topTitle;
    _footerText = widget.item.footerText;
    _colors = p?.colors ?? widget.item.colors;
    _textColor = p?.textColor ?? widget.item.textColor;
    _accentColor = p?.accentColor ?? widget.item.accentColor;
    _isLight = p?.isLight ?? widget.item.isLight;
  }

  Future<Uint8List?> _captureImageBytes() async {
    final boundary =
        _cardBoundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 4.0); // 1080×1920 (9:16)
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _saveToGallery() async {
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureImageBytes();
      if (bytes == null) return;
      final filename =
          'humam_wallpaper_${DateTime.now().millisecondsSinceEpoch}.png';
      final res = await savePngToGallery(bytes, displayName: filename);
      if (!mounted) return;

      final message = !res.saved
          ? 'تعذّر حفظ الخلفية — تحقّق من مساحة التخزين وإذن الصور'
          : res.inGallery
          ? 'تم حفظ خلفية هُمَام (9:16) في المعرض بنجاح'
          : 'حُفظت الخلفية داخل مجلد التطبيق';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(message),
          backgroundColor: res.saved
              ? const Color(0xFF2E7D32)
              : const Color(0xFFB3261E),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر حفظ الخلفية: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _shareWallpaper() async {
    setState(() => _isExporting = true);
    try {
      final bytes = await _captureImageBytes();
      if (bytes == null) return;
      final tempDir = await getTemporaryDirectory();
      final filePath =
          '${tempDir.path}/humam_wallpaper_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text: 'خلفية إسلامية من تطبيق هُمَام\n$_mainText',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر المشاركة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showCustomizeDialog() {
    final textCtrl = TextEditingController(text: _mainText);
    final badgeCtrl = TextEditingController(text: _badgeText);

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
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'تخصيص عبارة الخلفية',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'IBMPlexSansArabic',
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: badgeCtrl,
              decoration: InputDecoration(
                labelText: 'المرجع أو التصنيف (مثل: سورة الرعد · آية ٢٨)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 16),
            AppPrimaryButton(
              label: 'تطبيق التعديلات',
              icon: Icons.check_rounded,
              expanded: true,
              onPressed: () {
                setState(() {
                  _badgeText = badgeCtrl.text.trim();
                  _mainText = textCtrl.text.trim();
                });
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      textCtrl.dispose();
      badgeCtrl.dispose();
    });
  }

  Future<void> _pickAyah() async {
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
      _mainText = chosen.ayah.textUthmani;
      _badgeText =
          '${sanitizeSurahNameForDisplay(chosen.surah.nameAr)} · آية ${toArabicDigits(chosen.ayah.ayah)}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.bgDark,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
          title: const Text(
            'معاينة 9:16',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          centerTitle: true,
          leading: IconButton(
            tooltip: 'رجوع',
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            IconButton(
              icon: Icon(
                _showLockPreview
                    ? Icons.visibility_rounded
                    : Icons.phone_android_rounded,
                color: const Color(0xFFDFC487),
              ),
              tooltip: 'معاينة شاشة القفل',
              onPressed: () =>
                  setState(() => _showLockPreview = !_showLockPreview),
            ),
            IconButton(
              icon: const Icon(
                Icons.menu_book_rounded,
                color: Color(0xFFDFC487),
              ),
              tooltip: 'اختيار آية',
              onPressed: _pickAyah,
            ),
            IconButton(
              icon: const Icon(
                Icons.edit_note_rounded,
                color: Color(0xFFDFC487),
              ),
              tooltip: 'تعديل النص',
              onPressed: _showCustomizeDialog,
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        RepaintBoundary(
                          key: _cardBoundaryKey,
                          child: IslamicLuxuryCard(
                            mainText: _mainText,
                            badgeText: _badgeText,
                            topTitle: _topTitle,
                            footerText: _footerText,
                            gradientColors: _colors,
                            textColor: _textColor,
                            accentGold: _accentColor,
                            isLightPalette: _isLight,
                            showTopBrand: !_showLockPreview,
                            fontSize: 25,
                            width: 270,
                            height: 480,
                          ),
                        ),
                        if (_showLockPreview)
                          Positioned(
                            top: 24,
                            child: IgnorePointer(
                              child: Column(
                                children: [
                                  Text(
                                    '9:41',
                                    style: TextStyle(
                                      fontSize: 38,
                                      fontWeight: FontWeight.w300,
                                      color: _textColor.withValues(alpha: 0.78),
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
              ),
            ),

            // شريط اقتراحات الألوان المتعددة
            SizedBox(
              height: 54,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                itemCount: kHumamWallpaperPalettes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final p = kHumamWallpaperPalettes[i];
                  final selected = _colors.first == p.colors.first &&
                      _colors.last == p.colors.last;
                  return GestureDetector(
                    onTap: () => setState(() {
                      _colors = p.colors;
                      _textColor = p.textColor;
                      _accentColor = p.accentColor;
                      _isLight = p.isLight;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? const Color(0xFFDFC487)
                              : Colors.white24,
                          width: selected ? 2.2 : 1,
                        ),
                      ),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [p.colors.first, p.colors.last],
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
                  );
                },
              ),
            ),

            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        icon: _isExporting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF162823),
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 20),
                        label: const Text(
                          'حفظ 9:16 بالمعرض',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        onPressed: _isExporting ? null : _saveToGallery,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.goldOnDark,
                          foregroundColor: AppColors.greenDeep,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text(
                          'مشاركة',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        onPressed: _isExporting ? null : _shareWallpaper,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.goldOnDark,
                          side: const BorderSide(
                            color: AppColors.goldOnDark,
                            width: 1.1,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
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
  }
}

class WallpaperAyahPickerSheet extends ConsumerStatefulWidget {
  const WallpaperAyahPickerSheet({super.key, required this.surahs});

  final List<Surah> surahs;

  @override
  ConsumerState<WallpaperAyahPickerSheet> createState() =>
      _WallpaperAyahPickerSheetState();
}

class _WallpaperAyahPickerSheetState
    extends ConsumerState<WallpaperAyahPickerSheet> {
  Surah? _selectedSurah;
  String _query = '';
  List<Ayah>? _ayahs;
  bool _loadingAyahs = false;

  Future<void> _selectSurah(Surah s) async {
    setState(() {
      _selectedSurah = s;
      _loadingAyahs = true;
      _ayahs = null;
    });
    final list = await ref.read(quranRepositoryProvider).ayahsForSurah(s.id);
    if (!mounted) return;
    setState(() {
      _ayahs = list;
      _loadingAyahs = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final filtered = widget.surahs
        .where((s) => _query.trim().isEmpty || s.nameAr.contains(_query.trim()))
        .toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        children: [
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppCard.border(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (_selectedSurah != null)
                IconButton(
                  tooltip: 'العودة للسور',
                  icon: const Icon(Icons.arrow_forward_ios_rounded, size: 17),
                  onPressed: () => setState(() {
                    _selectedSurah = null;
                    _ayahs = null;
                  }),
                )
              else
                const SizedBox(width: 48),
              Expanded(
                child: Text(
                  _selectedSurah == null
                      ? 'اختر سورة'
                      : sanitizeSurahNameForDisplay(_selectedSurah!.nameAr),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'إغلاق',
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          if (_selectedSurah == null) ...[
            const SizedBox(height: 8),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'ابحث باسم السورة...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: AppCard.border(context)),
                itemBuilder: (_, i) {
                  final s = filtered[i];
                  return ListTile(
                    title: Text(
                      sanitizeSurahNameForDisplay(s.nameAr),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: Text(
                      '${toArabicDigits(s.ayahCount)} آية',
                      style: TextStyle(
                        fontSize: 12,
                        color: onSurface.withValues(alpha: 0.58),
                      ),
                    ),
                    onTap: () => _selectSurah(s),
                  );
                },
              ),
            ),
          ] else if (_loadingAyahs) ...[
            const Expanded(child: LoadingState(label: 'جارٍ تحميل الآيات…')),
          ] else ...[
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: _ayahs?.length ?? 0,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: AppCard.border(context)),
                itemBuilder: (_, i) {
                  final a = _ayahs![i];
                  return ListTile(
                    leading: CircleAvatar(
                      radius: 15,
                      backgroundColor: accent.withValues(alpha: 0.14),
                      child: Text(
                        toArabicDigits(a.ayah),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                    title: Text(
                      a.textUthmani,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 16,
                        height: 1.7,
                      ),
                    ),
                    onTap: () => Navigator.pop(
                      context,
                      (surah: _selectedSurah!, ayah: a),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

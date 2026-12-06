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
import '../../../core/platform/gallery_saver.dart';
import '../../../core/theme/app_colors.dart';
import '../models/story_content.dart';
import 'widgets/islamic_luxury_card.dart';

const _goldAccent = AppColors.gold;
const _goldSoft = AppColors.goldSoft;

final _ayahByIdProvider = FutureProvider.family<Ayah, int>((ref, id) {
  return ref.watch(quranRepositoryProvider).ayahById(id);
});

final _surahByIdProvider = FutureProvider.family<Surah, int>((ref, id) {
  return ref.watch(quranRepositoryProvider).surahById(id);
});

enum StoryRatio { story, square }

class _InspiringPreset {
  final String title;
  final String badge;
  final String mainText;
  String get topTitle => 'هُمَام';
  String get footer => 'ذكّر غيرك';

  const _InspiringPreset({
    required this.title,
    required this.badge,
    required this.mainText,
  });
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

/// صانع بطاقات «هُمَام» الإسلامية الفاخرة بتصميم مينيمالي ناعم ومريح (للأدعية والأذكار والحديث)
class AyahStoryMakerScreen extends ConsumerStatefulWidget {
  final int? initialAyahId;
  final StoryContent? initialContent;

  const AyahStoryMakerScreen({
    super.key,
    this.initialAyahId,
    this.initialContent,
  });

  @override
  ConsumerState<AyahStoryMakerScreen> createState() =>
      _AyahStoryMakerScreenState();
}

class _AyahStoryMakerScreenState extends ConsumerState<AyahStoryMakerScreen> {
  final GlobalKey _previewKey = GlobalKey();

  int? _selectedAyahId;
  StoryRatio _ratio = StoryRatio.story;
  String _fontFamily = 'AmiriQuran';
  double _fontSize = 24.0;
  bool _isExporting = false;
  bool _showFrame = true;

  // سمات الألوان الملكية
  List<Color> _gradientColors = const [
    Color(0xFF1B0E06),
    Color(0xFF381F0D),
    Color(0xFF140A04),
  ];

  String? _customMainText;
  String? _customBadgeText;
  String? _customSubText;
  String _topTitle = 'هُمَام';
  String _footerText = 'ذكّر غيرك';
  String? _customBgPath;

  static const List<({String name, List<Color> colors})> _kThemes = [
    (
      name: 'العنبر الملكي',
      colors: [Color(0xFF1B0E06), Color(0xFF381F0D), Color(0xFF140A04)],
    ),
    (
      name: 'الزمرد النبوي',
      colors: [Color(0xFF061A10), Color(0xFF0E3823), Color(0xFF05140C)],
    ),
    (
      name: 'الكحلي الفاخر',
      colors: [Color(0xFF081224), Color(0xFF122347), Color(0xFF050B16)],
    ),
    (
      name: 'الأسود المذهب',
      colors: [Color(0xFF111113), Color(0xFF22201C), Color(0xFF0C0C0D)],
    ),
    (
      name: 'عنابي وقار',
      colors: [Color(0xFF1F0814), Color(0xFF3B1228), Color(0xFF16050E)],
    ),
    (
      name: 'تركواز إسلامي',
      colors: [Color(0xFF092227), Color(0xFF11424C), Color(0xFF06181C)],
    ),
  ];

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
      final fallback = _kPresets.first;
      _customMainText = fallback.mainText;
      _customBadgeText = fallback.badge;
      _topTitle = fallback.topTitle;
      _footerText = fallback.footer;
    }
  }

  Future<void> _pickCustomBackground() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.image);
      final path = picked?.path;
      if (path != null && mounted) {
        setState(() => _customBgPath = path);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تطبيق صورتك كخلفية للبطاقة'),
            backgroundColor: Color(0xFF2E7D32),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذّر اختيار الصورة: $e')));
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

      final message = !res.saved
          ? 'تعذّر حفظ البطاقة — تحقّق من مساحة التخزين وإذن الصور'
          : res.inGallery
          ? 'تم حفظ البطاقة في ألبوم الصور بجودة فائقة 🖼️✨'
          : 'حُفظت البطاقة داخل مجلد التطبيق (تعذّر الوصول للمعرض)';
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذّر حفظ البطاقة: $e')));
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
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text:
              '$textShare\n\n﴿وَذَكِّرْ فَإِنَّ الذِّكْرَىٰ تَنفَعُ الْمُؤْمِنِينَ﴾ — عبر تطبيق هُمَام 🌸',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذّر مشاركة البطاقة: $e')));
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

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1A16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'تعديل نصوص البطاقة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: _goldSoft,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: textCtrl,
                maxLines: 4,
                style: const TextStyle(color: Colors.white, height: 1.5),
                decoration: InputDecoration(
                  labelText: 'نص الذكر أو الدعاء أو الفائدة',
                  labelStyle: const TextStyle(color: Colors.white60),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: badgeCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'المرجع أو المصدر (مثل: صحيح البخاري أو كرر تؤجر)',
                  labelStyle: const TextStyle(color: Colors.white60),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: titleCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'الترويسة (هُمَام)',
                        labelStyle: const TextStyle(color: Colors.white60),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: footerCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'التذييل (ذكّر غيرك)',
                        labelStyle: const TextStyle(color: Colors.white60),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _customMainText = textCtrl.text.trim();
                    _customBadgeText = badgeCtrl.text.trim();
                    _topTitle = titleCtrl.text.trim();
                    _footerText = footerCtrl.text.trim();
                  });
                  Navigator.pop(ctx);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _goldAccent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'تطبيق التعديلات',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPresetsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1A16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome, color: _goldAccent, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'اختر نموذجاً ملهماً جاهزاً',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _goldSoft,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'إغلاق',
                    icon: const Icon(Icons.close, color: Colors.white54, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _kPresets.length,
                  separatorBuilder: (_, __) => const Divider(color: Colors.white12, height: 1),
                  itemBuilder: (_, i) {
                    final preset = _kPresets[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      title: Text(
                        preset.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        preset.badge,
                        style: const TextStyle(color: _goldAccent, fontSize: 12),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white30, size: 14),
                      onTap: () {
                        setState(() {
                          _customMainText = preset.mainText;
                          _customBadgeText = preset.badge;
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
        defaultMainText: _kPresets.first.mainText,
        defaultBadgeText: _kPresets.first.badge,
      );
    }

    final ayahAsync = ref.watch(_ayahByIdProvider(_selectedAyahId!));

    return ayahAsync.when(
      loading: () => const Scaffold(
        backgroundColor: Color(0xFF0F0A06),
        body: Center(
          child: CircularProgressIndicator(color: _goldAccent),
        ),
      ),
      error: (e, _) => Scaffold(
        backgroundColor: const Color(0xFF0F0A06),
        body: Center(
          child: Text(
            'تعذّر تحميل الآية: $e',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
      data: (ayah) {
        final surahAsync = ref.watch(_surahByIdProvider(ayah.surah));
        final surahName = surahAsync.value?.nameAr ?? '';
        return _buildEditorScaffold(
          context,
          defaultMainText: ayah.textUthmani,
          defaultBadgeText: 'سورة $surahName — آية ${ayah.ayah}',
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
    final subText = _customSubText;

        final isStory = _ratio == StoryRatio.story;
        final cardWidth = isStory ? 290.0 : 310.0;
        final cardHeight = isStory ? 490.0 : 320.0;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: const Color(0xFF0E0B08),
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              centerTitle: true,
              title: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _goldAccent.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ratioToggleItem(StoryRatio.story, Icons.crop_portrait_rounded, 'ستوري 9:16'),
                    const SizedBox(width: 4),
                    _ratioToggleItem(StoryRatio.square, Icons.crop_square_rounded, 'مربع 1:1'),
                  ],
                ),
              ),
              leading: IconButton(
                tooltip: 'رجوع',
                icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
              actions: [
                IconButton(
                  icon: const Icon(
                    Icons.edit_note_rounded,
                    color: _goldAccent,
                    size: 24,
                  ),
                  tooltip: 'تعديل النصوص',
                  onPressed: () => _showTextEditorSheet(mainText, badgeText),
                ),
              ],
            ),
            body: Column(
              children: [
                // 1. مساحة العرض والمعاينة الفاخرة للبطاقة
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () => _showTextEditorSheet(mainText, badgeText),
                            child: RepaintBoundary(
                              key: _previewKey,
                              child: IslamicLuxuryCard(
                                mainText: mainText,
                                badgeText: badgeText,
                                topTitle: _topTitle,
                                footerText: _footerText,
                                gradientColors: _gradientColors,
                                fontSize: _fontSize,
                                width: cardWidth,
                                height: cardHeight,
                                fontFamily: _fontFamily,
                                subText: subText,
                                customImagePath: _customBgPath,
                                showDecorativeFrame: _showFrame,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // شارة ناعمة تشجع على النقر لتعديل النصوص
                          InkWell(
                            onTap: () => _showTextEditorSheet(mainText, badgeText),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.touch_app_outlined, size: 13, color: _goldAccent),
                                  const SizedBox(width: 4),
                                  Text(
                                    'انقر على البطاقة لتعديل النص',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.white.withValues(alpha: 0.7),
                                      fontWeight: FontWeight.w600,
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

                // 2. الشريط البسيط والمريح لاختيار السمة والأدوات (بدون عجقة التبويبات)
                _buildSimpleControlBar(mainText, badgeText),

                // 3. شريط الحفظ والمشاركة الفوري
                _buildExportBar(mainText),
              ],
            ),
          ),
        );
  }

  Widget _ratioToggleItem(StoryRatio ratio, IconData icon, String label) {
    final isSelected = _ratio == ratio;
    return GestureDetector(
      onTap: () => setState(() => _ratio = ratio),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? _goldAccent : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.black : Colors.white70,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? Colors.black : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شريط التحكم البسيط والمريح بدون تعقيد
  Widget _buildSimpleControlBar(String mainText, String badgeText) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF15100B),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(
          top: BorderSide(
            color: _goldAccent.withValues(alpha: 0.22),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ١. شريط السمات الملكية السريع بالتمرير الأفقي
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final theme in _kThemes) ...[
                  _themeCapsule(theme),
                  const SizedBox(width: 8),
                ],
                // خيار صورة مخصصة
                InkWell(
                  onTap: _pickCustomBackground,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _customBgPath != null
                          ? _goldAccent.withValues(alpha: 0.2)
                          : Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _customBgPath != null
                            ? _goldAccent
                            : Colors.white24,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _customBgPath != null ? Icons.image : Icons.add_photo_alternate_outlined,
                          size: 15,
                          color: _goldSoft,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _customBgPath != null ? 'صورتك ✓' : 'خلفية خاصة',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _goldSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // ٢. شريط الأدوات المدمج في سطر واحد مريح
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // تبديل الخط ناعم
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      _fontMiniChip('الأميري', 'AmiriQuran'),
                      _fontMiniChip('القاهرة', 'Cairo'),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // تكبير/تصغير الخط
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'تصغير الخط',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        icon: const Icon(Icons.remove, color: _goldAccent, size: 16),
                        onPressed: () {
                          if (_fontSize > 16) setState(() => _fontSize -= 2);
                        },
                      ),
                      Text(
                        'A',
                        style: TextStyle(
                          fontSize: 12 + (_fontSize - 20) * 0.2,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        tooltip: 'تكبير الخط',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        icon: const Icon(Icons.add, color: _goldAccent, size: 16),
                        onPressed: () {
                          if (_fontSize < 36) setState(() => _fontSize += 2);
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // مفتاح الإطار الزخرفي
                InkWell(
                  onTap: () => setState(() => _showFrame = !_showFrame),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: _showFrame
                          ? _goldAccent.withValues(alpha: 0.18)
                          : Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _showFrame ? _goldAccent : Colors.white12,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _showFrame ? Icons.check_box_outlined : Icons.check_box_outline_blank,
                          size: 14,
                          color: _showFrame ? _goldSoft : Colors.white54,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'الإطار',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _showFrame ? _goldSoft : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // زر النماذج الملهمة الجاهزة
                InkWell(
                  onTap: _showPresetsSheet,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0x66D4AF37)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, size: 14, color: _goldAccent),
                        SizedBox(width: 4),
                        Text(
                          'نماذج جاهزة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _goldSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _themeCapsule(({String name, List<Color> colors}) theme) {
    final isSelected = _customBgPath == null && _gradientColors == theme.colors;
    return InkWell(
      onTap: () => setState(() {
        _customBgPath = null;
        _gradientColors = theme.colors;
      }),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? _goldAccent.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? _goldAccent : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [theme.colors.first, theme.colors[1]],
                ),
                border: Border.all(color: Colors.white30, width: 0.8),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              theme.name,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? _goldSoft : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fontMiniChip(String label, String family) {
    final isSelected = _fontFamily == family;
    return GestureDetector(
      onTap: () => setState(() => _fontFamily = family),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? _goldAccent : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? Colors.black : Colors.white70,
          ),
        ),
      ),
    );
  }

  Widget _buildExportBar(String mainText) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _goldAccent,
                  foregroundColor: const Color(0xFF1B0E06),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
                icon: _isExporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Icon(Icons.download_rounded, size: 20),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'حفظ في المعرض',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                ),
                onPressed: _isExporting ? null : _saveToGallery,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: _goldAccent, width: 1.5),
                  foregroundColor: _goldSoft,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'مشاركة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                onPressed: _isExporting ? null : () => _shareCard(mainText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

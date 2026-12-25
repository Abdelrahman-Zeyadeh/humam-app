import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/data/download_helper.dart';
import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/platform/gallery_saver.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../audio/audio_download_service.dart';
import '../audio/reciters.dart';
import '../audio/ui/reciter_avatar.dart';
import 'widgets/ayah_share_format.dart';
import 'widgets/ayah_share_pickers.dart';
import 'widgets/ayah_share_previews.dart';
import 'widgets/ayah_share_theme.dart';

enum ShareTab { text, image, audio }

enum ShareScopeMode {
  ayahs,
  fullPage,
}

class AyahShareSheet extends ConsumerStatefulWidget {
  final int? initialAyahId;
  final int? initialPage;
  final ShareScopeMode initialScopeMode;

  const AyahShareSheet({
    super.key,
    this.initialAyahId,
    this.initialPage,
    this.initialScopeMode = ShareScopeMode.ayahs,
  });

  /// فتح نافذة المشاركة لآية معيّنة بنمط الآيات المحددة (مع إمكانية التبديل لصفحة كاملة)
  static Future<void> show(BuildContext context, int ayahId) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AyahShareSheet(
        initialAyahId: ayahId,
        initialScopeMode: ShareScopeMode.ayahs,
      ),
    );
  }

  /// فتح نافذة المشاركة لصفحة مصحف كاملة بنمط صفحة القرآن (مع إمكانية اختيار الخلفية)
  static Future<void> showForPage(BuildContext context, int page) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AyahShareSheet(
        initialPage: page,
        initialScopeMode: ShareScopeMode.fullPage,
      ),
    );
  }

  @override
  ConsumerState<AyahShareSheet> createState() => _AyahShareSheetState();
}

class _AyahShareSheetState extends ConsumerState<AyahShareSheet> {
  final GlobalKey _cardPreviewKey = GlobalKey();

  late ShareScopeMode _scopeMode = widget.initialScopeMode;
  ShareTab _selectedTab = ShareTab.image;

  // حالة الآيات المحددة
  late int _surahId = 1;
  late int _fromAyah = 1;
  late int _toAyah = 1;
  Surah? _surah;
  List<Ayah> _allSurahAyahs = [];

  // حالة الصفحة الكاملة
  late int _currentPageNumber = widget.initialPage ?? 1;
  int? _juzNumber;
  String? _hizbFraction;
  List<Ayah> _pageAyahs = [];
  Map<int, String> _surahNamesMap = {};

  // خلفية وتخصيص بطاقة المصحف
  String? _customBgPath;
  MushafShareBgTheme _selectedBgTheme = MushafShareBgTheme.parchment;
  double _overlayDarkness = 0.55;
  bool _showWatermark = true;
  AyahFrameStyle _frameStyle = AyahFrameStyle.single;

  String _selectedTafsirKey = 'none';
  String _selectedReciterId = 'alafasy';

  double get _fontSize {
    final count = _scopeMode == ShareScopeMode.fullPage ? _pageAyahs.length : _selectedAyahs.length;
    if (count <= 3) return 18.0;
    if (count <= 6) return 15.0;
    if (count <= 10) return 13.0;
    if (count <= 18) return 11.5;
    return 10.5;
  }

  bool _isProcessing = false;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final repo = ref.read(quranRepositoryProvider);

    if (widget.initialAyahId != null) {
      final initialAyah = await repo.ayahById(widget.initialAyahId!);
      final surah = await repo.surahById(initialAyah.surah);
      final ayahs = await repo.ayahsForSurah(initialAyah.surah);

      _surahId = initialAyah.surah;
      _fromAyah = initialAyah.ayah;
      _toAyah = initialAyah.ayah;
      _surah = surah;
      _allSurahAyahs = ayahs;
      _currentPageNumber = initialAyah.page;
    }

    await _loadPageData(_currentPageNumber);

    if (mounted) {
      setState(() {
        _isLoaded = true;
      });
    }
  }

  Future<void> _loadPageData(int page) async {
    final repo = ref.read(quranRepositoryProvider);
    final ayahs = await repo.ayahsForPage(page);
    final juz = ayahs.isNotEmpty ? ayahs.first.juz : 1;
    final hizb = await repo.hizbForPage(page);
    final rub = await repo.rubForPage(page);
    final quarterInHizb = ((rub - 1) % 4) + 1;
    const fractionLabels = {1: 'ربع', 2: 'نصف', 3: 'ثلاثة أرباع'};
    final prefix = fractionLabels[quarterInHizb];
    final hizbStr = prefix == null ? 'الحزب $hizb' : '$prefix الحزب $hizb';

    final surahIds = ayahs.map((a) => a.surah).toSet();
    final namesMap = <int, String>{};
    for (final sId in surahIds) {
      final s = await repo.surahById(sId);
      namesMap[sId] = s.nameAr.replaceFirst('سورة ', '').replaceFirst('سُورَةُ ', '').trim();
    }

    Surah? currentSurah = _surah;
    if (ayahs.isNotEmpty) {
      currentSurah = await repo.surahById(ayahs.first.surah);
      if (_allSurahAyahs.isEmpty) {
        _allSurahAyahs = await repo.ayahsForSurah(ayahs.first.surah);
        _surahId = ayahs.first.surah;
        _fromAyah = ayahs.first.ayah;
        _toAyah = ayahs.last.ayah;
      }
    }

    if (mounted) {
      setState(() {
        _currentPageNumber = page;
        _pageAyahs = ayahs;
        _juzNumber = juz;
        _hizbFraction = hizbStr;
        _surahNamesMap = namesMap;
        _surah = currentSurah;
      });
    }
  }

  Future<void> _onSurahChanged(int newSurahId) async {
    final repo = ref.read(quranRepositoryProvider);
    final surah = await repo.surahById(newSurahId);
    final ayahs = await repo.ayahsForSurah(newSurahId);

    if (mounted) {
      setState(() {
        _surahId = newSurahId;
        _surah = surah;
        _allSurahAyahs = ayahs;
        _fromAyah = 1;
        _toAyah = ayahs.length > 5 ? 5 : ayahs.length;
      });
    }
  }

  List<Ayah> get _selectedAyahs {
    if (_allSurahAyahs.isEmpty) return [];
    return _allSurahAyahs.where((a) => a.ayah >= _fromAyah && a.ayah <= _toAyah).toList();
  }

  String get _cleanSurahName {
    if (_surah == null) return '';
    return _surah!.nameAr.replaceFirst('سورة ', '').replaceFirst('سُورَةُ ', '').trim();
  }

  Future<Uint8List?> _captureCardBytes() async {
    final boundary = _cardPreviewKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0); // حاد وآمن للذاكرة
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _pickCustomBackground() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.image,
      );
      final path = picked?.path;
      if (path != null && mounted) {
        setState(() {
          _customBgPath = path;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم اختيار الخلفية المخصصة بنجاح'),
            backgroundColor: Color(0xFF2E7D32),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر اختيار الصورة: $e')),
        );
      }
    }
  }

  static Uint8List _stripId3v2(Uint8List bytes) {
    if (bytes.length > 10 &&
        bytes[0] == 0x49 &&
        bytes[1] == 0x44 &&
        bytes[2] == 0x33) {
      final size =
          ((bytes[6] & 0x7F) << 21) |
          ((bytes[7] & 0x7F) << 14) |
          ((bytes[8] & 0x7F) << 7) |
          (bytes[9] & 0x7F);
      final headerLen = 10 + size;
      if (headerLen < bytes.length) {
        return bytes.sublist(headerLen);
      }
    }
    return bytes;
  }

  Future<File?> _prepareAudioClipFile() async {
    final tempDir = await getTemporaryDirectory();
    final reciter = reciterById(_selectedReciterId);
    final isFull = _scopeMode == ShareScopeMode.fullPage;
    final ayahs = isFull ? _pageAyahs : _selectedAyahs;

    if (reciter.mode == ReciterAudioMode.perSurahOnly) {
      final targetReciterId = _selectedReciterId;
      final local = await localSurahAudioFile(targetReciterId, _surahId);
      if (local != null) return local;

      final outFile = File(
        '${tempDir.path}/humam_${targetReciterId}_surah_$_surahId.mp3',
      );
      if (await outFile.exists() && await outFile.length() > 0) return outFile;
      final dio = createDownloadDio();
      try {
        final effectiveUrl = surahAudioUrl(targetReciterId, _surahId);
        final res = await downloadResumable(
          dio: dio,
          url: effectiveUrl,
          destination: outFile,
        );
        if (!res.success) {
          throw StateError(res.errorMessage ?? 'تعذّر تنزيل المقطع الصوتي');
        }
        return outFile;
      } finally {
        dio.close();
      }
    }

    // وضع perAyah: جمع آيات النطاق أو الصفحة بصوت القارئ المختار فعلياً
    // (لا نبدّل القارئ صمتاً لسورة كاملة لقارئ آخر أبداً).
    final targetAyahs = ayahs.take(isFull ? 40 : 20).toList();
    if (targetAyahs.isEmpty) return null;

    final outFile = File(
      '${tempDir.path}/humam_${_selectedReciterId}_${_surahId}_${targetAyahs.first.ayah}_${targetAyahs.last.ayah}.mp3',
    );
    final dio = createDownloadDio();
    final builder = BytesBuilder(copy: false);
    try {
      for (var i = 0; i < targetAyahs.length; i++) {
        final a = targetAyahs[i];
        File? local = await localAyahAudioFile(_selectedReciterId, a.surah, a.ayah);
        if (local == null) {
          final tmpAyah = File(
            '${tempDir.path}/tmp_${_selectedReciterId}_${a.surah}_${a.ayah}.mp3',
          );
          if (!await tmpAyah.exists() || await tmpAyah.length() == 0) {
            final res = await downloadResumable(
              dio: dio,
              url: ayahAudioUrl(_selectedReciterId, a.surah, a.ayah),
              destination: tmpAyah,
            );
            if (!res.success) {
              throw StateError(res.errorMessage ?? 'تعذّر جلب تلاوة الآية ${a.ayah}');
            }
          }
          local = tmpAyah;
        }
        final raw = await local.readAsBytes();
        builder.add(i == 0 ? raw : _stripId3v2(raw));
      }
      await outFile.writeAsBytes(builder.toBytes(), flush: true);
      return outFile;
    } finally {
      dio.close();
    }
  }

  Future<void> _saveAudioClip() async {
    setState(() => _isProcessing = true);
    try {
      final file = await _prepareAudioClipFile();
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'حفظ المقطع الصوتي',
        fileName: 'humam_${_surahId}_${_fromAyah}_$_toAyah.mp3',
        bytes: bytes,
      );
      if (mounted && savedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حفظ المقطع الصوتي بنجاح'),
            backgroundColor: Color(0xFF2E7D32),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر حفظ الصوت: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  String _buildShareText() {
    final isFull = _scopeMode == ShareScopeMode.fullPage;
    final ayahsToShare = isFull ? _pageAyahs : _selectedAyahs;
    if (ayahsToShare.isEmpty) return '';
    final buffer = StringBuffer();
    for (final a in ayahsToShare) {
      buffer.write('${a.textUthmani} ﴿${toArabicDigits(a.ayah)}﴾ ');
    }
    final info = isFull
        ? '[ القرآن الكريم — صفحة $_currentPageNumber — الجزء ${toArabicDigits(_juzNumber ?? 1)} ]'
        : '[ سورة $_cleanSurahName : $_fromAyah - $_toAyah ]';
    return '﴿ ${buffer.toString().trim()} ﴾\n\n$info\nبواسطة تطبيق هُمَام';
  }

  Future<void> _executeShare() async {
    final isFull = _scopeMode == ShareScopeMode.fullPage;
    final ayahsToShare = isFull ? _pageAyahs : _selectedAyahs;
    if (ayahsToShare.isEmpty) return;

    if (_selectedTab == ShareTab.text) {
      final shareText = _buildShareText();
      await SharePlus.instance.share(ShareParams(text: shareText));
      if (mounted) Navigator.pop(context);
      return;
    }

    if (_selectedTab == ShareTab.audio) {
      setState(() => _isProcessing = true);
      try {
        final audioFile = await _prepareAudioClipFile();
        if (audioFile == null) return;
        final reciter = reciterById(_selectedReciterId);
        final rangeStr = _fromAyah == _toAyah
            ? 'آية $_fromAyah'
            : 'الآيات $_fromAyah - $_toAyah';
        final caption =
            'تلاوة سورة $_cleanSurahName ($rangeStr) — بصوت القارئ: ${reciter.nameAr}\nتطبيق هُمَام';
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(audioFile.path, mimeType: 'audio/mpeg')],
            text: caption,
          ),
        );
        if (mounted) Navigator.pop(context);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذّر تجهيز المقطع الصوتي: $e')),
          );
        }
      } finally {
        if (mounted) setState(() => _isProcessing = false);
      }
      return;
    }

    // ShareTab.image
    setState(() => _isProcessing = true);
    try {
      final bytes = await _captureCardBytes();
      if (bytes == null) return;

      final tempDir = await getTemporaryDirectory();
      final filename = isFull
          ? 'humam_quran_page_$_currentPageNumber.png'
          : 'humam_ayah_${_surahId}_${_fromAyah}_$_toAyah.png';
      final filePath = '${tempDir.path}/$filename';
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      final shareTitle = isFull
          ? 'صفحة $_currentPageNumber من المصحف الشريف — تطبيق هُمَام'
          : 'سورة $_cleanSurahName ($_fromAyah - $_toAyah) — تطبيق هُمَام';

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(filePath)],
          text: shareTitle,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر مشاركة الصورة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _saveToGallery() async {
    setState(() => _isProcessing = true);
    try {
      final bytes = await _captureCardBytes();
      if (bytes == null) return;

      final isFull = _scopeMode == ShareScopeMode.fullPage;
      final displayName = isFull
          ? 'humam_page_${_currentPageNumber}_${DateTime.now().millisecondsSinceEpoch}.png'
          : 'humam_ayah_${_surahId}_${_fromAyah}_${_toAyah}_${DateTime.now().millisecondsSinceEpoch}.png';

      final result = await savePngToGallery(bytes, displayName: displayName);

      if (mounted) {
        final message = result.saved
            ? 'تم حفظ بطاقة المصحف في المعرض بنجاح'
            : 'تم حفظ الصورة بنجاح';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: const Color(0xFF2E7D32),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر حفظ الصورة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showTafsirDialog() {
    showAyahShareTafsirDialog(
      context,
      selectedKey: _selectedTafsirKey,
      onSelected: (key) => setState(() => _selectedTafsirKey = key),
    );
  }

  void _showSurahPicker() {
    showAyahShareSurahPicker(
      context,
      ref,
      currentSurahId: _surahId,
      onSurahSelected: _onSurahChanged,
    );
  }

  void _showAyahSearchPicker({required bool isFrom}) {
    showAyahShareSearchPicker(
      context,
      isFrom: isFrom,
      ayahs: _allSurahAyahs,
      fromAyah: _fromAyah,
      toAyah: _toAyah,
      onRangeChanged: (newFrom, newTo) {
        setState(() {
          _fromAyah = newFrom;
          _toAyah = newTo;
        });
      },
    );
  }

  void _showPagePicker() {
    showAyahSharePagePicker(
      context,
      currentPage: _currentPageNumber,
      onPageSelected: (newPage) => _loadPageData(newPage),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = Theme.of(context).scaffoldBackgroundColor;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = isDark ? AppColors.greenOnDark : AyahShareColors.primaryGreen;

    if (!_isLoaded || _surah == null) {
      return Container(
        height: 260,
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Center(child: CircularProgressIndicator(color: accent)),
      );
    }

    final isFull = _scopeMode == ShareScopeMode.fullPage;
    final activeAyahs = isFull ? _pageAyahs : _selectedAyahs;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(
            top: BorderSide(
              color: AyahShareColors.goldMushaf.withValues(alpha: 0.45),
              width: 1.2,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              // 1. شريط الترويسة السريع المتكامل
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF132E27), Color(0xFF0D211B)]
                        : const [Color(0xFF135B4C), Color(0xFF196E5C)],
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'إغلاق',
                      icon: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                    ),
                    const Expanded(
                      child: Text(
                        'مشاركة',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'IBMPlexSansArabic',
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    // زر التبديل السريع بين الآيات المحددة وصفحة كاملة
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() {
                        _scopeMode = isFull
                            ? ShareScopeMode.ayahs
                            : ShareScopeMode.fullPage;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isFull
                              ? AppColors.gold
                              : Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isFull ? Icons.menu_book_rounded : Icons.auto_stories_outlined,
                              size: 14,
                              color: isFull ? const Color(0xFF132E27) : Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isFull ? 'صفحة كاملة' : 'كصفحة',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: isFull ? const Color(0xFF132E27) : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  children: [
                    // 2. تبويبات النوع السريعة: [ صورة | نص | صوت ]
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppCard.surface(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppCard.border(context)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildTabButton(
                              label: 'صورة',
                              icon: Icons.image_outlined,
                              selected: _selectedTab == ShareTab.image,
                              onTap: () => setState(() => _selectedTab = ShareTab.image),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _buildTabButton(
                              label: 'نص',
                              icon: Icons.description_outlined,
                              selected: _selectedTab == ShareTab.text,
                              onTap: () => setState(() => _selectedTab = ShareTab.text),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _buildTabButton(
                              label: 'صوت',
                              icon: Icons.graphic_eq_rounded,
                              selected: _selectedTab == ShareTab.audio,
                              onTap: () => setState(() => _selectedTab = ShareTab.audio),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // 3. شريط تحديد النطاق المبسط: [ سورة ] [ من ] [ إلى ] أو رقم الصفحة
                    if (isFull)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppCard.surface(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppCard.border(context)),
                        ),
                        child: Row(
                          children: [
                            IconButton.filledTonal(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.chevron_left_rounded, size: 18),
                              tooltip: 'الصفحة السابقة',
                              onPressed: _currentPageNumber > 1
                                  ? () => _loadPageData(_currentPageNumber - 1)
                                  : null,
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: _showPagePicker,
                                borderRadius: BorderRadius.circular(10),
                                child: Column(
                                  children: [
                                    Text(
                                      'صفحة ${toArabicDigits(_currentPageNumber)} · سورة $_cleanSurahName',
                                      style: TextStyle(
                                        fontFamily: 'Amiri',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15.5,
                                        color: onSurface,
                                      ),
                                    ),
                                    if (_juzNumber != null)
                                      Text(
                                        'الجزء ${toArabicDigits(_juzNumber!)}${_hizbFraction != null ? ' · $_hizbFraction' : ''}',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: onSurface.withValues(alpha: 0.6),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton.filledTonal(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.chevron_right_rounded, size: 18),
                              tooltip: 'الصفحة التالية',
                              onPressed: _currentPageNumber < 604
                                  ? () => _loadPageData(_currentPageNumber + 1)
                                  : null,
                            ),
                          ],
                        ),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            flex: 5,
                            child: _buildSelectorBox(
                              label: 'سورة',
                              value: '${toArabicDigits(_surah!.id)}. $_cleanSurahName',
                              useAmiri: true,
                              onTap: _showSurahPicker,
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 2,
                            child: _buildSelectorBox(
                              label: 'من',
                              value: toArabicDigits(_fromAyah),
                              onTap: () => _showAyahSearchPicker(isFrom: true),
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            flex: 2,
                            child: _buildSelectorBox(
                              label: 'إلى',
                              value: toArabicDigits(_toAyah),
                              onTap: () => _showAyahSearchPicker(isFrom: false),
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),

                    // 4. شريط الأدوات الخفيف فوق المعاينة مباشرة (ألوان، صورة، تفسير، علامة مائية)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppCard.surface(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppCard.border(context)),
                      ),
                      child: Row(
                        children: [
                          if (_selectedTab == ShareTab.image) ...[
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final theme in MushafShareBgTheme.values)
                                      Padding(
                                        padding: const EdgeInsetsDirectional.only(end: 7),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(20),
                                          onTap: () => setState(() {
                                            _customBgPath = null;
                                            _selectedBgTheme = theme;
                                          }),
                                          child: Container(
                                            width: 26,
                                            height: 26,
                                            decoration: BoxDecoration(
                                              color: theme.iconColor,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: _customBgPath == null &&
                                                        _selectedBgTheme == theme
                                                    ? accent
                                                    : AppCard.border(context),
                                                width: _customBgPath == null &&
                                                        _selectedBgTheme == theme
                                                    ? 2.4
                                                    : 1.2,
                                              ),
                                            ),
                                            child: _customBgPath == null &&
                                                    _selectedBgTheme == theme
                                                ? Icon(
                                                    Icons.check,
                                                    size: 14,
                                                    color: theme.isDark
                                                        ? Colors.white
                                                        : AyahShareColors.primaryGreen,
                                                  )
                                                : null,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: _customBgPath != null
                                  ? 'إزالة الصورة الخاصة'
                                  : 'اختيار خلفية من المعرض',
                              icon: Icon(
                                _customBgPath != null
                                    ? Icons.hide_image_outlined
                                    : Icons.add_photo_alternate_outlined,
                                size: 20,
                                color: _customBgPath != null ? accent : onSurface.withValues(alpha: 0.75),
                              ),
                              onPressed: () {
                                if (_customBgPath != null) {
                                  setState(() => _customBgPath = null);
                                } else {
                                  _pickCustomBackground();
                                }
                              },
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: _frameStyle == AyahFrameStyle.single
                                  ? 'إزالة الإطار'
                                  : 'إضافة إطار واحد',
                              icon: Icon(
                                _frameStyle == AyahFrameStyle.single
                                    ? Icons.crop_square_rounded
                                    : Icons.crop_free_rounded,
                                size: 20,
                                color: _frameStyle == AyahFrameStyle.single
                                    ? accent
                                    : onSurface.withValues(alpha: 0.55),
                              ),
                              onPressed: () => setState(() {
                                _frameStyle = _frameStyle == AyahFrameStyle.single
                                    ? AyahFrameStyle.none
                                    : AyahFrameStyle.single;
                              }),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: _showWatermark ? 'إخفاء اسم التطبيق' : 'إظهار اسم التطبيق',
                              icon: Icon(
                                _showWatermark
                                    ? Icons.branding_watermark_rounded
                                    : Icons.branding_watermark_outlined,
                                size: 20,
                                color: _showWatermark ? accent : onSurface.withValues(alpha: 0.55),
                              ),
                              onPressed: () =>
                                  setState(() => _showWatermark = !_showWatermark),
                            ),
                          ] else if (_selectedTab == ShareTab.audio) ...[
                            Expanded(
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _selectedReciterId,
                                  isDense: true,
                                  isExpanded: true,
                                  items: kReciters.map((r) {
                                    return DropdownMenuItem(
                                      value: r.id,
                                      child: Row(
                                        children: [
                                          ReciterAvatar(reciter: r, radius: 10),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              r.nameAr,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) => setState(
                                    () => _selectedReciterId = val ?? 'alafasy',
                                  ),
                                ),
                              ),
                            ),
                          ] else ...[
                            Expanded(
                              child: Text(
                                'تخصيص التفسير المرافق مع الآية:',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: onSurface.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                          ],
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'إرفاق تفسير',
                            icon: Icon(
                              Icons.menu_book_rounded,
                              size: 20,
                              color: _selectedTafsirKey != 'none'
                                  ? accent
                                  : onSurface.withValues(alpha: 0.75),
                            ),
                            onPressed: _showTafsirDialog,
                          ),
                        ],
                      ),
                    ),

                    if (_selectedTab == ShareTab.image && _customBgPath != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'تعتيم الصورة:',
                            style: TextStyle(
                              fontSize: 11,
                              color: onSurface.withValues(alpha: 0.65),
                            ),
                          ),
                          const SizedBox(width: 8),
                          for (final d in [
                            (0.35, 'خفيف'),
                            (0.55, 'متوازن'),
                            (0.75, 'داكن'),
                          ])
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: ChoiceChip(
                                label: Text(d.$2, style: const TextStyle(fontSize: 10.5)),
                                visualDensity: VisualDensity.compact,
                                selected: _overlayDarkness == d.$1,
                                onSelected: (_) => setState(() => _overlayDarkness = d.$1),
                              ),
                            ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 10),

                    // 5. المعاينة الحية في قلب النافذة فوراً
                    Center(
                      child: RepaintBoundary(
                        key: _cardPreviewKey,
                        child: _selectedTab == ShareTab.text
                            ? AyahTextCardPreview(
                                isDark: isDark,
                                ayahs: activeAyahs,
                                cleanSurahName: _cleanSurahName,
                                fromAyah: _fromAyah,
                                toAyah: _toAyah,
                                selectedTafsirKey: _selectedTafsirKey,
                                ref: ref,
                              )
                            : AyahMushafImagePreview(
                                isDark: isDark,
                                ayahs: activeAyahs,
                                cleanSurahName: _cleanSurahName,
                                surahId: _surahId,
                                fromAyah: _fromAyah,
                                toAyah: _toAyah,
                                selectedTafsirKey: _selectedTafsirKey,
                                fontSize: _fontSize,
                                ref: ref,
                                isFullPage: isFull,
                                pageNumber: _currentPageNumber,
                                juzNumber: _juzNumber,
                                hizbFraction: _hizbFraction,
                                customBgPath: _customBgPath,
                                bgTheme: _selectedBgTheme,
                                overlayDarkness: _overlayDarkness,
                                surahNamesMap: _surahNamesMap,
                                showWatermark: _showWatermark,
                                frameStyle: _frameStyle,
                              ),
                      ),
                    ),
                  ],
                ),
              ),

              // 6. الشريط السفلي السريع: [ حفظ ] [ مشاركة ]
              Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                decoration: BoxDecoration(
                  color: AppCard.surface(context),
                  border: Border(
                    top: BorderSide(color: AppCard.border(context)),
                  ),
                ),
                child: Row(
                  children: [
                    if (_selectedTab == ShareTab.text) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(color: accent, width: 1.3),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text(
                          'نسخ',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                        onPressed: _isProcessing
                            ? null
                            : () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final text = _buildShareText();
                                await Clipboard.setData(ClipboardData(text: text));
                                if (!mounted) return;
                                messenger.showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    content: Text('تم نسخ النص بنجاح'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              },
                      ),
                      const SizedBox(width: 10),
                    ] else if (_selectedTab == ShareTab.image || _selectedTab == ShareTab.audio) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(color: accent, width: 1.3),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.download_rounded, size: 19),
                        label: const Text(
                          'حفظ',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                        ),
                        onPressed: _isProcessing
                            ? null
                            : (_selectedTab == ShareTab.audio
                                ? _saveAudioClip
                                : _saveToGallery),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: AppPrimaryButton(
                        label: _isProcessing ? 'جارٍ التجهيز…' : 'مشاركة',
                        icon: Icons.share_rounded,
                        color: AyahShareColors.primaryGreen,
                        loading: _isProcessing,
                        onPressed: _isProcessing ? null : _executeShare,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.greenOnDark : AyahShareColors.primaryGreen;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AyahShareColors.primaryGreen : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : onSurface.withValues(alpha: 0.65),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'IBMPlexSansArabic',
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : (isDark ? Colors.white70 : accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectorBox({
    required String label,
    required String value,
    required VoidCallback onTap,
    required bool isDark,
    bool useAmiri = false,
  }) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(13),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        decoration: BoxDecoration(
          color: AppCard.surface(context),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppCard.border(context)),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                color: isDark ? AppColors.goldOnDark : AppColors.goldDeep,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: useAmiri ? 'Amiri' : null,
                fontSize: useAmiri ? 15 : 13.5,
                fontWeight: FontWeight.w800,
                color: onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

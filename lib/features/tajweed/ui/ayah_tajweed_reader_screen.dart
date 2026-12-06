import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/data/quran/quran_database.dart';
import '../../../core/data/quran/quran_providers.dart';
import '../../../core/data/tajweed/ayah_tajweed_analyzer.dart';
import '../../../core/text/arabic_normalizer.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../audio/reciters.dart';
import 'tajweed_color_legend_sheet.dart';

/// شاشة قارئ الآيات مع أحكام التجويد وتفسير الأحكام
/// مصممة بنمط المصحف المتواصل الأنيق (كالمصحف مع التفسير) ومطابقة لنمط أحكام التجويد الكلاسيكي
class AyahTajweedReaderScreen extends ConsumerStatefulWidget {
  const AyahTajweedReaderScreen({
    super.key,
    this.initialSurah = 78,
    this.initialAyah = 1,
    this.isEmbedded = false,
  });

  final int initialSurah;
  final int initialAyah;
  final bool isEmbedded;

  @override
  ConsumerState<AyahTajweedReaderScreen> createState() =>
      _AyahTajweedReaderScreenState();
}

class _AyahTajweedReaderScreenState
    extends ConsumerState<AyahTajweedReaderScreen> {
  late int _currentSurah;
  late int _currentAyahNumber;
  double _quranFontSize = 24.0;

  List<Surah> _allSurahs = [];
  List<Ayah> _currentSurahAyahs = [];
  bool _loading = true;

  late final AudioPlayer _audioPlayer;
  StreamSubscription<PlayerState>? _playerSub;
  bool _isPlayingAudio = false;
  bool _isLoadingAudio = false;
  String _selectedReciterId = 'husary_muallim';

  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _ayahKeys = {};

  @override
  void initState() {
    super.initState();
    _currentSurah = widget.initialSurah;
    _currentAyahNumber = widget.initialAyah;

    _audioPlayer = AudioPlayer();
    _playerSub = _audioPlayer.playerStateStream.listen((state) {
      if (!mounted) return;
      final playing =
          state.playing && state.processingState != ProcessingState.completed;
      if (state.processingState == ProcessingState.completed) {
        setState(() => _isPlayingAudio = false);
      } else {
        setState(() => _isPlayingAudio = playing);
      }
    });

    _loadData();
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    _audioPlayer.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _playCurrentAyah() async {
    try {
      setState(() => _isLoadingAudio = true);
      final url = ayahAudioUrl(
        _selectedReciterId,
        _currentSurah,
        _currentAyahNumber,
      );
      await _audioPlayer.setUrl(url);
      await _audioPlayer.play();
    } catch (e) {
      debugPrint('Error playing ayah audio: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذّر تشغيل تلاوة الآية — تحقّق من الاتصال بالإنترنت',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingAudio = false);
    }
  }

  Future<void> _toggleAudio() async {
    if (_isPlayingAudio) {
      await _audioPlayer.pause();
    } else {
      await _playCurrentAyah();
    }
  }

  void _openReciterPicker() {
    final availableReciters = [
      ('husary_muallim', 'الشيخ محمود خليل الحصري (معلّم)'),
      ('minshawy_teacher', 'الشيخ محمد صديق المنشاوي (معلّم)'),
      ('alafasy', 'الشيخ مشاري راشد العفاسي'),
      ('abdulbasit_murattal', 'الشيخ عبد الباسط عبد الصمد'),
      ('dossari', 'الشيخ ياسر الدوسري'),
      ('muaiqly', 'الشيخ ماهر المعيقلي'),
    ];
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'اختر قارئ التلاوة بالتجويد',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                for (final r in availableReciters)
                  ListTile(
                    leading: Icon(
                      Icons.record_voice_over_rounded,
                      color: _selectedReciterId == r.$1
                          ? AppColors.tealDeep
                          : Colors.grey,
                    ),
                    title: Text(
                      r.$2,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: _selectedReciterId == r.$1
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: _selectedReciterId == r.$1
                            ? AppColors.tealDeep
                            : null,
                      ),
                    ),
                    trailing: _selectedReciterId == r.$1
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.tealDeep,
                          )
                        : null,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      setState(() => _selectedReciterId = r.$1);
                      if (_isPlayingAudio) {
                        _playCurrentAyah();
                      }
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final repo = ref.read(quranRepositoryProvider);
    final surahs = await repo.allSurahs();
    final ayahs = await repo.ayahsForSurah(_currentSurah);

    if (!mounted) return;
    setState(() {
      _allSurahs = surahs;
      _currentSurahAyahs = ayahs;
      _ayahKeys.clear();
      for (final a in ayahs) {
        _ayahKeys[a.ayah] = GlobalKey();
      }
      if (_currentAyahNumber > ayahs.length) {
        _currentAyahNumber = 1;
      }
      _loading = false;
    });

    if (_currentAyahNumber > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToAyah(_currentAyahNumber);
      });
    }
  }

  Future<void> _changeSurah(
    int surahNum, {
    int targetAyah = 1,
    bool playImmediately = false,
  }) async {
    setState(() => _loading = true);
    final repo = ref.read(quranRepositoryProvider);
    final ayahs = await repo.ayahsForSurah(surahNum);

    if (!mounted) return;
    setState(() {
      _currentSurah = surahNum;
      _currentSurahAyahs = ayahs;
      _currentAyahNumber = targetAyah.clamp(1, ayahs.length);
      _ayahKeys.clear();
      for (final a in ayahs) {
        _ayahKeys[a.ayah] = GlobalKey();
      }
      _loading = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (targetAyah > 1) {
        _scrollToAyah(targetAyah);
      } else if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });

    if (playImmediately) {
      _playCurrentAyah();
    } else if (_isPlayingAudio) {
      _audioPlayer.pause();
    }
  }

  void _scrollToAyah(int ayahNum) {
    final key = _ayahKeys[ayahNum];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        alignment: 0.1,
      );
    }
  }

  void _nextAyah() {
    if (_currentAyahNumber < _currentSurahAyahs.length) {
      setState(() => _currentAyahNumber++);
      _scrollToAyah(_currentAyahNumber);
      if (_isPlayingAudio) _playCurrentAyah();
    } else if (_currentSurah < 114) {
      _changeSurah(
        _currentSurah + 1,
        targetAyah: 1,
        playImmediately: _isPlayingAudio,
      );
    }
  }

  void _prevAyah() {
    if (_currentAyahNumber > 1) {
      setState(() => _currentAyahNumber--);
      _scrollToAyah(_currentAyahNumber);
      if (_isPlayingAudio) _playCurrentAyah();
    } else if (_currentSurah > 1) {
      _changeSurah(
        _currentSurah - 1,
        targetAyah: 1,
        playImmediately: _isPlayingAudio,
      );
    }
  }

  void _openSurahPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'اختر السورة الكريمة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: _allSurahs.length,
                    itemBuilder: (_, index) {
                      final s = _allSurahs[index];
                      final isSelected = s.id == _currentSurah;
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: isSelected
                              ? AppColors.tealDeep
                              : AppColors.tealDeep.withValues(alpha: 0.1),
                          child: Text(
                            '${s.id}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.tealDeep,
                            ),
                          ),
                        ),
                        title: Text(
                          s.nameAr,
                          style: TextStyle(
                            fontFamily: 'AmiriQuran',
                            fontSize: 18,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected ? AppColors.tealDeep : null,
                          ),
                        ),
                        subtitle: Text(
                          '${s.revelationPlace == 'makkah' ? 'مكية' : 'مدنية'} • ${s.ayahCount} آية',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: isSelected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.tealDeep,
                              )
                            : null,
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          _changeSurah(s.id);
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _openAyahPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'اختر الآية من سورة ${_allSurahs.isNotEmpty ? _allSurahs.firstWhere((s) => s.id == _currentSurah).nameArPlain : ""}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: GridView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 1.15,
                        ),
                    itemCount: _currentSurahAyahs.length,
                    itemBuilder: (_, index) {
                      final ayahNum = index + 1;
                      final isSelected = ayahNum == _currentAyahNumber;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          setState(() => _currentAyahNumber = ayahNum);
                          _scrollToAyah(ayahNum);
                          if (_isPlayingAudio) _playCurrentAyah();
                        },
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.tealDeep
                                : AppColors.tealDeep.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.tealDeep
                                  : AppColors.tealDeep.withValues(alpha: 0.22),
                              width: isSelected ? 1.8 : 1.0,
                            ),
                          ),
                          child: Text(
                            toArabicDigits(ayahNum),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.tealDeep,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _copyAyah(Ayah ayah, List<AyahTajweedRule> rules, Surah? surah) {
    final cleanText = stripQuranicMarksForDisplay(ayah.textUthmani);
    final sb = StringBuffer();
    sb.writeln('﴿ $cleanText ﴾ [${surah?.nameArPlain ?? ""} ${ayah.ayah}]');
    sb.writeln();
    if (rules.isNotEmpty) {
      sb.writeln('أحكام التجويد:');
      for (final r in rules) {
        sb.writeln('• ${r.ruleName}: ﴿ ${r.word} ﴾ - ${r.explanation}');
      }
    }
    Clipboard.setData(ClipboardData(text: sb.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ نص الآية وأحكام تجويدها بنجاح'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    final currentSurahObj = _allSurahs.isNotEmpty
        ? _allSurahs.firstWhere(
            (s) => s.id == _currentSurah,
            orElse: () => _allSurahs.first,
          )
        : null;

    final currentAyahObj = _currentSurahAyahs.isNotEmpty
        ? _currentSurahAyahs.firstWhere(
            (a) => a.ayah == _currentAyahNumber,
            orElse: () => _currentSurahAyahs.first,
          )
        : null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: widget.isEmbedded
            ? null
            : AppBar(
                title: Column(
                  children: [
                    const Text(
                      'أحكام التجويد',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (currentSurahObj != null && currentAyahObj != null)
                      Text(
                        '${currentSurahObj.nameArPlain} • آية $_currentAyahNumber',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                  ],
                ),
                centerTitle: true,
                actions: [
                  IconButton(
                    icon: const Icon(Icons.palette_outlined),
                    tooltip: 'دليل ألوان التجويد',
                    onPressed: () => TajweedColorLegendSheet.show(context),
                  ),
                ],
              ),
        body: _loading
            ? const LoadingState(label: 'جارٍ تحميل أحكام التجويد…')
            : Column(
                children: [
                  // شريط اختيار السورة والآية
                  _buildSelectionBar(isDark, onSurface, currentSurahObj),

                  // المحتوى المتواصل لقراءة الآيات وشرح أحكام التجويد مطابقة للصورة
                  Expanded(
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                      itemCount: _currentSurahAyahs.length,
                      itemBuilder: (context, index) {
                        final ayah = _currentSurahAyahs[index];
                        final isSelected = ayah.ayah == _currentAyahNumber;
                        final rules = AyahTajweedAnalyzer.analyzeAyah(
                          surahNumber: _currentSurah,
                          ayahNumber: ayah.ayah,
                          ayahText: ayah.textUthmani,
                        );

                        return Container(
                          key: _ayahKeys[ayah.ayah],
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // رأس السورة والبسملة إن كانت الآية الأولى
                              if (ayah.ayah == 1 &&
                                  currentSurahObj != null) ...[
                                _buildSurahHeaderBanner(
                                  currentSurahObj,
                                  isDark,
                                  onSurface,
                                ),
                                const SizedBox(height: 16),
                              ],

                              // بطاقة الآية بنمط المصحف مع أحكام التجويد
                              _buildAyahClassicalTile(
                                ayah: ayah,
                                surah: currentSurahObj,
                                rules: rules,
                                isSelected: isSelected,
                                isDark: isDark,
                                onSurface: onSurface,
                                onTap: () {
                                  setState(
                                    () => _currentAyahNumber = ayah.ayah,
                                  );
                                  if (_isPlayingAudio) _playCurrentAyah();
                                },
                              ),

                              const SizedBox(height: 16),
                              Divider(
                                height: 1,
                                color: (isDark ? Colors.white : Colors.black)
                                    .withValues(alpha: 0.08),
                              ),
                              const SizedBox(height: 16),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
        bottomNavigationBar: _buildClassicalBottomBar(
          isDark,
          onSurface,
          currentAyahObj,
          currentSurahObj,
        ),
      ),
    );
  }

  Widget _buildSelectionBar(
    bool isDark,
    Color onSurface,
    Surah? currentSurahObj,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF18222E) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.lineDark : AppColors.line,
          ),
        ),
      ),
      child: Row(
        children: [
          // اختيار السورة
          Expanded(
            flex: 3,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _openSurahPicker,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.tealDeep.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.menu_book_rounded,
                      size: 16,
                      color: AppColors.tealDeep,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        currentSurahObj?.nameArPlain ?? 'اختر السورة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.tealDeep,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_drop_down,
                      size: 18,
                      color: AppColors.tealDeep,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // اختيار الآية
          Expanded(
            flex: 2,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _openAyahPicker,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.goldDeep.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.format_list_numbered_rounded,
                      size: 16,
                      color: AppColors.goldDeep,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'آية $_currentAyahNumber / ${_currentSurahAyahs.length}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.goldDeep,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSurahHeaderBanner(Surah surah, bool isDark, Color onSurface) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.tealDeep.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.tealDeep.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Text(
            surah.nameAr,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${surah.revelationPlace == 'makkah' ? 'مكية' : 'مدنية'} • ${surah.ayahCount} آية',
            style: TextStyle(
              fontSize: 12,
              color: onSurface.withValues(alpha: 0.6),
            ),
          ),
          if (surah.bismillahPre == 1) ...[
            const SizedBox(height: 14),
            Text(
              'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 23,
                color: onSurface,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// بطاقة الآية الكريمة المنسقة تماماً مثل الصورة:
  /// الآية محاطة بقوسي الآية ﴿ ... ﴾ [اسم السورة ورقم الآية]
  /// وتحتها مباشرة شرح أحكام التجويد
  Widget _buildAyahClassicalTile({
    required Ayah ayah,
    required Surah? surah,
    required List<AyahTajweedRule> rules,
    required bool isSelected,
    required bool isDark,
    required Color onSurface,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.tealDeep.withValues(alpha: isDark ? 0.12 : 0.06)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: isSelected
              ? Border.all(
                  color: AppColors.tealDeep.withValues(alpha: 0.3),
                  width: 1.2,
                )
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // نص الآية الكريمة مع التلوين
            _buildClassicalAyahText(
              ayah.textUthmani,
              surah?.nameArPlain ?? '',
              ayah.ayah,
              rules,
              isDark,
              onSurface,
            ),
            const SizedBox(height: 10),

            // قائمة أحكام التجويد للآية (مثل: في الميم المشددة من ﴿ عَمَّا ﴾ غنة)
            if (rules.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'تُقرأ الآية الكريمة بالأحكام الأصلية (مد طبيعي بحركتين وإظهار الحروف)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: onSurface.withValues(alpha: 0.5),
                    fontFamily: 'Cairo',
                  ),
                ),
              )
            else
              for (final rule in rules)
                _buildTajweedRuleLine(rule, isDark, onSurface),
          ],
        ),
      ),
    );
  }

  /// نص الآية الكريمة: ﴿ الآية الكريمة ﴾ [السورة رقم]
  Widget _buildClassicalAyahText(
    String textUthmani,
    String surahName,
    int ayahNum,
    List<AyahTajweedRule> rules,
    bool isDark,
    Color onSurface,
  ) {
    final words = textUthmani
        .split(RegExp(r'\s+'))
        .where((w) => w.trim().isNotEmpty)
        .toList();
    final spans = <InlineSpan>[
      TextSpan(
        text: '﴿ ',
        style: TextStyle(
          fontFamily: 'AmiriQuran',
          fontSize: _quranFontSize + 2,
          color: AppColors.goldDeep,
          fontWeight: FontWeight.bold,
        ),
      ),
    ];

    for (var i = 0; i < words.length; i++) {
      final rawWord = words[i];
      final cleanWord = rawWord
          .replaceAll(
            RegExp(r'[\u06DD0-9\u0660-\u0669\(\)\{\}\[\]\<\>\«\»]+'),
            '',
          )
          .trim();
      final normWord = normalizeArabicSearch(cleanWord);

      AyahTajweedRule? matchedRule;
      for (final r in rules) {
        final rNorm = normalizeArabicSearch(r.word);
        if (normWord == rNorm ||
            normWord.contains(rNorm) ||
            rNorm.contains(normWord)) {
          matchedRule = r;
          break;
        }
      }

      if (matchedRule != null) {
        spans.add(
          TextSpan(
            text: '$cleanWord ',
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: _quranFontSize,
              height: 1.85,
              color: matchedRule.color,
              fontWeight: FontWeight.w800,
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: '$cleanWord ',
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: _quranFontSize,
              height: 1.85,
              color: onSurface,
            ),
          ),
        );
      }
    }

    spans.add(
      TextSpan(
        text: '﴾ ',
        style: TextStyle(
          fontFamily: 'AmiriQuran',
          fontSize: _quranFontSize + 2,
          color: AppColors.goldDeep,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    spans.add(
      TextSpan(
        text: '[$surahName $ayahNum]',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: onSurface.withValues(alpha: 0.55),
        ),
      ),
    );

    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
    );
  }

  /// سطر الحكم التجويدي مثل الصورة:
  /// في الميم المشددة من ﴿ عَمَّا ﴾ غنة
  /// ﴿ وَسَلَامٌ عَلَى ﴾ إظهار حلقي
  /// ﴿ الْعَالَمِينَ ﴾ مد عارض للسكون
  Widget _buildTajweedRuleLine(
    AyahTajweedRule rule,
    bool isDark,
    Color onSurface,
  ) {
    final ruleName = rule.ruleName.replaceAll(RegExp(r'\([^)]*\)'), '').trim();
    final isGhunnah =
        rule.category.contains('غنة') || rule.ruleName.contains('غنة');

    final prefix = isGhunnah
        ? (rule.ruleName.contains('نون')
              ? 'في النون المشددة من '
              : 'في الميم المشددة من ')
        : '';
    final suffix = isGhunnah ? 'غنة' : ruleName;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Text.rich(
        TextSpan(
          style: TextStyle(
            fontSize: 13.5,
            height: 1.6,
            color: isDark ? const Color(0xFFD1D5DB) : const Color(0xFF374151),
            fontFamily: 'Cairo',
          ),
          children: [
            if (prefix.isNotEmpty) TextSpan(text: prefix),
            TextSpan(
              text: '﴿ ${rule.word} ﴾ ',
              style: TextStyle(
                color: rule.color,
                fontWeight: FontWeight.w800,
                fontFamily: 'AmiriQuran',
                fontSize: 16.5,
              ),
            ),
            TextSpan(
              text: suffix,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (rule.explanation.contains('ست حركات') ||
                rule.ruleName.contains('لازم'))
              const TextSpan(text: ' يُمَد ست حركات'),
            if (rule.explanation.contains('عارض للسكون'))
              const TextSpan(text: '، وكذا سائر الآيات الموقوف عليها'),
          ],
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.rtl,
      ),
    );
  }

  /// شريط التحكم السفلي المطابق تماماً للصورة المرفقة
  Widget _buildClassicalBottomBar(
    bool isDark,
    Color onSurface,
    Ayah? currentAyah,
    Surah? currentSurah,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D28) : Colors.white,
        border: Border(
          top: BorderSide(color: isDark ? AppColors.lineDark : AppColors.line),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // سهم للأسفل (الآية التالية)
            _buildToolbarIcon(
              icon: Icons.keyboard_arrow_down_rounded,
              tooltip: 'الآية التالية',
              onTap: _nextAyah,
              isDark: isDark,
            ),

            // سهم للأعلى (الآية السابقة)
            _buildToolbarIcon(
              icon: Icons.keyboard_arrow_up_rounded,
              tooltip: 'الآية السابقة',
              onTap: _prevAyah,
              isDark: isDark,
            ),

            // تصغير الخط -1
            _buildToolbarText(
              label: '-١',
              tooltip: 'تصغير حجم الخط',
              onTap: () {
                if (_quranFontSize > 18) setState(() => _quranFontSize -= 2);
              },
              isDark: isDark,
            ),

            // تكبير الخط +1
            _buildToolbarText(
              label: '+١',
              tooltip: 'تكبير حجم الخط',
              onTap: () {
                if (_quranFontSize < 38) setState(() => _quranFontSize += 2);
              },
              isDark: isDark,
            ),

            // زر نسخ الآية وأحكامها
            _buildToolbarIcon(
              icon: Icons.copy_rounded,
              tooltip: 'نسخ الآية وأحكام التجويد',
              onTap: () {
                if (currentAyah != null) {
                  final rules = AyahTajweedAnalyzer.analyzeAyah(
                    surahNumber: _currentSurah,
                    ayahNumber: currentAyah.ayah,
                    ayahText: currentAyah.textUthmani,
                  );
                  _copyAyah(currentAyah, rules, currentSurah);
                }
              },
              isDark: isDark,
            ),

            // زر استماع تلاوة بالصوت
            _buildToolbarIcon(
              icon: _isLoadingAudio
                  ? Icons.hourglass_top_rounded
                  : (_isPlayingAudio
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded),
              tooltip: _isPlayingAudio
                  ? 'إيقاف التلاوة'
                  : 'استماع لتلاوة الآية',
              onTap: _toggleAudio,
              onLongPress: _openReciterPicker,
              isDark: isDark,
              accentColor: AppColors.tealDeep,
            ),

            // زر دليل الألوان
            _buildToolbarIcon(
              icon: Icons.info_outline_rounded,
              tooltip: 'دليل ألوان التجويد',
              onTap: () => TajweedColorLegendSheet.show(context),
              isDark: isDark,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbarIcon({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
    required bool isDark,
    Color? accentColor,
  }) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 40,
        height: 38,
        decoration: BoxDecoration(
          color:
              (accentColor ??
                      (isDark
                          ? const Color(0xFF223142)
                          : const Color(0xFFE2E8F0)))
                  .withValues(alpha: accentColor != null ? 0.15 : 0.7),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                (accentColor ?? (isDark ? AppColors.lineDark : AppColors.line)),
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          size: 20,
          color:
              accentColor ??
              (isDark ? Colors.white70 : const Color(0xFF334155)),
        ),
      ),
    );
  }

  Widget _buildToolbarText({
    required String label,
    required String tooltip,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 40,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: (isDark ? const Color(0xFF223142) : const Color(0xFFE2E8F0))
              .withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? AppColors.lineDark : AppColors.line,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white70 : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}

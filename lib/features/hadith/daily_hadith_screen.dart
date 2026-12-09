import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/user/user_prefs.dart' show sharedPreferencesProvider;
import '../../core/text/time_format.dart' show toArabicDigits;
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import 'data/daily_hadith_data.dart';
import 'hadith_books_screen.dart';
import 'hadith_download_service.dart';
import 'widgets/daily_hadith_card.dart';
import 'widgets/daily_hadith_category_chips.dart';
import 'widgets/daily_hadith_fawaid_card.dart';
import 'widgets/daily_hadith_index_sheet.dart';
import 'widgets/daily_hadith_navigation_bar.dart';
import 'widgets/daily_hadith_notification_card.dart';
import '../story_maker/models/story_content.dart';
import '../story_maker/ui/ayah_story_maker_screen.dart';
import '../shared/native_template_share_sheet.dart';
import '../hadith_verification/ui/hadith_verification_screen.dart';

export 'data/daily_hadith_data.dart';


String _cleanQueryForVerification(String content) {
  var text = content;
  final markers = [
    'قال رسول الله ﷺ:',
    'قال رسول الله ﷺ',
    'قال النبي ﷺ:',
    'قال النبي ﷺ',
    'سمعت رسول الله ﷺ يقول:',
    'عن النبي ﷺ قال:',
    'أنه قال:',
  ];
  for (final marker in markers) {
    final idx = text.indexOf(marker);
    if (idx != -1) {
      text = text.substring(idx + marker.length).trim();
      break;
    }
  }
  text = text.replaceAll(RegExp(r'[«»"“”\(\)\.]'), ' ').trim();
  final words = text.split(RegExp(r'\s+')).where((w) => w.length > 1).toList();
  if (words.length > 7) {
    return words.take(6).join(' ');
  }
  return text.isNotEmpty ? text : content;
}


class DailyHadithScreen extends ConsumerStatefulWidget {
  const DailyHadithScreen({
    super.key,
    this.initialIndex,
    this.initialHadithId,
    this.scrollToFawaid = false,
  });

  final int? initialIndex;
  final int? initialHadithId;
  final bool scrollToFawaid;

  @override
  ConsumerState<DailyHadithScreen> createState() => _DailyHadithScreenState();
}

const _kHadithVarietyBannerDismissedKey = 'daily_hadith_variety_banner_dismissed';

class _DailyHadithScreenState extends ConsumerState<DailyHadithScreen> {
  late final ScrollController _scrollController;
  int _selectedIndex = 0;
  String _selectedCategory = 'الكل';
  String _searchQuery = '';
  bool _varietyBannerDismissed = false;
  double _fontSize = 21.0;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _fontSize = ref.read(sharedPreferencesProvider).getDouble('daily_hadith_font_size') ?? 21.0;
    final initialIdx = widget.initialIndex;
    final initialId = widget.initialHadithId;
    if (initialIdx != null && initialIdx >= 0 && initialIdx < kCuratedDailyHadiths.length) {
      _selectedIndex = initialIdx;
    } else if (initialId != null) {
      final found = kCuratedDailyHadiths.indexWhere((h) => h.id == initialId);
      _selectedIndex = found != -1 ? found : 0;
    } else {
      final now = DateTime.now();
      final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
      _selectedIndex = dayOfYear % kCuratedDailyHadiths.length;
    }
    _varietyBannerDismissed =
        ref.read(sharedPreferencesProvider).getBool(_kHadithVarietyBannerDismissedKey) ?? false;

    if (widget.scrollToFawaid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            260,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _dismissVarietyBanner() {
    setState(() => _varietyBannerDismissed = true);
    ref.read(sharedPreferencesProvider).setBool(_kHadithVarietyBannerDismissedKey, true);
  }

  List<DailyHadithItem> get _filteredHadiths {
    return kCuratedDailyHadiths.where((h) {
      final matchesCat =
          _selectedCategory == 'الكل' || h.category == _selectedCategory;
      final matchesQuery = _searchQuery.isEmpty ||
          h.matn.contains(_searchQuery) ||
          h.narrator.contains(_searchQuery) ||
          h.source.contains(_searchQuery) ||
          h.fawaid.any((f) => f.contains(_searchQuery));
      return matchesCat && matchesQuery;
    }).toList();
  }

  void _pickRandomHadith() {
    HapticFeedback.mediumImpact();
    final list = _filteredHadiths;
    if (list.isEmpty) return;
    final r = math.Random().nextInt(list.length);
    final target = list[r];
    setState(() {
      _selectedIndex = kCuratedDailyHadiths.indexOf(target);
    });
  }

  void _shareHadith(DailyHadithItem hadith) {
    final text = 'حديث اليوم:\n\n'
        '«${hadith.matn}»\n\n'
        'الراوي: ${hadith.narrator}\n'
        'المصدر: ${hadith.source} (${hadith.grade})\n\n'
        'من فوائد الحديث:\n'
        '${hadith.fawaid.map((f) => '• $f').join('\n')}\n\n'
        'تطبيق هُمَام';
    SharePlus.instance.share(ShareParams(text: text));
  }

  void _copyHadith(DailyHadithItem hadith) {
    final text = '«${hadith.matn}»\n[${hadith.source}]';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ الحديث الشريف إلى الحافظة'),
        backgroundColor: Color(0xFF1B8A72),
      ),
    );
  }

  void _showAllHadithsSheet() {
    showDailyHadithIndexSheet(
      context,
      selectedIndex: _selectedIndex,
      filteredHadiths: () => _filteredHadiths,
      onSearchChanged: (v) => setState(() => _searchQuery = v),
      onHadithSelected: (origIndex) => setState(() => _selectedIndex = origIndex),
    );
  }

  void _changeFontSize(double delta) {
    final newSize = (_fontSize + delta).clamp(16.0, 32.0);
    setState(() => _fontSize = newSize);
    ref.read(sharedPreferencesProvider).setDouble('daily_hadith_font_size', newSize);
  }

  void _showFontSizeDialog() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'حجم خط الحديث الشريف',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton.filledTonal(
                          icon: const Icon(Icons.remove_rounded),
                          tooltip: 'تصغير',
                          onPressed: _fontSize > 16
                              ? () {
                                  _changeFontSize(-2);
                                  setSheetState(() {});
                                }
                              : null,
                        ),
                        const SizedBox(width: 24),
                        Text(
                          '${toArabicDigits(_fontSize.toInt())} نقطة',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B8A72),
                          ),
                        ),
                        const SizedBox(width: 24),
                        IconButton.filledTonal(
                          icon: const Icon(Icons.add_rounded),
                          tooltip: 'تكبير',
                          onPressed: _fontSize < 32
                              ? () {
                                  _changeFontSize(2);
                                  setSheetState(() {});
                                }
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '« إنما الأعمال بالنيات وإنما لكل امرئ ما نوى »',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: _fontSize,
                        height: 1.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hadith = kCuratedDailyHadiths[_selectedIndex];
    // لا تنويع فعلي بلا تنزيل كتاب حديث حقيقي (البخاري/مسلم/إلخ) —
    // الكتابان المضمَّنان بالتطبيق (الأربعون النووية/القدسية) بلا تنزيل لا
    // يُحسبان هون؛ "حديث اليوم" بيدور على قائمة مختارة يدوياً تضم أكثر من ١٠٠ حديث
    // (`kCuratedDailyHadiths`) بغضّ النظر عن هالبانر، لكن التنزيل يفتح
    // للمستخدم تصفّح/بحث آلاف الأحاديث الحقيقية بميزة "موسوعة الحديث".
    final hasDownloadedAnyBook = ref.watch(
      hadithDownloadControllerProvider.select((s) => s.downloadedKeys.isNotEmpty),
    );

    final categories = [
      'الكل',
      'الإخلاص والنية',
      'الصلاة والطهور',
      'فضل القرآن والعلم',
      'الصبر واليقين',
      'حسن الخلق والرفق',
      'بر الوالدين وصلة الرحم',
      'حفظ اللسان والآداب',
      'فضل الذكر والدعاء',
      'الصدقة والإنفاق',
      'التوبة والاستغفار',
      'الأمانة والصدق',
      'محبة المسلمين والأخوة',
    ];

    return Scaffold(
      appBar: GradientAppBar(
        title: 'أحاديث نبوية مختارة',
        centerTitle: true,
        colors: const [AppColors.tealDeep, AppColors.greenDeep],
        actions: [
          IconButton(
            icon: const Icon(Icons.shuffle_rounded),
            tooltip: 'حديث آخر',
            onPressed: _pickRandomHadith,
          ),
          IconButton(
            icon: const Icon(Icons.format_size_rounded),
            tooltip: 'حجم الخط',
            onPressed: _showFontSizeDialog,
          ),
          IconButton(
            icon: const Icon(Icons.list_alt_rounded),
            tooltip: 'فهرس الأحاديث',
            onPressed: _showAllHadithsSheet,
          ),
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'مشاركة',
            onPressed: () => _shareHadith(hadith),
          ),
        ],
      ),
      body: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!hasDownloadedAnyBook && !_varietyBannerDismissed) ...[
            _HadithVarietyBanner(onDismiss: _dismissVarietyBanner),
            const SizedBox(height: 14),
          ],

          // شريط الفئات السريعة
          DailyHadithCategoryChips(
            categories: categories,
            selectedCategory: _selectedCategory,
            onCategorySelected: (cat) {
              setState(() {
                _selectedCategory = cat;
                final filtered = _filteredHadiths;
                if (filtered.isNotEmpty && !filtered.contains(hadith)) {
                  _selectedIndex = kCuratedDailyHadiths.indexOf(filtered.first);
                }
              });
            },
          ),
          const SizedBox(height: 12),

          // شريط التنقل بين الأحاديث وزر الحديث العشوائي
          DailyHadithNavigationBar(
            hadithId: hadith.id,
            totalCount: kCuratedDailyHadiths.length,
            onPrevious: _selectedIndex > 0
                ? () => setState(() => _selectedIndex--)
                : null,
            onNext: _selectedIndex < kCuratedDailyHadiths.length - 1
                ? () => setState(() => _selectedIndex++)
                : null,
            onRandom: _pickRandomHadith,
          ),
          const SizedBox(height: 14),

          // كرت متن الحديث الرئيسي
          DailyHadithCard(
            hadith: hadith,
            fontSize: _fontSize,
            onCopy: () => _copyHadith(hadith),
            onShare: () => _shareHadith(hadith),
            onDesignCard: () {
              final shareText =
                  '«${hadith.matn}»\nالراوي: ${hadith.narrator} · ${hadith.source} (${hadith.grade})\nتطبيق هُمَام';
              NativeTemplateShareSheet.showHadith(
                context,
                hadithText: hadith.matn,
                narrator: hadith.narrator,
                sourceBook: hadith.source,
                grade: hadith.grade,
                benefit: hadith.fawaid.isNotEmpty ? hadith.fawaid.first : null,
                shareText: shareText,
                onOpenStoryMaker: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AyahStoryMakerScreen(
                        initialContent: HadithContent(
                          hadithText: hadith.matn,
                          narrator: hadith.narrator,
                          sourceBook: '${hadith.source} (${hadith.grade})',
                          explanation: hadith.fawaid.isNotEmpty
                              ? hadith.fawaid.first
                              : null,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
            onVerifyDorar: () {
              final q = _cleanQueryForVerification(hadith.matn);
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => HadithVerificationScreen(
                    initialQuery: q,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),

          // الفوائد والدروس المستنبطة
          DailyHadithFawaidCard(fawaid: hadith.fawaid),
          const SizedBox(height: 16),

          // زر استكشاف حديث آخر
          Center(
            child: OutlinedButton.icon(
              onPressed: _pickRandomHadith,
              icon: const Icon(Icons.shuffle_rounded, size: 18),
              label: const Text(
                'حديث آخر (استكشاف عشوائي)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // كرت ضبط إشعار حديث اليوم
          const DailyHadithNotificationCard(),
        ],
      ),
    );
  }
}

/// بانر اقتراح تنزيل كتاب حديث (بطلب صريح) — يظهر فقط لمن لم يُنزّل أي
/// كتاب بعد، ويختفي دائماً بعد إغلاقه يدوياً (`_kHadithVarietyBannerDismissedKey`)
/// حتى لو نزّل كتاباً لاحقاً ثم حذفه. الهدف تعريف المستخدم أن "حديث اليوم"
/// الحالي مبني على قائمة مختارة يدوياً محدودة، وأن تنزيل كتاب حقيقي (من
/// شاشة "موسوعة الحديث") يفتح له تصفّح وبحث آلاف الأحاديث الحقيقية.
class _HadithVarietyBanner extends StatelessWidget {
  const _HadithVarietyBanner({required this.onDismiss});
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.goldDeep.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.goldDeep.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.auto_stories_outlined, color: AppColors.goldDeep, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'حديث اليوم حالياً من قائمة مختارة محدودة',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text(
                  'نزّل كتاب حديث كامل (كصحيح البخاري أو مسلم) من "موسوعة الحديث" لتنويع أكبر وتصفّح آلاف الأحاديث.',
                  style: TextStyle(fontSize: 11, height: 1.5),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const HadithBooksScreen()),
                  ),
                  child: const Text(
                    'تصفّح كتب الحديث ونزّل واحداً ←',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.goldDeep),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            tooltip: 'إخفاء',
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

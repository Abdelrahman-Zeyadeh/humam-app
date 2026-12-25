import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/search_history_prefs.dart';
import '../../core/data/user/tool_usage_prefs.dart';
import '../../core/data/user/user_prefs.dart';
import '../../core/navigation/bottom_dock_padding_provider.dart';
import '../../core/text/arabic_normalizer.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/soft_ui.dart';
import '../../core/widgets/search_history_chips.dart';
import '../azkar/tasbih_screen.dart';
import '../fasting/ui/fasting_assistant_screen.dart';
import '../favorites/favorites_screen.dart';
import '../groups/ui/groups_hub_screen.dart';
import '../hadith/daily_hadith_screen.dart';
import '../hadith/hadith_books_screen.dart';
import '../hijri/hijri_calendar_screen.dart';
import '../hifz/hifz_center_screen.dart';
import '../hifz/clean_tasmee_screen.dart';
import '../hifz/mutashabihat_screen.dart';
import '../khatma/khatma_screen.dart';
import '../names_of_allah/names_of_allah_screen.dart';
import '../prayer/qibla_screen.dart';
import '../profile/achievements_screen.dart';
import '../profile/profile_stats_screen.dart';
import '../qiyam/qiyam_screen.dart';
import '../radio/quran_radio_screen.dart';
import '../duroos/duroos_screen.dart';
import '../tajweed/ui/tajweed_screen.dart';
import '../onboarding/onboarding_target_keys.dart';
import '../settings/settings_screen.dart';
import '../story_maker/ui/ayah_story_maker_screen.dart';
import '../audio/audio_downloads_screen.dart';
import '../hadith_verification/ui/hadith_verification_screen.dart';
import '../habits/custom_habits_screen.dart';
import 'reminders_screen.dart';

/// أداة داخل مركز الأدوات
class _ToolItem {
  const _ToolItem({
    required this.id,
    required this.title,
    this.nameEn = '',
    this.keywords = const [],
    required this.icon,
    required this.category,
    required this.color,
    required this.onTap,
    this.featured = false,
  });

  final String id;
  final String title;
  final String nameEn;
  final List<String> keywords;
  final IconData icon;
  final String category;
  final Color color;
  final void Function(BuildContext context, WidgetRef ref) onTap;

  /// ميزة رئيسية بالتطبيق (خطة ختمة/حفظ) — تُميَّز بصرياً عن باقي
  /// الأدوات البسيطة داخل نفس الفئة بدل ما تكون بنفس الوزن حرفياً.
  final bool featured;
}

/// تعريف فئة الأدوات
class _CategoryDef {
  const _CategoryDef({
    required this.title,
    required this.icon,
    required this.color,
    required this.darkColor,
  });

  final String title;
  final IconData icon;
  final Color color;
  final Color darkColor;
}

/// يشتق درجة (أفتح/أغمق) من لون فئة الأداة الأساسي حسب موقع الأداة
/// ضمن فئتها — بدل تلوين كل أداة بلون عشوائي منفصل بلا نظام (كانت أيقونات
/// "أدواتي" خليطاً من بنفسجي/أخضر/برتقالي/وردي بلا رابط)، فتنتمي كل أدوات
/// نفس الفئة لعائلة لونية واحدة بتدرجات فقط. `index`/`count` يحدّدان موقع
/// الأداة ضمن ترتيب فئتها لتوزيع التدرّج بالتساوي.
Color _toolShade(Color base, int index, int count) {
  final hsl = HSLColor.fromColor(base);
  final spread = count <= 1 ? 0.0 : (index / (count - 1) - 0.5) * 0.36;
  final lightness = (hsl.lightness + spread).clamp(0.16, 0.82);
  return hsl.withLightness(lightness).toColor();
}

const List<_CategoryDef> _kToolCategories = [
  _CategoryDef(
    title: 'القرآن والتعليم',
    icon: Icons.menu_book_outlined,
    color: Color(0xFF1B6E53),
    darkColor: Color(0xFF64B5A5),
  ),
  _CategoryDef(
    title: 'الحديث والتراث الإسلامي',
    icon: Icons.verified_outlined,
    color: Color(0xFF7A5E2E),
    darkColor: Color(0xFFD4AF67),
  ),
  _CategoryDef(
    title: 'العبادة والشعائر',
    icon: Icons.nights_stay_outlined,
    color: Color(0xFFC5A059),
    darkColor: Color(0xFFE0C89F),
  ),
  _CategoryDef(
    title: 'الصوتيات والتلاوات',
    icon: Icons.headphones_outlined,
    color: Color(0xFF135B4C),
    darkColor: Color(0xFF4DB6AC),
  ),
  _CategoryDef(
    title: 'المجتمع والمتابعة',
    icon: Icons.people_alt_outlined,
    color: Color(0xFF265077),
    darkColor: Color(0xFF64A0C8),
  ),
];

enum _QuickStripMode {
  auto('تلقائي (صف واحد)'),
  favorites('المفضلة فقط'),
  recent('المستخدمة مؤخراً فقط'),
  hidden('إخفاء الشريط السريع');

  const _QuickStripMode(this.label);
  final String label;
}

/// شاشة أدواتي — تصميم القوائم المبوّبة النظيفة مع شريط البحث والوصول السريع الاختياري
class MorePlaceholderScreen extends ConsumerStatefulWidget {
  const MorePlaceholderScreen({super.key});

  @override
  ConsumerState<MorePlaceholderScreen> createState() =>
      _MorePlaceholderScreenState();
}

class _MorePlaceholderScreenState extends ConsumerState<MorePlaceholderScreen> {
  static const _quickStripPrefKey = 'more_quick_strip_mode';

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _QuickStripMode _quickStripMode = _QuickStripMode.auto;

  late Set<String> _openCategories;
  bool _openCategoriesInitialized = false;

  @override
  void initState() {
    super.initState();
    _loadQuickStripMode();
  }

  Future<void> _loadQuickStripMode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_quickStripPrefKey);
    if (!mounted || saved == null) return;
    final match = _QuickStripMode.values.where((m) => m.name == saved);
    if (match.isNotEmpty) {
      setState(() => _quickStripMode = match.first);
    }
  }

  Future<void> _setQuickStripMode(_QuickStripMode mode) async {
    setState(() => _quickStripMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_quickStripPrefKey, mode.name);
  }

  void _initOpenCategoriesIfNeeded() {
    if (_openCategoriesInitialized) return;
    _openCategoriesInitialized = true;
    _openCategories = _kToolCategories.map((c) => c.title).toSet();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _toggleCategory(String title) {
    setState(() {
      if (!_openCategories.remove(title)) {
        _openCategories.add(title);
      }
    });
  }

  /// يسجّل ضغطة الاستخدام ويحفظ الأداة في المستخدمة مؤخراً
  void _handleToolTap(BuildContext context, WidgetRef ref, _ToolItem tool) {
    // فتح نتيجة بحث = تنفيذ البحث فعلاً — نحفظه بالسجل المشترك.
    final query = _searchQuery.trim();
    if (query.isNotEmpty) {
      ref
          .read(searchHistoryProvider(SearchScope.tools).notifier)
          .addQuery(query);
    }
    ref.read(recentlyUsedToolsProvider.notifier).recordUse(tool.id);
    tool.onTap(context, ref);
    ref.read(toolUsagePrefsProvider).recordTap(tool.id).then((_) {
      if (context.mounted) {
        ref.read(toolUsageVersionProvider.notifier).bump();
      }
    });
  }

  /// تنفيذ البحث من زر «بحث» بلوحة المفاتيح — يسجّل الاستعلام مرة واحدة.
  void _submitToolSearch() {
    final query = _searchQuery.trim();
    if (query.isEmpty) return;
    ref.read(searchHistoryProvider(SearchScope.tools).notifier).addQuery(query);
  }

  /// اختيار استعلام من سجل البحث — يعبّئ الحقل ويعرض نتائجه.
  void _applyToolSearch(String query) {
    _searchCtrl.text = query;
    _searchCtrl.selection = TextSelection.collapsed(offset: query.length);
    setState(() => _searchQuery = query);
  }

  List<_ToolItem> _getAllTools() => [
    // 1. القرآن والتعليم — خطة الختمة أولاً، ثم الحفظ والمراجعة، والمفضلة بالأسفل
    _ToolItem(
      id: 'khatma',
      title: 'خطة الختمة',
      nameEn: 'Khatma Plan',
      keywords: const [
        'ختمة',
        'مصحف',
        'تلاوة',
        'قراءة',
        'أجزاء',
        'khatma',
        'quran',
      ],
      icon: Icons.menu_book_rounded, // مصحف مفتوح معبّر للختمة
      category: 'القرآن والتعليم',
      color: _toolShade(_kToolCategories[0].color, 0, 6),
      featured: true,
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const KhatmaScreen())),
    ),
    _ToolItem(
      id: 'hifz_center',
      title: 'الحفظ والمراجعة',
      nameEn: 'Hifz Hub & Plans',
      keywords: const [
        'حفظ',
        'جدول',
        'تسميع',
        'مراجعة',
        'تثبيت',
        'اختبار',
        'كويز',
        'خريطة',
        'إتقان',
        'كلمات ناقصة',
        'hifz',
        'review',
        'quiz',
      ],
      icon: Icons.fact_check_rounded,
      category: 'القرآن والتعليم',
      color: _toolShade(_kToolCategories[0].color, 1, 6),
      featured: true,
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const HifzCenterScreen())),
    ),
    _ToolItem(
      id: 'favorites_folders',
      title: 'المفضلة والمجلدات',
      nameEn: 'Favorites & Folders',
      keywords: const [
        'مفضلة',
        'محفوظات',
        'مجلدات',
        'آيات',
        'سور',
        'أحاديث',
        'درر',
        'تفسير',
        'favorites',
        'bookmarks',
        'folders',
      ],
      icon: Icons.bookmarks_rounded,
      category: 'القرآن والتعليم',
      color: _toolShade(_kToolCategories[0].color, 4, 6),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const FavoritesScreen())),
    ),
    _ToolItem(
      id: 'voice_recitation',
      title: 'التسميع الصوتي الذكي',
      nameEn: 'Offline Voice Recitation',
      keywords: const [
        'تسميع',
        'صوت',
        'ميكروفون',
        'حفظ',
        'مراجعة',
        'ذكاء',
        'بدون نت',
        'recitation',
        'voice',
      ],
      icon: Icons.mic_rounded,
      category: 'القرآن والتعليم',
      color: _toolShade(_kToolCategories[0].color, 2, 6),
      featured: true,
      onTap: (ctx, _) => Navigator.of(ctx).push(
        MaterialPageRoute(builder: (_) => const CleanTasmeeScreen()),
      ),
    ),
    _ToolItem(
      id: 'mutashabihat',
      title: 'متشابهات القرآن الكريم',
      nameEn: 'Quran Mutashabihat',
      keywords: const [
        'متشابهات',
        'تشابه',
        'آيات',
        'مصحف',
        'حفظ',
        'mutashabihat',
      ],
      icon: Icons.compare_arrows_rounded,
      category: 'القرآن والتعليم',
      color: _toolShade(_kToolCategories[0].color, 2, 5),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const MutashabihatScreen())),
    ),
    _ToolItem(
      id: 'tajweed',
      title: 'أحكام ودليل التجويد',
      nameEn: 'Tajweed Rules & Reader',
      keywords: const [
        'تجويد',
        'تلوين',
        'أحكام',
        'ترتيل',
        'مخارج',
        'صفات',
        'غنة',
        'مدود',
        'قلقلة',
        'شرح التجويد',
        'tajweed',
        'reader',
      ],
      icon: Icons.auto_stories_rounded,
      category: 'القرآن والتعليم',
      color: _toolShade(_kToolCategories[0].color, 3, 5),
      featured: true,
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const TajweedScreen())),
    ),
    _ToolItem(
      id: 'story_maker',
      title: 'استوديو البطاقات والخلفيات',
      nameEn: 'Story Studio & Wallpapers',
      keywords: const [
        'ستوري',
        'بطاقات',
        'تصميم',
        'مشاركة',
        'آية',
        'خلفيات',
        'صور',
        'story',
        'maker',
        'wallpapers',
      ],
      icon: Icons.photo_size_select_actual_outlined,
      category: 'القرآن والتعليم',
      color: _toolShade(_kToolCategories[0].color, 4, 5),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(
          builder: (_) => const AyahStoryMakerScreen(openWallpapersTab: true))),
    ),

    // 2. الحديث والتراث الإسلامي
    _ToolItem(
      id: 'hadith_hub',
      title: 'موسوعة وكتب الحديث الشريف',
      nameEn: 'Hadith Library & Search',
      keywords: const [
        'حديث',
        'كتب',
        'بخاري',
        'مسلم',
        'نووي',
        'رياض الصالحين',
        'سنن',
        'أربعين',
        'موسوعة',
        'hadith',
      ],
      icon: Icons.auto_stories_outlined,
      category: 'الحديث والتراث الإسلامي',
      color: _toolShade(_kToolCategories[1].color, 0, 3),
      featured: true,
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const HadithBooksScreen())),
    ),
    _ToolItem(
      id: 'hadith_verification',
      title: 'التحقق من صحة الحديث وتخريجه (الدرر السنية)',
      nameEn: 'Hadith Verification',
      keywords: const [
        'حديث',
        'صحة الحديث',
        'درر سنية',
        'تخريج',
        'سند',
        'dorar',
        'hadith',
        'verification',
      ],
      icon: Icons.verified_outlined,
      category: 'الحديث والتراث الإسلامي',
      color: _toolShade(_kToolCategories[1].color, 1, 3),
      onTap: (ctx, _) => Navigator.of(ctx).push(
        MaterialPageRoute(builder: (_) => const HadithVerificationScreen()),
      ),
    ),
    _ToolItem(
      id: 'daily_hadith',
      title: 'أحاديث مختارة وقبس اليوم',
      nameEn: 'Curated Hadiths (40 Nawawi)',
      keywords: const [
        'أحاديث',
        'مختارة',
        'الأربعون النووية',
        'رياض الصالحين',
        'حديث اليوم',
        'قبس',
        'hadith',
        'daily',
      ],
      icon: Icons.format_quote_rounded,
      category: 'الحديث والتراث الإسلامي',
      color: _toolShade(_kToolCategories[1].color, 2, 3),
      featured: true,
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const DailyHadithScreen())),
    ),

    // 3. العبادة والشعائر
    _ToolItem(
      id: 'qiyam',
      title: 'قيام الليل والوتر',
      nameEn: 'Qiyam Al-Layl & Witr',
      keywords: const [
        'قيام',
        'ليل',
        'وتر',
        'تهجد',
        'ثلث الليل',
        'صلاة',
        'qiyam',
        'witr',
      ],
      icon: Icons.nights_stay_outlined,
      category: 'العبادة والشعائر',
      color: _toolShade(_kToolCategories[2].color, 0, 5),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const QiyamScreen())),
    ),
    _ToolItem(
      id: 'fasting',
      title: 'صيام التطوع',
      nameEn: 'Fasting Assistant',
      keywords: const [
        'صيام',
        'تطوع',
        'إثنين وخميس',
        'أيام البيض',
        'عاشوراء',
        'عرفة',
        'fasting',
      ],
      icon: Icons.dark_mode_outlined,
      category: 'العبادة والشعائر',
      color: _toolShade(_kToolCategories[2].color, 1, 5),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const FastingAssistantScreen())),
    ),
    _ToolItem(
      id: 'qibla',
      title: 'اتجاه القبلة',
      nameEn: 'Qibla Direction',
      keywords: const [
        'قبلة',
        'كعبة',
        'بوصلة',
        'اتجاه',
        'صلاة',
        'qibla',
        'compass',
      ],
      icon: Icons.explore_outlined,
      category: 'العبادة والشعائر',
      color: _toolShade(_kToolCategories[2].color, 2, 5),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const QiblaScreen())),
    ),
    _ToolItem(
      id: 'tasbih',
      title: 'المسبحة',
      nameEn: 'Electronic Tasbih',
      keywords: const [
        'تسبيح',
        'سبحة',
        'مسبحة',
        'استغفار',
        'أذكار',
        'عداد',
        'tasbih',
      ],
      icon: Icons.grain_rounded,
      category: 'العبادة والشعائر',
      color: _toolShade(_kToolCategories[2].color, 3, 5),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const TasbihScreen())),
    ),
    _ToolItem(
      id: 'names_of_allah',
      title: 'أسماء الله الحسنى',
      nameEn: 'Names of Allah',
      keywords: const ['أسماء الله', 'حسنى', 'تدبر', 'معاني', 'names of allah'],
      icon: Icons.auto_awesome_rounded,
      category: 'العبادة والشعائر',
      color: _toolShade(_kToolCategories[2].color, 4, 6),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const NamesOfAllahScreen())),
    ),
    _ToolItem(
      id: 'custom_habits',
      title: 'العادات الإيمانية الشخصية',
      nameEn: 'Spiritual Habits & Streaks',
      keywords: const [
        'عادات',
        'عادة',
        'التزام',
        'سلاسل',
        'تتبع',
        'يومي',
        'habits',
        'custom',
      ],
      icon: Icons.checklist_rounded,
      category: 'العبادة والشعائر',
      color: _toolShade(_kToolCategories[2].color, 5, 7),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const CustomHabitsScreen())),
    ),
    _ToolItem(
      id: 'hijri_calendar',
      title: 'التقويم الهجري والمناسبات',
      nameEn: 'Hijri Calendar & Events',
      keywords: const [
        'هجري',
        'تقويم',
        'تاريخ',
        'تحويل',
        'أيام بيض',
        'رمضان',
        'hijri',
        'calendar',
      ],
      icon: Icons.calendar_month_rounded,
      category: 'العبادة والشعائر',
      color: _toolShade(_kToolCategories[2].color, 6, 7),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const HijriCalendarScreen())),
    ),
    _ToolItem(
      id: 'radio',
      title: 'إذاعة القرآن الكريم (مباشر)',
      nameEn: 'Quran Radio Live',
      keywords: const [
        'إذاعة',
        'بث مباشر',
        'راديو',
        'تلاوات',
        'محطات',
        'radio',
      ],
      icon: Icons.radio_rounded,
      category: 'الصوتيات والتلاوات',
      color: _toolShade(const Color(0xFF00796B), 0, 3),
      onTap: (ctx, _) => Navigator.of(ctx).push(
        MaterialPageRoute(
          builder: (_) => const QuranRadioScreen(isStandalone: true),
        ),
      ),
    ),
    _ToolItem(
      id: 'duroos',
      title: 'الدروس والمحاضرات العلمية',
      nameEn: 'Islamic Lessons & Lectures',
      keywords: const [
        'دروس',
        'محاضرات',
        'علم',
        'علماء',
        'شيوخ',
        'شروح',
        'صوتيات',
        'duroos',
        'lectures',
      ],
      icon: Icons.school_outlined,
      category: 'الصوتيات والتلاوات',
      color: _toolShade(const Color(0xFF00796B), 1, 3),
      onTap: (ctx, _) => Navigator.of(ctx).push(
        MaterialPageRoute(
          builder: (_) => const DuroosScreen(isStandalone: true),
        ),
      ),
    ),
    _ToolItem(
      id: 'audio_downloads',
      title: 'التلاوات والتحميلات',
      nameEn: 'Offline Audio Downloads',
      keywords: const ['تحميل', 'تنزيل', 'صوت', 'قارئ', 'بدون نت', 'offline'],
      icon: Icons.download_for_offline_outlined,
      category: 'الصوتيات والتلاوات',
      color: _toolShade(const Color(0xFF00796B), 2, 3),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const AudioDownloadsScreen())),
    ),

    // 4. المجتمع والمتابعة
    _ToolItem(
      id: 'groups',
      title: 'الصحبة الصالحة (مجموعات التنافس)',
      nameEn: 'Community Groups',
      keywords: const [
        'مجموعات',
        'صحبة',
        'تنافس',
        'تحدي',
        'أصدقاء',
        'groups',
        'community',
      ],
      icon: Icons.people_outline,
      category: 'المجتمع والمتابعة',
      color: _toolShade(_kToolCategories[3].color, 0, 3),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const GroupsHubScreen())),
    ),
    _ToolItem(
      id: 'achievements',
      title: 'الإنجازات والتقرير الأسبوعي',
      nameEn: 'Achievements & Weekly Report',
      keywords: const [
        'إنجازات',
        'أوسمة',
        'شارات',
        'تصنيف',
        'تقرير',
        'أسبوعي',
        'إحصائيات',
        'متابعة',
        'achievements',
        'badges',
        'weekly',
        'report',
      ],
      icon: Icons.emoji_events_outlined,
      category: 'المجتمع والمتابعة',
      color: _toolShade(_kToolCategories[3].color, 1, 3),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const AchievementsScreen())),
    ),
    _ToolItem(
      id: 'notifications',
      title: 'التذكيرات والإشعارات',
      nameEn: 'Reminders & Notifications',
      keywords: const [
        'إشعارات',
        'تنبيهات',
        'تذكيرات',
        'سجل',
        'صندوق',
        'ضبط',
        'أذان',
        'notifications',
        'reminders',
      ],
      icon: Icons.notifications_none_outlined,
      category: 'المجتمع والمتابعة',
      color: _toolShade(_kToolCategories[4].color, 2, 3),
      onTap: (ctx, _) => Navigator.of(
        ctx,
      ).push(MaterialPageRoute(builder: (_) => const RemindersScreen())),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    _initOpenCategoriesIfNeeded();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allTools = _getAllTools();

    final queryTrimmed = _searchQuery.trim();
    final normQuery = normalizeArabicSearch(queryTrimmed.toLowerCase());
    final filteredTools = queryTrimmed.isEmpty
        ? allTools
        : allTools.where((t) {
            if (normalizeArabicSearch(t.title).contains(normQuery)) return true;
            if (t.nameEn.toLowerCase().contains(queryTrimmed.toLowerCase())) {
              return true;
            }
            if (normalizeArabicSearch(t.category).contains(normQuery)) {
              return true;
            }
            for (final kw in t.keywords) {
              if (normalizeArabicSearch(kw).contains(normQuery) ||
                  kw.toLowerCase().contains(queryTrimmed.toLowerCase())) {
                return true;
              }
            }
            return false;
          }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: GradientAppBar(
          title: 'أدواتي',
          centerTitle: true,
          colors: const [AppColors.green, AppColors.greenDeep],
          actions: [
            PopupMenuButton<_QuickStripMode>(
              tooltip: 'تخصيص الوصول السريع',
              icon: const Icon(Icons.tune_rounded),
              onSelected: _setQuickStripMode,
              itemBuilder: (ctx) => [
                for (final mode in _QuickStripMode.values)
                  PopupMenuItem(
                    value: mode,
                    child: Row(
                      children: [
                        Icon(
                          _quickStripMode == mode
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 18,
                          color: _quickStripMode == mode
                              ? themeAccent(ctx)
                              : Theme.of(
                                  ctx,
                                ).colorScheme.onSurface.withValues(alpha: 0.4),
                        ),
                        const SizedBox(width: 8),
                        Text(mode.label, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
              ],
            ),
            const _ProfileAvatarAction(),
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'الإعدادات',
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: IslamicPatternBackground(
          child: ListView(
            padding: EdgeInsets.only(
              top: 2,
              bottom: ref.watch(bottomDockPaddingProvider),
            ),
            children: [
              SoftSearchField(
                controller: _searchCtrl,
                hint: 'ابحث في الأدوات والخدمات...',
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                onChanged: (val) => setState(() => _searchQuery = val),
                onSubmitted: (_) => _submitToolSearch(),
              ),
              if (queryTrimmed.isEmpty)
                SearchHistoryChips(
                  scope: SearchScope.tools,
                  onSelect: _applyToolSearch,
                ),
              if (queryTrimmed.isNotEmpty)
                ..._buildSearchResults(context, filteredTools, isDark)
              else
                ..._buildLibrary(context, allTools, isDark),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSearchResults(
    BuildContext context,
    List<_ToolItem> results,
    bool isDark,
  ) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    if (results.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
          child: Column(
            children: [
              Icon(
                Icons.search_off_rounded,
                size: 52,
                color: onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 14),
              Text(
                'لم نجد أي أداة تطابق "$_searchQuery"',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'جرّب البحث بكلمات أخرى مثل: حديث، حفظ، صلاة، قبلة، ختمة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
                icon: const Icon(Icons.clear_rounded, size: 16),
                label: const Text('مسح البحث'),
              ),
            ],
          ),
        ),
      ];
    }

    final pinnedIds = ref.watch(pinnedToolsProvider);
    return [
      SoftSectionTitle(
        title: 'نتائج البحث',
        count: '${results.length}',
        icon: Icons.search_rounded,
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: _ToolGroupedList(
          tools: results,
          isDark: isDark,
          pinnedIds: pinnedIds,
          onToolTap: (tool) => _handleToolTap(context, ref, tool),
          onToolLongPress: (tool) => _togglePin(context, tool),
        ),
      ),
    ];
  }

  List<Widget> _buildLibrary(
    BuildContext context,
    List<_ToolItem> allTools,
    bool isDark,
  ) {
    final pinnedIds = ref.watch(pinnedToolsProvider);
    final recentIds = ref.watch(recentlyUsedToolsProvider);
    final byId = {for (final t in allTools) t.id: t};
    final favoriteTools = [
      for (final id in pinnedIds)
        if (byId[id] case final tool?) tool,
    ];
    final recentTools = [
      for (final id in recentIds)
        if (byId[id] case final tool?) tool,
    ];
    final mostUsedTools = ref
        .watch(mostUsedToolIdsProvider)
        .maybeWhen(
          data: (ids) => [
            for (final id in ids)
              if (byId[id] case final tool?) tool,
          ],
          orElse: () => const <_ToolItem>[],
        );

    // دمج الأكثر استخداماً والمستخدمة مؤخراً في قسم واحد فقط
    final quickTools = recentTools.isNotEmpty
        ? recentTools.take(5).toList()
        : mostUsedTools.take(4).toList();

    // إتاحة صف وصول سريع واحد اختياري فقط منعاً للازدحام
    Widget? quickStrip;
    switch (_quickStripMode) {
      case _QuickStripMode.hidden:
        quickStrip = null;
      case _QuickStripMode.favorites:
        if (favoriteTools.isNotEmpty) {
          quickStrip = _QuickAccessRow(
            title: 'المفضلة',
            icon: Icons.star_rounded,
            isDark: isDark,
            tools: favoriteTools,
            onToolTap: (t) => _handleToolTap(context, ref, t),
          );
        }
      case _QuickStripMode.recent:
        if (quickTools.isNotEmpty) {
          quickStrip = _QuickAccessRow(
            title: recentTools.isNotEmpty
                ? 'المستخدمة مؤخراً'
                : 'الأكثر استخداماً',
            icon: recentTools.isNotEmpty
                ? Icons.history_rounded
                : Icons.trending_up_rounded,
            isDark: isDark,
            tools: quickTools,
            onToolTap: (t) => _handleToolTap(context, ref, t),
            onClear: recentTools.isNotEmpty
                ? () => ref.read(recentlyUsedToolsProvider.notifier).clear()
                : null,
          );
        }
      case _QuickStripMode.auto:
        if (favoriteTools.isNotEmpty) {
          quickStrip = _QuickAccessRow(
            title: 'المفضلة',
            icon: Icons.star_rounded,
            isDark: isDark,
            tools: favoriteTools,
            onToolTap: (t) => _handleToolTap(context, ref, t),
          );
        } else if (quickTools.isNotEmpty) {
          quickStrip = _QuickAccessRow(
            title: recentTools.isNotEmpty
                ? 'المستخدمة مؤخراً'
                : 'الأكثر استخداماً',
            icon: recentTools.isNotEmpty
                ? Icons.history_rounded
                : Icons.trending_up_rounded,
            isDark: isDark,
            tools: quickTools,
            onToolTap: (t) => _handleToolTap(context, ref, t),
            onClear: recentTools.isNotEmpty
                ? () => ref.read(recentlyUsedToolsProvider.notifier).clear()
                : null,
          );
        }
    }

    return [
      if (quickStrip != null) quickStrip,
      for (final cat in _kToolCategories)
        if (allTools.any((t) => t.category == cat.title))
          _CategorySection(
            sectionKey: switch (_kToolCategories.indexOf(cat)) {
              0 => toolsKhatmaCardKey,
              1 => toolsHadithCardKey,
              4 => toolsGroupsCardKey,
              _ => null,
            },
            category: cat,
            tools: allTools.where((t) => t.category == cat.title).toList(),
            isDark: isDark,
            isOpen: _openCategories.contains(cat.title),
            pinnedIds: pinnedIds,
            onToggle: () => _toggleCategory(cat.title),
            onToolTap: (t) => _handleToolTap(context, ref, t),
            onToolLongPress: (t) => _togglePin(context, t),
          ),
    ];
  }

  /// تثبيت/إلغاء تثبيت أداة مع تأكيد خفيف — نفس السلوك السابق حرفياً
  /// (طويل الضغط) لكن برسالة أنظف، ويظهر قسم "المفضلة" أعلى القائمة.
  void _togglePin(BuildContext context, _ToolItem tool) {
    final wasPinned = ref.read(pinnedToolsProvider).contains(tool.id);
    ref.read(pinnedToolsProvider.notifier).togglePin(tool.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 1),
        content: Text(
          wasPinned
              ? 'تمت إزالة "${tool.title}" من المفضلة'
              : 'تمت إضافة "${tool.title}" إلى المفضلة',
        ),
      ),
    );
  }
}

/// صورة الملف الشخصي داخل الشريط العلوي — بديل بطاقة البروفايل الكبيرة
/// التي كانت تسبق البحث وتدفع كل الأدوات لأسفل الشاشة بلا فائدة يومية.
class _ProfileAvatarAction extends ConsumerWidget {
  const _ProfileAvatarAction();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(userNameVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final hasImage =
        userPrefs.userAvatar.isNotEmpty &&
        File(userPrefs.userAvatar).existsSync();

    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 2),
      child: Tooltip(
        message: 'الملف الشخصي والإحصائيات',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const ProfileStatsScreen())),
          child: CircleAvatar(
            radius: 15,
            backgroundColor: Colors.white.withValues(alpha: 0.16),
            backgroundImage: hasImage
                ? FileImage(File(userPrefs.userAvatar))
                : null,
            child: hasImage
                ? null
                : const Icon(
                    Icons.person_rounded,
                    color: AppColors.goldSoft,
                    size: 18,
                  ),
          ),
        ),
      ),
    );
  }
}

/// شريط وصول سريع (المفضلة/المستخدمة مؤخراً) بشرائح صغيرة — بديل بطاقات
/// الأيقونات المربعة التي كانت تكرّر نفس الأدوات الموجودة بالأسفل.
class _QuickAccessRow extends StatelessWidget {
  const _QuickAccessRow({
    required this.title,
    required this.icon,
    required this.isDark,
    required this.tools,
    required this.onToolTap,
    this.onClear,
  });

  final String title;
  final IconData icon;
  final bool isDark;
  final List<_ToolItem> tools;
  final void Function(_ToolItem) onToolTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: onSurface.withValues(alpha: 0.55)),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: onSurface.withValues(alpha: 0.82),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '${tools.length}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: themeAccent(context).withValues(alpha: 0.8),
                ),
              ),
              const Spacer(),
              if (onClear != null)
                TextButton(
                  onPressed: onClear,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(36, 24),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'مسح',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tool in tools)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 7),
                    child: _QuickChip(
                      tool: tool,
                      isDark: isDark,
                      onTap: () => onToolTap(tool),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.tool,
    required this.isDark,
    required this.onTap,
  });

  final _ToolItem tool;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final tint = isDark
        ? tool.color.withValues(alpha: 0.22)
        : tool.color.withValues(alpha: 0.1);

    return Material(
      color: SoftUi.surface(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: SoftUi.hairline(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(tool.icon, size: 14, color: tool.color),
              ),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  tool.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: onSurface.withValues(alpha: 0.82),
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

/// قسم فئة قابل للطي: ترويسة أنيقة + قائمة مجمّعة داخل حاوية واحدة بدون هدر مساحات.
class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.category,
    required this.tools,
    required this.isDark,
    required this.isOpen,
    required this.pinnedIds,
    required this.onToggle,
    required this.onToolTap,
    required this.onToolLongPress,
    this.sectionKey,
  });

  final _CategoryDef category;
  final List<_ToolItem> tools;
  final bool isDark;
  final bool isOpen;
  final List<String> pinnedIds;
  final VoidCallback onToggle;
  final void Function(_ToolItem) onToolTap;
  final void Function(_ToolItem) onToolLongPress;
  final Key? sectionKey;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final catColor = isDark ? category.darkColor : category.color;

    return Padding(
      key: sectionKey,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: catColor.withValues(alpha: isDark ? 0.2 : 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: catColor.withValues(alpha: isDark ? 0.35 : 0.25),
                        width: 0.8,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(category.icon, size: 15, color: catColor),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    category.title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${tools.length}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: onSurface.withValues(alpha: 0.35),
                    ),
                  ),
                  const Spacer(),
                  AnimatedRotation(
                    duration: const Duration(milliseconds: 200),
                    turns: isOpen ? 0 : 0.25,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 19,
                      color: onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            child: isOpen
                ? Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 2),
                    child: _ToolGroupedList(
                      tools: tools,
                      isDark: isDark,
                      pinnedIds: pinnedIds,
                      onToolTap: onToolTap,
                      onToolLongPress: onToolLongPress,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// شبكة الأدوات المجمّعة بنمط البطاقات المتقابلة (كل أداتين متقابلتين في صف)
class _ToolGroupedList extends StatelessWidget {
  const _ToolGroupedList({
    required this.tools,
    required this.isDark,
    required this.pinnedIds,
    required this.onToolTap,
    required this.onToolLongPress,
  });

  final List<_ToolItem> tools;
  final bool isDark;
  final List<String> pinnedIds;
  final void Function(_ToolItem) onToolTap;
  final void Function(_ToolItem) onToolLongPress;

  @override
  Widget build(BuildContext context) {
    final cardExtent = MediaQuery.textScalerOf(context)
        .scale(74)
        .clamp(74.0, 98.0);
    final hasOddLast = tools.length.isOdd && tools.length > 1;
    final gridCount = hasOddLast ? tools.length - 1 : tools.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: gridCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            mainAxisExtent: cardExtent,
          ),
          itemBuilder: (context, index) {
            final tool = tools[index];
            return _ToolGridCard(
              tool: tool,
              isDark: isDark,
              isPinned: pinnedIds.contains(tool.id),
              onTap: () => onToolTap(tool),
              onLongPress: () => onToolLongPress(tool),
            );
          },
        ),
        if (hasOddLast) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: cardExtent,
            width: double.infinity,
            child: _ToolGridCard(
              tool: tools.last,
              isDark: isDark,
              isPinned: pinnedIds.contains(tools.last.id),
              onTap: () => onToolTap(tools.last),
              onLongPress: () => onToolLongPress(tools.last),
            ),
          ),
        ],
      ],
    );
  }
}

/// بطاقة أداة أنيقة ومضغوطة ضمن شبكة من عمودين متقابلين
class _ToolGridCard extends StatelessWidget {
  const _ToolGridCard({
    required this.tool,
    required this.isDark,
    required this.isPinned,
    required this.onTap,
    required this.onLongPress,
  });

  final _ToolItem tool;
  final bool isDark;
  final bool isPinned;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final surface = SoftUi.surface(context);
    final hairline = SoftUi.hairline(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final iconColor = isDark
        ? Color.lerp(tool.color, Colors.white, 0.35)!
        : tool.color;

    return Material(
      color: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: iconColor.withValues(alpha: 0.18),
                    width: 0.8,
                  ),
                ),
                child: Icon(tool.icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tool.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: onSurface.withValues(alpha: 0.9),
                  ),
                ),
              ),
              if (isPinned) ...[
                const SizedBox(width: 4),
                const Icon(
                  Icons.star_rounded,
                  size: 14,
                  color: AppColors.goldDeep,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

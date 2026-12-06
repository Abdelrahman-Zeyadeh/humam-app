import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/user_prefs.dart';
import '../../core/data/user/user_repository.dart' show UserCategories;
import '../../core/navigation/bottom_dock_padding_provider.dart';
import '../../core/text/arabic_normalizer.dart' show normalizeArabicSearch;
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/search_highlight_text.dart';
import '../onboarding/onboarding_target_keys.dart';
import 'azkar_full_repository.dart';
import 'azkar_library_category_screen.dart';
import 'azkar_repository.dart' show AzkarPeriod;
import 'azkar_screen.dart';
import 'custom_azkar_screen.dart';
import '../habits/custom_habits_screen.dart';
import 'tasbih_screen.dart';

Color _strong(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? AppColors.inkOnDark
    : const Color(0xFF135B4C);
Color _soft(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? AppColors.inkSoftOnDark
    : const Color(0xFF8C6D3F);

const _kAzkarUsageCountsKey = 'azkar_usage_counts_v1';

/// معرّف وهمي لأذكار الصباح والمساء لتتبع استخدامهما مع باقي أقسام حصن المسلم
const int kMorningCategoryId = -101;
const int kEveningCategoryId = -102;
const int kSleepCategoryId = 28;

/// مزوّد لتتبع وتحديث عداد استخدام الأذكار
class AzkarUsageNotifier extends Notifier<Map<int, int>> {
  @override
  Map<int, int> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(_kAzkarUsageCountsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(int.parse(k), v as int));
    } catch (_) {
      return const {};
    }
  }

  Future<void> recordUsage(int categoryId) async {
    final currentCount = state[categoryId] ?? 0;
    final updated = Map<int, int>.from(state)..[categoryId] = currentCount + 1;
    state = updated;
    final prefs = ref.read(sharedPreferencesProvider);
    final encoded = jsonEncode(
      updated.map((k, v) => MapEntry(k.toString(), v)),
    );
    await prefs.setString(_kAzkarUsageCountsKey, encoded);
  }
}

final azkarUsageProvider = NotifierProvider<AzkarUsageNotifier, Map<int, int>>(
  AzkarUsageNotifier.new,
);

/// عنصر يمثل قسماً أو خيار ذكر ضمن القائمة الموحدة
class _AzkarListItem {
  const _AzkarListItem({
    required this.id,
    required this.title,
    required this.icon,
    this.category,
    this.period,
    this.isSpecial = false,
  });

  final int id;
  final String title;
  final IconData icon;
  final AzkarLibraryCategory? category;
  final AzkarPeriod? period;
  final bool isSpecial;
}

/// الصفحة الأساسية لتبويب "الأذكار": بحث + شريط الأكثر استخداماً ديناميكي + مكتبة
/// الأذكار مع وضع (الصباح، المساء، النوم) كأول ٣ عناصر بالقائمة.
class AzkarLibraryScreen extends ConsumerStatefulWidget {
  const AzkarLibraryScreen({super.key});

  @override
  ConsumerState<AzkarLibraryScreen> createState() => _AzkarLibraryScreenState();
}

class _AzkarLibraryScreenState extends ConsumerState<AzkarLibraryScreen> {
  static const String _kCustomAzkarKey = CustomAzkarScreen.storageKey;
  String _query = '';
  bool _favoritesOnly = false;
  int _customAzkarCount = 0;
  final Set<String> _expandedGroups = {'daily'};

  @override
  void initState() {
    super.initState();
    _loadCustomAzkarCount();
  }

  Future<void> _loadCustomAzkarCount() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kCustomAzkarKey);
    if (raw == null || raw.isEmpty) {
      if (mounted && _customAzkarCount != 0) {
        setState(() => _customAzkarCount = 0);
      }
      return;
    }
    try {
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      final count = list
          .where((e) => ((e['text'] as String?) ?? '').trim().isNotEmpty)
          .length;
      if (mounted) setState(() => _customAzkarCount = count);
    } catch (_) {}
  }

  Future<void> _openCustomAzkarScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CustomAzkarScreen()),
    );
    await _loadCustomAzkarCount();
  }

  String _groupKeyForItem(_AzkarListItem item) {
    if (item.isSpecial) return 'daily';
    final t = normalizeArabicSearch(item.title);
    if (t.contains('استيقاظ') ||
        t.contains('نوم') ||
        t.contains('رويا') ||
        t.contains('حلم') ||
        t.contains('تقلب') ||
        t.contains('فزع') ||
        t.contains('لبس') ||
        t.contains('ثوب')) {
      return 'daily';
    }
    if (t.contains('وضوء') ||
        t.contains('اذان') ||
        t.contains('مسجد') ||
        t.contains('صلا') ||
        t.contains('ركوع') ||
        t.contains('سجود') ||
        t.contains('تشهد') ||
        t.contains('وتر') ||
        t.contains('استخاره') ||
        t.contains('قنوت') ||
        t.contains('حج') ||
        t.contains('عمره') ||
        t.contains('جناز') ||
        t.contains('ميت') ||
        t.contains('تعزيه') ||
        t.contains('صيام') ||
        t.contains('عيد') ||
        t.contains('هلال') ||
        t.contains('مطر') ||
        t.contains('رعد') ||
        t.contains('ريح')) {
      return 'worship';
    }
    if (t.contains('منزل') ||
        t.contains('خلاء') ||
        t.contains('طعام') ||
        t.contains('شراب') ||
        t.contains('افطار') ||
        t.contains('ضيف') ||
        t.contains('سفر') ||
        t.contains('ركوب') ||
        t.contains('قريه') ||
        t.contains('سوق') ||
        t.contains('عطاس') ||
        t.contains('نكاح') ||
        t.contains('مولود') ||
        t.contains('متزوج')) {
      return 'home_travel';
    }
    return 'general';
  }

  bool _matches(String haystack, String needle) =>
      normalizeArabicSearch(haystack).contains(normalizeArabicSearch(needle));

  /// أول ذكر داخل القسم يطابق البحث — يُعرض كمقتطف تحت العنوان مع تمييز
  /// الكلمة، بدل الاكتفاء بإظهار القسم كأنه نتيجة بلا سياق.
  String? _matchingSnippet(AzkarLibraryCategory? category) {
    if (_query.isEmpty || category == null) return null;
    for (final item in category.items) {
      if (_matches(item.text, _query)) return item.text;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(azkarLibraryProvider);
    ref.watch(azkarFavoriteVersionProvider);
    final userPrefs = ref.watch(userPrefsProvider);
    final usageMap = ref.watch(azkarUsageProvider);

    return Scaffold(
      body: Column(
        children: [
          // هيدر بتدرّج كحلي مع حقل البحث مدمَجاً بداخله
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(24),
            ),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.of(context).padding.top + 14,
                16,
                16,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF135B4C), Color(0xFF0D3B31)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text(
                        'الأذكار',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      Tooltip(
                        message: 'أذكاري الخاصة',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(17),
                          onTap: _openCustomAzkarScreen,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.bookmark_add_outlined,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'عاداتي الإيمانية',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(17),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const CustomHabitsScreen(),
                            ),
                          ),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.checklist_rtl_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        key: azkarTasbihButtonKey,
                        borderRadius: BorderRadius.circular(17),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const TasbihScreen(),
                          ),
                        ),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.fingerprint,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن قسم أو بنص الذكر نفسه…',
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 12,
                      ),
                      prefixIcon: Icon(
                        Icons.search,
                        color: Colors.white.withValues(alpha: 0.7),
                        size: 20,
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Colors.white),
                      ),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ],
              ),
            ),
          ),

          // قسم "الأكثر استخداماً" ديناميكي مع تصغير الحجم
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                'الأكثر استخداماً',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _soft(context),
                ),
              ),
            ),
          ),
          SizedBox(
            key: azkarQuickCardsKey,
            height: 40,
            child: categoriesAsync.maybeWhen(
              data: (categories) {
                AzkarLibraryCategory? sleepCategory;
                for (final c in categories) {
                  if (c.id == kSleepCategoryId) {
                    sleepCategory = c;
                    break;
                  }
                }

                // بناء قائمة الأكثر استخداماً من العناصر التي استخدمها المستخدم فعلاً
                final usedItems = <Widget>[];

                // ترتيب العناصر المستخدمة حسب عدد مرات الاستخدام تنازلياً
                final sortedUsage =
                    usageMap.entries.where((e) => e.value > 0).toList()
                      ..sort((a, b) => b.value.compareTo(a.value));

                for (final entry in sortedUsage) {
                  final catId = entry.key;
                  if (catId == kMorningCategoryId) {
                    usedItems.add(
                      _QuickChip(
                        label: 'أذكار الصباح',
                        icon: Icons.wb_sunny_outlined,
                        doneToday: userPrefs.completedTodayFor(
                          UserCategories.morningAzkar,
                        ),
                        onTap: () {
                          ref
                              .read(azkarUsageProvider.notifier)
                              .recordUsage(kMorningCategoryId);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const AzkarScreen(
                                period: AzkarPeriod.morning,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  } else if (catId == kEveningCategoryId) {
                    usedItems.add(
                      _QuickChip(
                        label: 'أذكار المساء',
                        icon: Icons.nights_stay_outlined,
                        doneToday: userPrefs.completedTodayFor(
                          UserCategories.eveningAzkar,
                        ),
                        onTap: () {
                          ref
                              .read(azkarUsageProvider.notifier)
                              .recordUsage(kEveningCategoryId);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const AzkarScreen(
                                period: AzkarPeriod.evening,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  } else if (catId == kSleepCategoryId &&
                      sleepCategory != null) {
                    usedItems.add(
                      _QuickChip(
                        label: 'أذكار النوم',
                        icon: Icons.bedtime_outlined,
                        onTap: () {
                          ref
                              .read(azkarUsageProvider.notifier)
                              .recordUsage(kSleepCategoryId);
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AzkarLibraryCategoryScreen(
                                category: sleepCategory!,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  } else {
                    final matchedCat = categories
                        .where((c) => c.id == catId)
                        .firstOrNull;
                    if (matchedCat != null) {
                      usedItems.add(
                        _QuickChip(
                          label: matchedCat.title,
                          icon: Icons.auto_stories_outlined,
                          onTap: () {
                            ref
                                .read(azkarUsageProvider.notifier)
                                .recordUsage(matchedCat.id);
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => AzkarLibraryCategoryScreen(
                                  category: matchedCat,
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    }
                  }
                }

                // عناصر سريعة مكملة: أذكاري الخاصة والمسبحة وزر تصفية المفضلة
                final utilityItems = [
                  _QuickChip(
                    label: _customAzkarCount > 0
                        ? 'أذكاري (${toArabicDigits(_customAzkarCount)})'
                        : 'أذكاري الخاصة',
                    icon: Icons.bookmark_add_outlined,
                    onTap: _openCustomAzkarScreen,
                  ),
                  _QuickChip(
                    label: 'المسبحة',
                    icon: Icons.fingerprint,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const TasbihScreen()),
                    ),
                  ),
                  _QuickChip(
                    label: 'المفضّلة',
                    icon: _favoritesOnly
                        ? Icons.favorite
                        : Icons.favorite_border,
                    selected: _favoritesOnly,
                    onTap: () =>
                        setState(() => _favoritesOnly = !_favoritesOnly),
                  ),
                ];

                final allChips = [...usedItems, ...utilityItems];

                return ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: allChips.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => allChips[i],
                );
              },
              orElse: () => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                _favoritesOnly ? 'المفضّلة' : 'كل التصنيفات (حصن المسلم)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _soft(context),
                ),
              ),
            ),
          ),
          Expanded(
            child: categoriesAsync.when(
              loading: () => const LoadingState(label: 'جارٍ تحميل الأذكار…'),
              error: (e, _) => ErrorState(
                title: 'تعذّر تحميل مكتبة الأذكار',
                subtitle: 'تأكد من توفر بيانات الأذكار ثم أعد المحاولة.',
                onRetry: () => ref.invalidate(azkarLibraryProvider),
              ),
              data: (categories) {
                // العثور على أذكار النوم من الفئات
                AzkarLibraryCategory? sleepCat;
                for (final c in categories) {
                  if (c.id == kSleepCategoryId) {
                    sleepCat = c;
                    break;
                  }
                }

                // تجهيز قائمة موحدة تبدأ بالصباح والمساء والنوم
                final combinedList = <_AzkarListItem>[
                  // 1. أذكار الصباح
                  const _AzkarListItem(
                    id: kMorningCategoryId,
                    title: 'أذكار الصباح',
                    icon: Icons.wb_sunny_outlined,
                    period: AzkarPeriod.morning,
                    isSpecial: true,
                  ),
                  // 2. أذكار المساء
                  const _AzkarListItem(
                    id: kEveningCategoryId,
                    title: 'أذكار المساء',
                    icon: Icons.nights_stay_outlined,
                    period: AzkarPeriod.evening,
                    isSpecial: true,
                  ),
                  // 3. أذكار النوم
                  _AzkarListItem(
                    id: kSleepCategoryId,
                    title: 'أذكار النوم',
                    icon: Icons.bedtime_outlined,
                    category: sleepCat,
                    isSpecial: true,
                  ),
                  // باقي تصنيفات حصن المسلم (مع استبعاد النوم من التكرار)
                  for (final cat in categories)
                    if (cat.id != kSleepCategoryId)
                      _AzkarListItem(
                        id: cat.id,
                        title: cat.title,
                        icon: Icons.auto_stories_outlined,
                        category: cat,
                      ),
                ];

                // تطبيق فلتر البحث
                var filtered = _query.isEmpty
                    ? combinedList
                    : combinedList.where((item) {
                        if (_matches(item.title, _query)) return true;
                        if (item.category != null) {
                          return item.category!.items.any(
                            (sub) => _matches(sub.text, _query),
                          );
                        }
                        return false;
                      }).toList();

                // تطبيق فلتر المفضلة
                if (_favoritesOnly) {
                  filtered = filtered.where((item) {
                    if (item.id == kMorningCategoryId ||
                        item.id == kEveningCategoryId) {
                      return userPrefs.isAzkarFavorite(item.id);
                    }
                    return userPrefs.isAzkarFavorite(item.id);
                  }).toList();
                }

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      _favoritesOnly
                          ? 'لا أقسام مفضَّلة بعد — اضغط القلب على أي قسم لإضافته'
                          : 'لا نتائج',
                      style: TextStyle(color: _soft(context)),
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                if (_query.isNotEmpty || _favoritesOnly || filtered.length <= 8) {
                  return ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      ref.watch(bottomDockPaddingProvider),
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) =>
                        _buildCategoryCard(context, userPrefs, filtered[i]),
                  );
                }

                // تقسيم المكتبة إلى ٤ أقسام مرتبة وقابلة للطي لتخفيف الطول
                final groups = <({
                  String key,
                  String title,
                  IconData icon,
                  List<_AzkarListItem> items,
                })>[
                  (
                    key: 'daily',
                    title: 'أذكار اليوم والليلة',
                    icon: Icons.wb_sunny_outlined,
                    items: [],
                  ),
                  (
                    key: 'worship',
                    title: 'العبادات والصلاة والمسجد',
                    icon: Icons.mosque_outlined,
                    items: [],
                  ),
                  (
                    key: 'home_travel',
                    title: 'البيت والسفر والطعام والأهل',
                    icon: Icons.home_outlined,
                    items: [],
                  ),
                  (
                    key: 'general',
                    title: 'الأدعية الجامعة والرقية والمناسبات',
                    icon: Icons.menu_book_outlined,
                    items: [],
                  ),
                ];
                final groupMap = {for (final g in groups) g.key: g.items};
                for (final item in filtered) {
                  groupMap[_groupKeyForItem(item)]?.add(item);
                }
                final nonEmptyGroups =
                    groups.where((g) => g.items.isNotEmpty).toList();

                return ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    4,
                    16,
                    ref.watch(bottomDockPaddingProvider),
                  ),
                  itemCount: nonEmptyGroups.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, gIdx) {
                    final grp = nonEmptyGroups[gIdx];
                    final isOpen = _expandedGroups.contains(grp.key);
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppCard(
                          onTap: () {
                            setState(() {
                              if (isOpen) {
                                _expandedGroups.remove(grp.key);
                              } else {
                                _expandedGroups.add(grp.key);
                              }
                            });
                          },
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: AppColors.goldDeep.withValues(
                                    alpha: isDark ? 0.2 : 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  grp.icon,
                                  size: 18,
                                  color: isDark
                                      ? AppColors.goldOnDark
                                      : const Color(0xFF135B4C),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  grp.title,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: _strong(context),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.goldDeep.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${toArabicDigits(grp.items.length)} قسم',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _soft(context),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                isOpen
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: _soft(context),
                              ),
                            ],
                          ),
                        ),
                        if (isOpen) ...[
                          const SizedBox(height: 8),
                          for (var i = 0; i < grp.items.length; i++) ...[
                            if (i > 0) const SizedBox(height: 6),
                            _buildCategoryCard(
                              context,
                              userPrefs,
                              grp.items[i],
                            ),
                          ],
                        ],
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryCard(
    BuildContext context,
    UserPrefs userPrefs,
    _AzkarListItem item,
  ) {
    final isFav = userPrefs.isAzkarFavorite(item.id);
    final snippet = _matchingSnippet(item.category);

    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      onTap: () {
        ref.read(azkarUsageProvider.notifier).recordUsage(item.id);

        if (item.period != null) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AzkarScreen(period: item.period!),
            ),
          );
        } else if (item.category != null) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => AzkarLibraryCategoryScreen(
                category: item.category!,
              ),
            ),
          );
        }
      },
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  if (item.isSpecial) ...[
                    Icon(
                      item.icon,
                      size: 16,
                      color: const Color(0xFFC5A059),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_query.isEmpty)
                          Text(
                            item.title,
                            textAlign: TextAlign.right,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              color: _strong(context),
                              fontWeight: item.isSpecial
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          )
                        else
                          SearchHighlightText(
                            text: item.title,
                            query: _query,
                            maxLines: 1,
                            textAlign: TextAlign.right,
                            highlightColor: const Color(0xFFC5A059),
                            style: TextStyle(
                              color: _strong(context),
                              fontWeight: item.isSpecial
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              fontSize: 14.5,
                              height: 1.4,
                            ),
                          ),
                        if (snippet != null) ...[
                          const SizedBox(height: 5),
                          SearchHighlightText(
                            text: snippet,
                            query: _query,
                            maxLines: 2,
                            textAlign: TextAlign.right,
                            highlightColor: const Color(0xFFC5A059),
                            style: TextStyle(
                              color: _soft(context),
                              fontSize: 11.5,
                              height: 1.6,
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
          const Icon(Icons.chevron_left),
          IconButton(
            icon: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              color: isFav ? themeAccent(context) : _soft(context),
            ),
            tooltip: isFav ? 'إزالة من المفضّلة' : 'إضافة للمفضّلة',
            onPressed: () async {
              await userPrefs.toggleAzkarFavorite(item.id);
              ref.read(azkarFavoriteVersionProvider.notifier).bump();
            },
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
    this.doneToday,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;
  final bool? doneToday;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: selected
          ? const Color(0xFFC5A059)
          : (isDark ? const Color(0xFF1E2632) : const Color(0xFF135B4C)),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: selected ? Colors.white : const Color(0xFFD4AF67),
                size: 14,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              ),
              if (doneToday == true) ...[
                const SizedBox(width: 5),
                const Icon(Icons.check_circle, size: 13, color: AppColors.teal),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

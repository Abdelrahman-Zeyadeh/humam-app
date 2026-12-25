import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/names_of_allah/names_of_allah_data.dart';
import '../../core/data/names_of_allah/names_of_allah_model.dart';
import '../../core/text/arabic_normalizer.dart';
import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../../core/theme/soft_ui.dart';
import '../shared/native_template_share_sheet.dart';
import 'name_detail_sheet.dart';

/// شاشة موسوعة أسماء الله الحسنى والتدبر بنظام v2 الأندلسي الهادئ:
/// - بطاقة اسم اليوم للتدبر بخط المصحف الشريف.
/// - بحث ميسّر يتجاوز التشكيل، وتصنيفات ناعمة.
/// - متابعة إحصاء وحفظ الأسماء الحسنى.
class NamesOfAllahScreen extends ConsumerStatefulWidget {
  const NamesOfAllahScreen({super.key});

  @override
  ConsumerState<NamesOfAllahScreen> createState() => _NamesOfAllahScreenState();
}

class _NamesOfAllahScreenState extends ConsumerState<NamesOfAllahScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCategory = 'الكل';
  String _searchQuery = '';
  Set<int> _memorizedIds = <int>{};
  bool _showOnlyMemorized = false;

  @override
  void initState() {
    super.initState();
    _loadMemorized();
  }

  Future<void> _loadMemorized() async {
    final sp = await SharedPreferences.getInstance();
    final list = sp.getStringList('names_of_allah_memorized_ids') ?? [];
    if (mounted) {
      setState(() {
        _memorizedIds = list
            .map((e) => int.tryParse(e) ?? 0)
            .where((e) => e > 0)
            .toSet();
      });
    }
  }

  Future<void> _toggleMemorized(int id) async {
    HapticFeedback.lightImpact();
    setState(() {
      if (_memorizedIds.contains(id)) {
        _memorizedIds.remove(id);
      } else {
        _memorizedIds.add(id);
      }
    });
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(
      'names_of_allah_memorized_ids',
      _memorizedIds.map((e) => e.toString()).toList(),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<NameOfAllah> _getFilteredList() {
    var list = NamesOfAllahData.items;

    if (_showOnlyMemorized) {
      list = list.where((n) => _memorizedIds.contains(n.id)).toList();
    }

    if (_selectedCategory != 'الكل') {
      list = list.where((n) => n.category == _selectedCategory).toList();
    }

    final normQuery = normalizeArabicSearch(_searchQuery);
    if (normQuery.isNotEmpty) {
      list = list.where((n) {
        return normalizeArabicSearch(n.name).contains(normQuery) ||
            normalizeArabicSearch(n.meaning).contains(normQuery) ||
            normalizeArabicSearch(n.tadabbur).contains(normQuery);
      }).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final todayName = NamesOfAllahData.nameOfTheDay();
    final names = _getFilteredList();
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final aspectRatio = (1.06 / textScale.clamp(1.0, 1.45)).clamp(0.72, 1.06);

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'أسماء الله الحسنى والتدبر',
        centerTitle: true,
        colors: [AppColors.green, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            // 1. بطاقة اسم اليوم للتدبر
            _FeaturedNameCard(
              name: todayName,
              onTap: () => NameDetailSheet.show(context, todayName),
            ),
            const SizedBox(height: 12),

            // 2. بطاقة إحصاء وحفظ الأسماء الحسنى
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              borderColor: accent.withValues(alpha: isDark ? 0.3 : 0.25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.stars_rounded, color: goldColor, size: 19),
                            const SizedBox(width: 6),
                            const Flexible(
                              child: Text(
                                'إحصاء وحفظ الأسماء الحسنى',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${toArabicDigits(_memorizedIds.length)} من ٩٩',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (_memorizedIds.length / 99).clamp(0.0, 1.0),
                      backgroundColor: isDark ? AppColors.lineDark : AppColors.line,
                      valueColor: AlwaysStoppedAnimation(goldColor),
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        'تعلّم وتدبّر معاني الأسماء الحسنى',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: goldColor,
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(
                          () => _showOnlyMemorized = !_showOnlyMemorized,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            _showOnlyMemorized
                                ? 'عرض كافة الأسماء'
                                : 'المحفوظة فقط (${toArabicDigits(_memorizedIds.length)})',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 3. شريط البحث
            SoftSearchField(
              controller: _searchCtrl,
              hint: 'ابحث في أسماء الله الحسنى أو معانيها...',
              margin: EdgeInsets.zero,
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
            const SizedBox(height: 12),

            // 4. تصنيفات الأسماء
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final cat in NamesOfAllahData.categories)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _selectedCategory = cat),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedCategory == cat
                                ? AppColors.green
                                : AppCard.surface(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _selectedCategory == cat
                                  ? AppColors.green
                                  : AppCard.border(context),
                            ),
                          ),
                          child: Text(
                            cat,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: _selectedCategory == cat
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: _selectedCategory == cat
                                  ? Colors.white
                                  : onSurface.withValues(alpha: 0.78),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 5. رأس الشبكة والآية الكريمة
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'الأسماء الحسنى (${toArabicDigits(names.length)})',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: onSurface,
                  ),
                ),
                Text(
                  '﴿ وَلِلَّهِ الْأَسْمَاءُ الْحُسْنَىٰ فَادْعُوهُ بِهَا ﴾',
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: goldColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 6. شبكة بطاقات الأسماء أو حالة الفراغ
            if (names.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.search_off_rounded,
                        size: 48,
                        color: onSurface.withValues(alpha: 0.35),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'لا توجد أسماء حسنى مطابقة لبحثك',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('إعادة ضبط البحث'),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {
                            _searchQuery = '';
                            _selectedCategory = 'الكل';
                            _showOnlyMemorized = false;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: aspectRatio,
                ),
                itemCount: names.length,
                itemBuilder: (context, index) {
                  final name = names[index];
                  return _NameGridCard(
                    name: name,
                    isMemorized: _memorizedIds.contains(name.id),
                    onToggleMemorized: () => _toggleMemorized(name.id),
                    onTap: () => NameDetailSheet.show(context, name),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _FeaturedNameCard extends StatelessWidget {
  const _FeaturedNameCard({required this.name, required this.onTap});

  final NameOfAllah name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const goldColor = AppColors.goldOnDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: isDark
                  ? const [Color(0xFF132E27), AppColors.bgDark]
                  : const [AppColors.green, AppColors.greenDeep],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: goldColor.withValues(alpha: 0.42),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.14),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: goldColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: goldColor.withValues(alpha: 0.4),
                        width: 0.8,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 13,
                          color: goldColor,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'اسم اليوم للتدبر',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: goldColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ),
                  const SizedBox(width: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(
                          Icons.image_outlined,
                          size: 16,
                          color: goldColor,
                        ),
                        tooltip: 'مشاركة البطاقة كصورة',
                        onPressed: () =>
                            NativeTemplateShareSheet.showNameOfAllah(
                          context,
                          name: name,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'تدبر الاسم',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: goldColor,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    name.name,
                    style: const TextStyle(
                      fontFamily: 'AmiriQuran',
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: const Border(
                          right: BorderSide(color: goldColor, width: 2.5),
                        ),
                      ),
                      child: Text(
                        name.meaning,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.45,
                          color: Color(0xFFF1F6F4),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NameGridCard extends StatelessWidget {
  const _NameGridCard({
    required this.name,
    required this.onTap,
    this.isMemorized = false,
    this.onToggleMemorized,
  });

  final NameOfAllah name;
  final VoidCallback onTap;
  final bool isMemorized;
  final VoidCallback? onToggleMemorized;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final goldColor = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    final accent = isDark ? AppColors.greenOnDark : AppColors.green;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      borderColor: isMemorized
          ? accent.withValues(alpha: 0.65)
          : AppCard.border(context),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isMemorized
                      ? accent.withValues(alpha: 0.14)
                      : goldColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  toArabicDigits(name.id),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isMemorized ? accent : goldColor,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: InkWell(
                  onTap: onToggleMemorized,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isMemorized
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 13,
                          color: isMemorized
                              ? accent
                              : onSurface.withValues(alpha: 0.35),
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            isMemorized ? 'أحصيتها' : name.category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: isMemorized
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isMemorized
                                  ? accent
                                  : onSurface.withValues(alpha: 0.52),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  name.name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: isMemorized
                        ? accent
                        : (isDark ? AppColors.inkOnDark : AppColors.green),
                  ),
                ),
              ),
            ),
          ),
          Text(
            name.meaning,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: onSurface.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

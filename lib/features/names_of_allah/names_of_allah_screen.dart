import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/names_of_allah/names_of_allah_data.dart';
import '../../core/data/names_of_allah/names_of_allah_model.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'name_detail_sheet.dart';

/// شاشة موسوعة أسماء الله الحسنى والتدبر:
/// - بطاقة اسم اليوم للتدبر بخط المصحف الشريف.
/// - بحث رشيق وتصنيفات تفاعلية ناعمة.
/// - متابعة إحصاء وحفظ أسماء الله الحسنى.
/// - شبكة أسماء بإطارات إسلامية مذهبة دقيقة وتدرجات مريحة للعين.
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
        _memorizedIds = list.map((e) => int.tryParse(e) ?? 0).where((e) => e > 0).toSet();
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
    List<NameOfAllah> list = NamesOfAllahData.items;

    if (_showOnlyMemorized) {
      list = list.where((n) => _memorizedIds.contains(n.id)).toList();
    }

    if (_selectedCategory != 'الكل') {
      list = list.where((n) => n.category == _selectedCategory).toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      list = NamesOfAllahData.search(_searchQuery);
      if (_showOnlyMemorized) {
        list = list.where((n) => _memorizedIds.contains(n.id)).toList();
      }
      if (_selectedCategory != 'الكل') {
        list = list.where((n) => n.category == _selectedCategory).toList();
      }
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;
    final todayName = NamesOfAllahData.nameOfTheDay();
    final names = _getFilteredList();

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'أسماء الله الحسنى والتدبر',
        centerTitle: true,
        colors: [AppColors.tealDeep, AppColors.greenDeep],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
        children: [
          // 1. بطاقة اسم اليوم للتدبر (Luminous Hero Card)
          _FeaturedNameCard(
            name: todayName,
            onTap: () => NameDetailSheet.show(context, todayName),
          ),
          const SizedBox(height: 14),

          // بطاقة إحصاء أسماء الله الحسنى (أحصيتها)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF132E27), const Color(0xFF0F241F)]
                    : [const Color(0xFFE8F5E9), const Color(0xFFF1F8E9)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF1B8A72).withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.stars_rounded, color: Color(0xFFD4AF37), size: 20),
                        SizedBox(width: 6),
                        Text(
                          'إحصاء وحفظ الأسماء الحسنى',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Text(
                      '${_memorizedIds.length} من ٩٩',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1B8A72),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (_memorizedIds.length / 99).clamp(0.0, 1.0),
                    backgroundColor: isDark ? Colors.white12 : Colors.black12,
                    valueColor: const AlwaysStoppedAnimation(Color(0xFFD4AF37)),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'تعلّم وتدبّر معاني الأسماء الحسنى',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: goldColor,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _showOnlyMemorized = !_showOnlyMemorized),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Text(
                          _showOnlyMemorized ? 'عرض كافة الأسماء' : 'عرض المحفوظة فقط (${_memorizedIds.length})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B8A72),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 2. شريط البحث الرشيق
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF15202E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: goldColor.withValues(alpha: isDark ? 0.22 : 0.28),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v),
              style: TextStyle(
                fontSize: 13.5,
                color: isDark ? Colors.white : const Color(0xFF1C2B3A),
              ),
              decoration: InputDecoration(
                hintText: 'ابحث في أسماء الله الحسنى أو معانيها الجليلة...',
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: onSurface.withValues(alpha: 0.45),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: goldColor,
                  size: 20,
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 3. تصنيفات وفئات الأسماء (Pill Filters)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final cat in NamesOfAllahData.categories) ...[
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
                              ? (isDark
                                  ? const Color(0xFF1B8A72)
                                  : const Color(0xFF135B4C))
                              : (isDark
                                  ? const Color(0xFF172333)
                                  : Colors.white),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _selectedCategory == cat
                                ? (isDark
                                    ? const Color(0xFF1B8A72)
                                    : const Color(0xFF135B4C))
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : AppColors.line),
                          ),
                          boxShadow: _selectedCategory == cat
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFF135B4C)
                                        .withValues(alpha: 0.25),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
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
                                : onSurface.withValues(alpha: 0.75),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 4. رأس القسم والآية القرآنية الكريمة (Wrap يمنع أي فيض عند تكبير الخط)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'الأسماء الحسنى (${names.length})',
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

          // 5. شبكة بطاقات الأسماء أو حالة الفراغ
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
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.08,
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

/// بطاقة هيرو استثنائية لاسم اليوم — تنضح بالروحانية والجمال
class _FeaturedNameCard extends StatelessWidget {
  const _FeaturedNameCard({required this.name, required this.onTap});

  final NameOfAllah name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goldColor = isDark ? const Color(0xFFE2C078) : const Color(0xFFD4AF37);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: isDark
                  ? const [Color(0xFF142436), Color(0xFF0C1622)]
                  : const [Color(0xFF135B4C), Color(0xFF0B382E)],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: goldColor.withValues(alpha: 0.45),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: (isDark
                        ? Colors.black
                        : const Color(0xFF0B382E))
                    .withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: goldColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: goldColor.withValues(alpha: 0.4),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 13,
                          color: goldColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'اسم اليوم للتدبر',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: goldColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'تدبر الاسم',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_left_rounded,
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
                  // الاسم بالخط القرآني الأصيل
                  Text(
                    name.name,
                    style: TextStyle(
                      fontFamily: 'AmiriQuran',
                      fontSize: 34,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      shadows: [
                        Shadow(
                          color: goldColor.withValues(alpha: 0.4),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  // المعنى المختصر
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border(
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

/// بطاقة الاسم في الشبكة — إطار إسلامي ناعم وتوزيع مريح ومتابعة إحصاء الاسم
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
    final goldColor = isDark ? const Color(0xFFE2C078) : AppColors.goldDeep;
    const emeraldColor = Color(0xFF1B8A72);

    return Material(
      color: isDark ? const Color(0xFF141E2B) : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isMemorized
                  ? emeraldColor.withValues(alpha: 0.6)
                  : goldColor.withValues(alpha: isDark ? 0.22 : 0.24),
              width: isMemorized ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: isMemorized
                    ? emeraldColor.withValues(alpha: isDark ? 0.15 : 0.08)
                    : Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // الصف العلوي: الرقم والتصنيف وزر الإحصاء/الحفظ
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isMemorized
                          ? emeraldColor.withValues(alpha: 0.15)
                          : goldColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${name.id}',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: isMemorized ? emeraldColor : goldColor,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onToggleMemorized,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isMemorized ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                            size: 13,
                            color: isMemorized ? emeraldColor : onSurface.withValues(alpha: 0.35),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            isMemorized ? 'أحصيتها' : name.category,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: isMemorized ? FontWeight.w800 : FontWeight.w600,
                              color: isMemorized ? emeraldColor : onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // الاسم الشريف في المنتصف بحجم بارز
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
                            ? emeraldColor
                            : (isDark ? Colors.white : const Color(0xFF135B4C)),
                      ),
                    ),
                  ),
                ),
              ),

              // المعنى بخط ناعم
              Text(
                name.meaning,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

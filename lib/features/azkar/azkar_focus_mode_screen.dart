import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/text/time_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import 'azkar_progress.dart';
import 'azkar_repository.dart';

/// شاشة وضع التركيز الكامل للأذكار (شاشة انغماسية لقراءة وتسبيح كل ذكر على حدة)
/// مصممة بهوية التطبيق الإسلامية الراقية مع دعم اللمس في أي مكان للتسبيح،
/// وتأثير نبض تفاعلي وحماية تامة من الـ overflow على كافة الشاشات.
class AzkarFocusModeScreen extends ConsumerStatefulWidget {
  const AzkarFocusModeScreen({
    super.key,
    required this.azkar,
    required this.period,
    this.initialIndex = 0,
  });

  final List<Dhikr> azkar;
  final AzkarPeriod period;
  final int initialIndex;

  @override
  ConsumerState<AzkarFocusModeScreen> createState() =>
      _AzkarFocusModeScreenState();
}

class _AzkarFocusModeScreenState extends ConsumerState<AzkarFocusModeScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late int _currentIndex;
  late final AnimationController _pulseController;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.azkar.length - 1);
    _pageController = PageController(initialPage: _currentIndex);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 70),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    setState(() => _currentIndex = index);
  }

  void _nextPage() {
    if (_currentIndex < widget.azkar.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutQuad,
      );
    }
  }

  void _prevPage() {
    if (_currentIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutQuad,
      );
    }
  }

  void _handleScreenTap() {
    final currentDhikr = widget.azkar[_currentIndex];
    final progress = ref.read(azkarProgressProvider);
    final remaining =
        progress[(widget.period, currentDhikr.order)] ?? currentDhikr.count;

    if (remaining <= 0) return;

    _pulseController.forward().then((_) {
      if (mounted) _pulseController.reverse();
    });
    HapticFeedback.lightImpact();

    ref.read(azkarProgressProvider.notifier).tap(
      widget.period,
      currentDhikr.order,
      currentDhikr.count,
    );

    final nextRemaining = remaining - 1;
    if (nextRemaining <= 0) {
      HapticFeedback.mediumImpact();
      if (_currentIndex < widget.azkar.length - 1) {
        Future.delayed(const Duration(milliseconds: 50), () {
          if (mounted) {
            _nextPage();
          }
        });
      }
    }
  }

  void _showHadithDetailsSheet(BuildContext context, Dhikr dhikr, bool isDark) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.75,
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF162024) : AppColors.paper,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(
            color: isDark ? AppColors.lineDark : AppColors.gold.withValues(alpha: 0.3),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.tealDeep.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    size: 20,
                    color: AppColors.tealDeep,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'سياق الحديث والفضل والتخريج',
                  style: TextStyle(
                    fontFamily: 'IBMPlexSansArabic',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : AppColors.navy,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'إغلاق',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (dhikr.fadl != null && dhikr.fadl!.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(Icons.menu_book_rounded, size: 16, color: isDark ? AppColors.goldPale : AppColors.goldDeep),
                          const SizedBox(width: 6),
                          Text(
                            'فضل الذكر المبارك:',
                            style: TextStyle(
                              fontFamily: 'IBMPlexSansArabic',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: isDark ? AppColors.goldPale : AppColors.goldDeep,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        dhikr.fadl!,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.65,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFEADBBE) : const Color(0xFF5D4314),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (dhikr.hadithText != null && dhikr.hadithText!.isNotEmpty) ...[
                      Row(
                        children: [
                          const Icon(Icons.history_edu_rounded, size: 16, color: AppColors.tealDeep),
                          const SizedBox(width: 6),
                          const Text(
                            'سِيَاقُ الحَدِيثِ الشَّرِيف:',
                            style: TextStyle(
                              fontFamily: 'IBMPlexSansArabic',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.tealDeep,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        dhikr.hadithText!,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 15.5,
                          height: 1.9,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFD8E5DF) : const Color(0xFF1B3D33),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (dhikr.explanation != null && dhikr.explanation!.isNotEmpty) ...[
                      const Row(
                        children: [
                          Icon(Icons.lightbulb_outline_rounded, size: 15, color: Color(0xFF7A68A7)),
                          SizedBox(width: 6),
                          Text(
                            'بيان معاني الكلمات:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF7A68A7),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        dhikr.explanation!,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.6,
                          fontWeight: FontWeight.w600,
                          color: onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (dhikr.source != null && dhikr.source!.isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 15,
                            color: isDark ? AppColors.goldSoft : AppColors.goldDeep,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'التخريج والمصدر: ${dhikr.source!}',
                              textDirection: TextDirection.rtl,
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.45,
                                fontWeight: FontWeight.w600,
                                color: onSurface.withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.azkar.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('لا توجد أذكار متاحة')),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final currentDhikr = widget.azkar[_currentIndex];
    final progress = ref.watch(azkarProgressProvider);

    final remaining =
        progress[(widget.period, currentDhikr.order)] ?? currentDhikr.count;
    final isDone = remaining <= 0;
    final total = currentDhikr.count;
    final doneReps = (total - remaining).clamp(0, total);

    final title = widget.period == AzkarPeriod.morning
        ? 'أذكار الصباح'
        : 'أذكار المساء';

    final bgGradientColors = isDark
        ? [AppColors.bgDark, AppColors.surfaceDark]
        : [AppColors.cream, AppColors.paper2];

    return Scaffold(
      backgroundColor: bgGradientColors[0],
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Column(
          children: [
            Text(
              title,
              style: TextStyle(
                fontFamily: 'IBMPlexSansArabic',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : AppColors.navy,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'الذكر ${toArabicDigits(_currentIndex + 1)} من ${toArabicDigits(widget.azkar.length)} · وضع التركيز',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? AppColors.goldSoft : AppColors.goldDeep,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        leading: IconButton(
          tooltip: 'رجوع',
          icon: Icon(
            Icons.arrow_forward_ios_rounded,
            color: onSurface.withValues(alpha: 0.8),
            size: 19,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            tooltip: 'إعادة ضبط هذا الذكر',
            icon: Icon(
              Icons.refresh_rounded,
              color: onSurface.withValues(alpha: 0.7),
            ),
            onPressed: () {
              ref.read(azkarProgressProvider.notifier).resetSingle(
                widget.period,
                currentDhikr.order,
              );
              HapticFeedback.selectionClick();
            },
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: bgGradientColors,
          ),
        ),
        child: IslamicPatternBackground(
          opacity: isDark ? 0.045 : 0.036,
          child: SafeArea(
          child: Column(
            children: [
              // شريط تقدم الورد العلوي
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (_currentIndex + 1) / widget.azkar.length,
                    minHeight: 5,
                    backgroundColor: isDark
                        ? Colors.white10
                        : AppColors.gold.withValues(alpha: 0.15),
                    valueColor: const AlwaysStoppedAnimation(AppColors.gold),
                  ),
                ),
              ),

              // منطقة القراءة التفاعلية (اللمس في أي مكان يحسب تسبيحة)
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  onPageChanged: _onPageChanged,
                  itemCount: widget.azkar.length,
                  itemBuilder: (context, index) {
                    final dhikr = widget.azkar[index];
                    final hasExtras = (dhikr.hadithText != null && dhikr.hadithText!.isNotEmpty) ||
                        (dhikr.fadl != null && dhikr.fadl!.isNotEmpty) ||
                        (dhikr.source != null && dhikr.source!.isNotEmpty) ||
                        (dhikr.explanation != null && dhikr.explanation!.isNotEmpty);

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _handleScreenTap,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                        child: ScaleTransition(
                          scale: _scaleAnimation,
                          child: Column(
                            children: [
                              // بطاقة نص الذكر الفاخرة (التركيز الكامل على الذكر)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                  vertical: 24,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppColors.surfaceDark
                                      : AppColors.paper,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: isDark
                                        ? AppColors.lineDark
                                        : const Color(0xFFE7D9BA),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.35 : 0.04,
                                      ),
                                      blurRadius: 16,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  children: [
                                    // ترويسة مزخرفة هادئة
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 1,
                                          color: AppColors.gold.withValues(alpha: 0.6),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'ذِكْرٌ مَأْثُورٌ عَنِ النَّبِيِّ ﷺ',
                                          style: TextStyle(
                                            fontFamily: 'IBMPlexSansArabic',
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.goldDeep,
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          width: 28,
                                          height: 1,
                                          color: AppColors.gold.withValues(alpha: 0.6),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),

                                    // نص الذكر الشريف بخط قرآني فخم وواضح
                                    Text(
                                      dhikr.content,
                                      textAlign: TextAlign.center,
                                      textDirection: TextDirection.rtl,
                                      style: TextStyle(
                                        fontFamily: 'AmiriQuran',
                                        fontSize: 24,
                                        height: 2.1,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? const Color(0xFFF1ECE4)
                                            : const Color(0xFF1E2834),
                                      ),
                                    ),
                                    const SizedBox(height: 16),

                                    // أزرار سريعة داخل البطاقة: نسخ ومشاركة
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.copy_rounded, size: 18),
                                          color: onSurface.withValues(alpha: 0.55),
                                          tooltip: 'نسخ الذكر',
                                          onPressed: () {
                                            Clipboard.setData(
                                              ClipboardData(text: dhikr.content),
                                            );
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(
                                                content: Text('تم نسخ نص الذكر'),
                                                duration: Duration(seconds: 1),
                                                behavior: SnackBarBehavior.floating,
                                              ),
                                            );
                                          },
                                        ),
                                        const SizedBox(width: 12),
                                        IconButton(
                                          icon: const Icon(Icons.share_outlined, size: 18),
                                          color: onSurface.withValues(alpha: 0.55),
                                          tooltip: 'مشاركة الذكر',
                                          onPressed: () {
                                            final text = '${dhikr.content}\n\n'
                                                '${dhikr.fadl != null ? "الفضل: ${dhikr.fadl}\n" : ""}'
                                                '${dhikr.source != null ? "المصدر: ${dhikr.source}" : ""}';
                                            SharePlus.instance.share(
                                              ShareParams(text: text.trim()),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                              // زر فضل وسياق الحديث الشريف والتخريج (يفتح كنافذة سفلية رحبة لمنع الزحام)
                              if (hasExtras) ...[
                                const SizedBox(height: 14),
                                Center(
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => _showHadithDetailsSheet(context, dhikr, isDark),
                                      borderRadius: BorderRadius.circular(20),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF1E2832)
                                              : Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(
                                            color: isDark
                                                ? AppColors.lineDark
                                                : const Color(0xFFE2DCBE),
                                            width: 1,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.auto_stories_rounded,
                                              size: 16,
                                              color: isDark ? AppColors.goldPale : AppColors.goldDeep,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'سياق الحديث الشريف وفضله وتخريجه',
                                              style: TextStyle(
                                                fontFamily: 'IBMPlexSansArabic',
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: isDark ? AppColors.goldPale : AppColors.goldDeep,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Icon(
                                              Icons.keyboard_arrow_up_rounded,
                                              size: 18,
                                              color: isDark ? AppColors.goldPale : AppColors.goldDeep,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // اللوحة السفلية التفاعلية الثابتة (حماية تامة من الـ overflow)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : AppColors.paper,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                    ),
                  ],
                  border: Border(
                    top: BorderSide(
                      color: isDark ? AppColors.lineDark : AppColors.line,
                      width: 1,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // دائرة العداد التفاعلية البارزة
                    GestureDetector(
                      onTap: _handleScreenTap,
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDone
                                ? [AppColors.green, AppColors.greenDeep]
                                : [AppColors.greenMid, AppColors.greenDeep],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isDone
                                      ? AppColors.green
                                      : AppColors.greenMid)
                                  .withValues(alpha: 0.4),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                          border: Border.all(
                            color: isDone ? AppColors.green : AppColors.gold,
                            width: 2.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: isDone
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 38,
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    toArabicDigits(remaining),
                                    style: const TextStyle(
                                      fontSize: 27,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      height: 1,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'من ${toArabicDigits(total)}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white.withValues(alpha: 0.85),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),

                    const SizedBox(height: 6),

                    // زر "أتممت هذا الذكر" السريع
                    if (!isDone)
                      InkWell(
                        onTap: () {
                          ref.read(azkarProgressProvider.notifier).complete(
                            widget.period,
                            currentDhikr.order,
                          );
                          HapticFeedback.mediumImpact();
                          Future.delayed(const Duration(milliseconds: 300), () {
                            if (mounted && _currentIndex < widget.azkar.length - 1) {
                              _nextPage();
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.done_all_rounded,
                                size: 15,
                                color: Color(0xFF2E8B57),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'أتممت قراءة هذا الذكر (تمّ)',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF2E8B57),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 4),

                    const SizedBox(height: 6),

                    // أزرار التنقل السفلية الخالية تماماً من الـ overflow
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // زر السابق
                        InkWell(
                          onTap: _currentIndex > 0 ? _prevPage : null,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: onSurface.withValues(
                                alpha: _currentIndex > 0
                                    ? (isDark ? 0.12 : 0.06)
                                    : 0.02,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chevron_left_rounded,
                                  size: 18,
                                  color: onSurface.withValues(
                                    alpha: _currentIndex > 0 ? 0.9 : 0.25,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  'السابق',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: onSurface.withValues(
                                      alpha: _currentIndex > 0 ? 0.9 : 0.25,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // مؤشر التكرار
                        Text(
                          '${toArabicDigits(doneReps)} / ${toArabicDigits(total)} تكرار',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: onSurface.withValues(alpha: 0.65),
                          ),
                        ),

                        // زر التالي
                        InkWell(
                          onTap: _currentIndex < widget.azkar.length - 1
                              ? _nextPage
                              : null,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: onSurface.withValues(
                                alpha: _currentIndex < widget.azkar.length - 1
                                    ? (isDark ? 0.12 : 0.06)
                                    : 0.02,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'التالي',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: onSurface.withValues(
                                      alpha: _currentIndex < widget.azkar.length - 1
                                          ? 0.9
                                          : 0.25,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: onSurface.withValues(
                                    alpha: _currentIndex < widget.azkar.length - 1
                                        ? 0.9
                                        : 0.25,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

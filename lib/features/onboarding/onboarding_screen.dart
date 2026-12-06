import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';

/// مفتاح SharedPreferences لتسجيل إتمام الجولة التعريفية الجديدة
const String kOnboardingSeenKey = 'onboarding_seen_v7';

/// مزود للتحكم في ظهور أو إخفاء كتالوج التطبيق والجولة التعريفية
class TourActiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void start() => state = true;
  void dismiss() => state = false;
}

final tourActiveProvider = NotifierProvider<TourActiveNotifier, bool>(
  TourActiveNotifier.new,
);

class _CatalogSlideData {
  const _CatalogSlideData({
    required this.shortLabel,
    required this.title,
    required this.badge,
    required this.description,
    required this.icon,
    required this.accentColor,
    required this.features,
  });

  final String shortLabel;
  final String title;
  final String badge;
  final String description;
  final IconData icon;
  final Color accentColor;
  final List<String> features;
}

const List<_CatalogSlideData> _kCatalogSlides = [
  _CatalogSlideData(
    shortLabel: 'القرآن',
    title: 'المصحف الشريف والتلاوات والتفسير',
    badge: 'كتاب الله',
    description:
        'تجربة قراءة وتدبر قرآنية مريحة تعينك على وردك اليومي بثقة وطمأنينة.',
    icon: Icons.menu_book_rounded,
    accentColor: AppColors.goldDeep,
    features: [
      'مصحف عثماني بجودة فائقة مع ختمات متعددة وحفظ',
      'تفاسير معتمدة (الميسر، السعدي، ابن كثير، البغوي)',
      'استماع لكبار القرّاء مع تكرار الآيات والتحميل أوفلاين',
      'بحث لحظي ذكي وتدوين الملاحظات والفواصل المرجعية',
    ],
  ),
  _CatalogSlideData(
    shortLabel: 'الصلاة',
    title: 'مواقيت الصلاة والأذان والقبلة',
    badge: 'عماد الدين',
    description: 'صلواتك في وقتها بدقة تامة بلا إنترنت أينما كنت حول العالم.',
    icon: Icons.access_time_filled_rounded,
    accentColor: Color(0xFF2E8071),
    features: [
      'حساب دقيق للمواقيت محلياً بجميع الطرق الفلكية العالمية',
      'أصوات أذان نقية وتنبيهات الإقامة والسنن الرواتب',
      'بوصلة ثلاثية الأبعاد سلسة ودقيقة لتحديد اتجاه القبلة',
      'تحديد الموقع التلقائي أو اليدوي لجميع عواصم ومدن العالم',
    ],
  ),
  _CatalogSlideData(
    shortLabel: 'الأذكار',
    title: 'الأذكار وحصن المسلم والمسبحة',
    badge: 'ألا بذكر الله',
    description:
        'حصنك اليومي من الأذكار النبوية والمسبحة الذكية لتعمير يومك بالذكر.',
    icon: Icons.fingerprint_rounded,
    accentColor: Color(0xFF1ABC9C),
    features: [
      'أذكار الصباح والمساء والنوم بعداد تفاعلي لمسي واهتزاز',
      'مكتبة حصن المسلم الكاملة (١٣١ باباً) مع البحث الفوري',
      'مسبحة إلكترونية ذكية بعدادات مخصصة وإحصائيات',
      'كبسولة الذكر والتسبيح العائمة فوق التطبيقات الأخرى',
    ],
  ),
  _CatalogSlideData(
    shortLabel: 'الحديث',
    title: 'الأحاديث النبوية والعبادات والفوائد',
    badge: 'النور والهدى',
    description:
        'أبواب جامعة من رياض الصالحين والأربعين النووية والفوائد اليومية.',
    icon: Icons.auto_stories_rounded,
    accentColor: Color(0xFFA9822F),
    features: [
      'مكتبة شاملة للأحاديث مع شروح المفردات والفوائد',
      'تذكير يومي بحديث نبوي شريف واسم من أسماء الله الحسنى',
      'متابعة صيام التطوع (الإثنين والخميس والأيام البيض)',
      'سجل الصلوات وسلاسل الالتزام الإيماني اليومي',
    ],
  ),
  _CatalogSlideData(
    shortLabel: 'المجتمع',
    title: 'الصحبة الإيمانية والمزامنة السحابية',
    badge: 'وتعاونوا على البر',
    description:
        'بيئة إيمانية تجمعك مع أهلك وأصحابك مع حفظ بياناتك ومزامنتها دائماً.',
    icon: Icons.people_alt_rounded,
    accentColor: Color(0xFF2A85FF),
    features: [
      'مجموعات وتنافس يومي في الطاعات والسنن والختمات',
      'مزامنة سحابية فورية تحفظ وردك وسلاسل إنجازك',
      'تشجيع متبادل وتواصٍ بالحق وإرسال أدعية إيمانية',
      'أمان وخصوصية تامة بدون أي إعلانات أو تتبع',
    ],
  ),
];

class OnboardingTourOverlay extends StatefulWidget {
  const OnboardingTourOverlay({super.key, required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  State<OnboardingTourOverlay> createState() => _OnboardingTourOverlayState();
}

class _OnboardingTourOverlayState extends State<OnboardingTourOverlay> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeTour() async {
    HapticFeedback.mediumImpact();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kOnboardingSeenKey, true);
    widget.onDismiss();
  }

  void _goToSlide(int index) {
    if (index == _currentIndex) return;
    HapticFeedback.selectionClick();
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  void _nextPage() {
    HapticFeedback.lightImpact();
    if (_currentIndex < _kCatalogSlides.length - 1) {
      _goToSlide(_currentIndex + 1);
    } else {
      _completeTour();
    }
  }

  void _previousPage() {
    if (_currentIndex == 0) return;
    HapticFeedback.selectionClick();
    _goToSlide(_currentIndex - 1);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final slide = _kCatalogSlides[_currentIndex];
    final isLast = _currentIndex == _kCatalogSlides.length - 1;
    final nextSlide = isLast ? null : _kCatalogSlides[_currentIndex + 1];
    final screenHeight = MediaQuery.sizeOf(context).height;
    final modalHeight = screenHeight < 700
        ? screenHeight * 0.92
        : (screenHeight < 860 ? 640.0 : 680.0);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final surface = isDark ? const Color(0xFF101B28) : const Color(0xFFFCFAF5);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
              child: Container(
                color: Colors.black.withValues(alpha: isDark ? 0.68 : 0.44),
              ),
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _completeTour,
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: SizedBox(
                  height: modalHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: isDark
                            ? AppColors.lineDark
                            : AppColors.goldDeep.withValues(alpha: 0.18),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.45 : 0.25,
                          ),
                          blurRadius: 34,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(30),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 15, 10, 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(13),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topRight,
                                      end: Alignment.bottomLeft,
                                      colors: [
                                        Color(0xFF1B6E53),
                                        Color(0xFF0B2545),
                                      ],
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 19,
                                    color: AppColors.goldSoft,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'دليل هُمَام',
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: onSurface,
                                        ),
                                      ),
                                      Text(
                                        'تعرّف على أقسام رحلتك في لمحة',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          color: onSurface.withValues(
                                            alpha: 0.48,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: _completeTour,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: onSurface.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                  child: const Text(
                                    'تخطي',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: _completeTour,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 19,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'إغلاق',
                                  color: onSurface.withValues(alpha: 0.4),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: LinearProgressIndicator(
                                value:
                                    (_currentIndex + 1) /
                                    _kCatalogSlides.length,
                                minHeight: 4,
                                backgroundColor:
                                    (isDark ? Colors.white : Colors.black)
                                        .withValues(alpha: 0.07),
                                valueColor: AlwaysStoppedAnimation(
                                  slide.accentColor,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                            child: Row(
                              children: [
                                for (var i = 0; i < _kCatalogSlides.length; i++)
                                  Expanded(
                                    child: _CatalogTab(
                                      item: _kCatalogSlides[i],
                                      selected: i == _currentIndex,
                                      isDark: isDark,
                                      onTap: () => _goToSlide(i),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: PageView.builder(
                              controller: _pageController,
                              itemCount: _kCatalogSlides.length,
                              onPageChanged: (idx) {
                                HapticFeedback.selectionClick();
                                setState(() => _currentIndex = idx);
                              },
                              itemBuilder: (context, index) {
                                final item = _kCatalogSlides[index];
                                return SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    18,
                                    10,
                                    18,
                                    12,
                                  ),
                                  child: _CatalogPage(
                                    item: item,
                                    isDark: isDark,
                                  ),
                                );
                              },
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: (isDark ? Colors.white : Colors.black)
                                      .withValues(alpha: 0.06),
                                ),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '${_currentIndex + 1} من ${_kCatalogSlides.length}',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: slide.accentColor,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      isLast
                                          ? 'جاهز للبدء'
                                          : 'التالي: ${nextSlide!.shortLabel}',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: onSurface.withValues(
                                          alpha: 0.42,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    if (_currentIndex > 0) ...[
                                      SizedBox(
                                        width: 46,
                                        height: 48,
                                        child: OutlinedButton(
                                          onPressed: _previousPage,
                                          style: OutlinedButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            foregroundColor: onSurface
                                                .withValues(alpha: 0.55),
                                            side: BorderSide(
                                              color:
                                                  (isDark
                                                          ? Colors.white
                                                          : Colors.black)
                                                      .withValues(alpha: 0.1),
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.chevron_right_rounded,
                                            size: 21,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                    ],
                                    Expanded(
                                      child: SizedBox(
                                        height: 48,
                                        child: FilledButton(
                                          onPressed: _nextPage,
                                          style: FilledButton.styleFrom(
                                            backgroundColor: slide.accentColor,
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                isLast
                                                    ? 'ابدأ رحلتك مع هُمَام'
                                                    : 'التالي: ${nextSlide!.shortLabel}',
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Icon(
                                                isLast
                                                    ? Icons
                                                          .check_circle_outline_rounded
                                                    : Icons.arrow_back_rounded,
                                                size: 18,
                                              ),
                                            ],
                                          ),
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
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogTab extends StatelessWidget {
  const _CatalogTab({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final _CatalogSlideData item;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? item.accentColor
                      : item.accentColor.withValues(
                          alpha: isDark ? 0.14 : 0.08,
                        ),
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: item.accentColor.withValues(alpha: 0.26),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  item.icon,
                  size: 17,
                  color: selected ? Colors.white : item.accentColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.shortLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? item.accentColor
                      : onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatalogPage extends StatelessWidget {
  const _CatalogPage({required this.item, required this.isDark});

  final _CatalogSlideData item;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final surface = isDark ? const Color(0xFF162232) : Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                item.accentColor.withValues(alpha: isDark ? 0.22 : 0.14),
                item.accentColor.withValues(alpha: isDark ? 0.05 : 0.03),
              ],
            ),
            border: Border.all(color: item.accentColor.withValues(alpha: 0.18)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(17),
                  boxShadow: [
                    BoxShadow(
                      color: item.accentColor.withValues(alpha: 0.14),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(item.icon, size: 26, color: item.accentColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.badge,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: item.accentColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                        color: onSurface.withValues(alpha: 0.92),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          item.description,
          style: TextStyle(
            fontSize: 11,
            height: 1.55,
            color: onSurface.withValues(alpha: 0.58),
          ),
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            Icon(Icons.checklist_rounded, size: 15, color: item.accentColor),
            const SizedBox(width: 5),
            Text(
              'ماذا يقدّم لك؟',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: onSurface.withValues(alpha: 0.72),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        for (var i = 0; i < item.features.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.035)
                  : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? AppColors.lineDark
                    : AppColors.goldDeep.withValues(alpha: 0.09),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: item.accentColor.withValues(
                      alpha: isDark ? 0.2 : 0.1,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 12,
                    color: item.accentColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.features[i],
                    style: TextStyle(
                      fontSize: 10.8,
                      height: 1.45,
                      color: onSurface.withValues(alpha: 0.76),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

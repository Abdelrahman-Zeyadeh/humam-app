import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/clock.dart';
import '../../core/data/user/location_prefs.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../notifications/adhan_notification_service.dart';
import '../prayer/manual_cities.dart';
import '../prayer/prayer_location_controller.dart';
import '../prayer/prayer_times_service.dart';
import '../shell/root_shell.dart';
import 'onboarding_screen.dart' show kOnboardingSeenKey;
import 'permissions_screen.dart' show kPermissionsSeenKey;

/// تدفق أول تشغيل السريع في 90 ثانية (Fast Spiritual Onboarding)
/// مبني وفقاً لمبادئ تجربة المستخدم لزيادة الارتباط:
/// ١. النية والهدف الإيماني.
/// ٢. تحديد المدينة/الموقع مع فائدة فورية (مواقيت صلاتك اليوم).
/// ٣. تنبيهات لطيفة في وقتها والدخول الفوري للتطبيق دون تعقيد.
class QuickOnboardingScreen extends ConsumerStatefulWidget {
  const QuickOnboardingScreen({super.key});

  @override
  ConsumerState<QuickOnboardingScreen> createState() =>
      _QuickOnboardingScreenState();
}

class _QuickOnboardingScreenState extends ConsumerState<QuickOnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;

  // الخطوة ١: الأهداف المختارة
  final Set<String> _selectedGoals = {'prayers'};

  // الخطوة ٢: المدينة والموقع
  bool _isLocating = false;
  String? _selectedCityName;

  String _searchQuery = '';

  // الخطوة ٣: التنبيهات
  bool _notificationsEnabled = false;
  bool _isRequestingNotifs = false;

  @override
  void initState() {
    super.initState();
    _checkExistingPrefs();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _checkExistingPrefs() async {
    final loc = ref.read(locationPrefsProvider);
    if (loc.hasLocation) {
      setState(() {
        _selectedCityName = loc.cityName ?? 'موقعي الحالي';
      });
    }
    final notifs = await AdhanNotificationService.instance.areNotificationsEnabled();
    if (mounted) {
      setState(() => _notificationsEnabled = notifs);
    }
  }

  void _nextStep() {
    HapticFeedback.lightImpact();
    if (_currentStep < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _finishOnboarding();
    }
  }

  void _prevStep() {
    if (_currentStep > 0) {
      HapticFeedback.selectionClick();
      _pageController.previousPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  Future<void> _finishOnboarding() async {
    HapticFeedback.mediumImpact();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPermissionsSeenKey, true);
    await prefs.setBool(kOnboardingSeenKey, true);
    await prefs.setStringList('onboarding_goals', _selectedGoals.toList());

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const RootShell(startTour: false),
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  Future<void> _detectGpsLocation() async {
    setState(() => _isLocating = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() => _isLocating = false);
          await _showLocationActionDialog(
            title: 'خدمة الموقع مغلقة',
            message:
                'لتحديد مدينتك ومواقيت الصلاة تلقائياً، يرجى تفعيل الموقع (GPS) من إعدادات الهاتف، أو اختر مدينتك من القائمة بالأسفل.',
            buttonLabel: 'فتح إعدادات الموقع',
            onOpenSettings: Geolocator.openLocationSettings,
          );
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _isLocating = false);
          await _showLocationActionDialog(
            title: 'إذن الموقع مرفوض',
            message:
                'فعّل إذن الموقع لتطبيق هُمَام من إعدادات التطبيق ليتم حساب المواقيت بدقة، أو اختر مدينتك يدوياً بالأسفل.',
            buttonLabel: 'فتح إعدادات التطبيق',
            onOpenSettings: Geolocator.openAppSettings,
          );
        }
        return;
      }
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'لم يُمنَح إذن الموقع. يمكنك اختيار مدينتك من القائمة بالأسفل.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      await ref.read(locationControllerProvider.notifier).useGps();
      final loc = ref.read(locationPrefsProvider);
      if (mounted) {
        if (loc.hasLocation) {
          setState(() {
            _selectedCityName = loc.cityName ?? 'موقعي الحالي (GPS)';
          });
          HapticFeedback.mediumImpact();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'تعذر قراءة الموقع الآن. تأكد من تفعيل GPS أو اختر مدينتك يدوياً.',
              ),
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'الإعدادات',
                onPressed: Geolocator.openLocationSettings,
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'تعذر تحديد الموقع الآن. تأكد من تشغيل خدمة الموقع أو اختر مدينتك يدوياً.',
            ),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'الإعدادات',
              onPressed: Geolocator.openLocationSettings,
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  Future<void> _showLocationActionDialog({
    required String title,
    required String message,
    required String buttonLabel,
    required Future<bool> Function() onOpenSettings,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.location_off_rounded, color: _primary, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 13.5, height: 1.55),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('اختيار مدينة يدوياً'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await onOpenSettings();
            },
            icon: const Icon(Icons.settings_rounded, size: 17),
            label: Text(buttonLabel),
          ),
        ],
      ),
    );
  }

  Future<void> _selectManualCity(ManualCity city) async {
    setState(() {

      _selectedCityName = city.nameAr;
    });
    await ref.read(locationControllerProvider.notifier).useManualCity(city);
    HapticFeedback.selectionClick();
  }

  Future<void> _requestNotifications() async {
    setState(() => _isRequestingNotifs = true);
    try {
      await AdhanNotificationService.instance.requestPermissions();
      final enabled =
          await AdhanNotificationService.instance.areNotificationsEnabled();
      if (mounted) {
        setState(() {
          _notificationsEnabled = enabled;
          _isRequestingNotifs = false;
        });
      }
      if (enabled) {
        await rescheduleAdhanNotifications(
          ref,
          ref.read(locationPrefsProvider),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _isRequestingNotifs = false);
    }
  }

  Color get _primary => Theme.of(context).colorScheme.primary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0C161D) : const Color(0xFFF9F7F2);
    final textStrong = isDark ? Colors.white : const Color(0xFF1B2C24);
    final textSoft = isDark ? const Color(0xFF8A9A95) : const Color(0xFF6B7A75);

    return Scaffold(
      backgroundColor: bg,
      body: IslamicPatternBackground(
        child: SafeArea(
        child: Column(
          children: [
            // ترويسة أنيقة مع زر تخطي ومؤشر الخطوات
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  if (_currentStep > 0)
                    IconButton(
                      icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                      onPressed: _prevStep,
                      tooltip: 'السابق',
                    )
                  else
                    const SizedBox(width: 40),
                  const Spacer(),
                  // مؤشر الخطوات الثلاث
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (index) {
                      final isActive = index == _currentStep;
                      final isPassed = index < _currentStep;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: isActive ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isActive || isPassed
                              ? _primary
                              : (isDark
                                  ? Colors.white12
                                  : Colors.black.withValues(alpha: 0.1)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _finishOnboarding,
                    child: Text(
                      'تخطي',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: textSoft,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // صفحات الـ Onboarding
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (step) => setState(() => _currentStep = step),
                children: [
                  _buildGoalsStep(isDark, textStrong, textSoft),
                  _buildCityStep(isDark, textStrong, textSoft),
                  _buildRemindersStep(isDark, textStrong, textSoft),
                ],
              ),
            ),

            // زر المتابعة الثابت في الأسفل
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  onPressed: _nextStep,
                  child: Text(
                    _currentStep == 2 ? 'ابدأ رحلتك مع هُمَام' : 'متابعة',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'IBMPlexSansArabic',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // الخطوة ١: نيتك وهدفك الإيماني
  Widget _buildGoalsStep(bool isDark, Color textStrong, Color textSoft) {
    final goals = [
      (
        id: 'prayers',
        icon: Icons.mosque_rounded,
        title: 'المحافظة على الصلوات في وقتها',
        subtitle: 'مواقيت دقيقة، أذان ندي، وسلسلة الصلوات الخمس',
      ),
      (
        id: 'quran',
        icon: Icons.menu_book_rounded,
        title: 'قراءة ورد قرآني يومي وختمة',
        subtitle: 'مصحف مريح، تفاسير معتمدة، وتتبع تقدم الختمة',
      ),
      (
        id: 'azkar',
        icon: Icons.fingerprint_rounded,
        title: 'أذكار الصباح والمساء واليوم',
        subtitle: 'حصن المسلم، مسبحة إلكترونية، وذكر سياقي مع كل وقت',
      ),
      (
        id: 'qiyam',
        icon: Icons.nights_stay_rounded,
        title: 'قيام الليل وصلاة الوتر والسنن',
        subtitle: 'تنبيه لطيف وقت السحر ومتابعة السنن الرواتب',
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          _OnboardingStepHeader(
            icon: Icons.auto_awesome_rounded,
            stepLabel: 'الخطوة ١ من ٣',
            title: 'مرحباً بك في هُمَام',
            subtitle: 'اختر ما تود التركيز عليه في يومك لتتهيأ تجربتك بهدوء وبساطة',
            accent: _primary,
            isDark: isDark,
            textStrong: textStrong,
            textSoft: textSoft,
          ),
          const SizedBox(height: 18),
          ...goals.map((g) {
            final isSelected = _selectedGoals.contains(g.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    if (isSelected) {
                      if (_selectedGoals.length > 1) {
                        _selectedGoals.remove(g.id);
                      }
                    } else {
                      _selectedGoals.add(g.id);
                    }
                  });
                },
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? (isSelected
                            ? _primary.withValues(alpha: 0.16)
                            : AppColors.surfaceDark)
                        : (isSelected
                            ? _primary.withValues(alpha: 0.08)
                            : Colors.white),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isSelected
                          ? _primary
                          : (isDark
                              ? Colors.white12
                              : Colors.black.withValues(alpha: 0.06)),
                      width: isSelected ? 1.6 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? _primary
                              : (isDark
                                  ? Colors.white10
                                  : Colors.black.withValues(alpha: 0.05)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          g.icon,
                          color: isSelected ? Colors.white : textSoft,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              g.title,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: textStrong,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              g.subtitle,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: textSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: isSelected ? _primary : textSoft,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // الخطوة ٢: تحديد المدينة وفائدة فورية
  Widget _buildCityStep(bool isDark, Color textStrong, Color textSoft) {
    final now = ref.watch(clockProvider)();
    final loc = ref.watch(locationPrefsProvider);

    List<PrayerMomentTime>? dayTimes;
    if (loc.hasLocation) {
      dayTimes = computeDayTimes(
        lat: loc.lat!,
        lon: loc.lon!,
        date: now,
        methodKey: loc.calculationMethod,
      );
    }

    final filteredCities = _searchQuery.isEmpty
        ? kManualCities.take(8).toList()
        : kManualCities
            .where((c) =>
                c.nameAr.contains(_searchQuery) ||
                c.countryAr.contains(_searchQuery))
            .take(15)
            .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          _OnboardingStepHeader(
            icon: Icons.location_on_rounded,
            stepLabel: 'الخطوة ٢ من ٣',
            title: 'مواقيت الصلاة الدقيقة',
            subtitle: 'حدد موقعك تلقائياً أو اختر مدينتك لضبط الأوقات بلا إنترنت',
            accent: _primary,
            isDark: isDark,
            textStrong: textStrong,
            textSoft: textSoft,
          ),
          const SizedBox(height: 16),

          // زر تحديد GPS التلقائي
          InkWell(
            onTap: _isLocating ? null : _detectGpsLocation,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _primary,
                    _primary.withValues(alpha: 0.85),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  if (_isLocating)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  else
                    const Icon(Icons.my_location_rounded,
                        color: Colors.white, size: 22),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تحديد موقعي الحالي تلقائياً (GPS)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'بنقرة واحدة بدقة عالية',
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: Colors.white70, size: 20),
                ],
              ),
            ),
          ),

          // الفائدة الفورية: عرض بطاقة الصلاة إذا كان الموقع محدداً
          if (_selectedCityName != null && dayTimes != null && dayTimes.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? _primary.withValues(alpha: 0.15)
                    : _primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded,
                      color: _primary, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تم ضبط المدينة: $_selectedCityName',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: textStrong,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'مواقيت صلاتك اليوم جاهزة وتعمل بدون إنترنت',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: textSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          Text(
            'أو ابحث عن مدينتك:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: textStrong,
            ),
          ),
          const SizedBox(height: 8),

          // حقل البحث
          TextField(
            onChanged: (val) => setState(() => _searchQuery = val.trim()),
            decoration: InputDecoration(
              hintText: 'ابحث عن مدينتك أو دولتك...',
              hintStyle: TextStyle(fontSize: 12, color: textSoft),
              prefixIcon: Icon(Icons.search_rounded, size: 20, color: textSoft),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              filled: true,
              fillColor: isDark ? AppColors.surfaceDark : Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // قائمة المدن
          ...filteredCities.map((city) {
            final isSelected = _selectedCityName == city.nameAr;
            final itemBg = isDark
                ? (isSelected
                    ? _primary.withValues(alpha: 0.15)
                    : AppColors.surfaceDark)
                : (isSelected
                    ? _primary.withValues(alpha: 0.08)
                    : Colors.white);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: itemBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isSelected
                        ? _primary
                        : (isDark
                            ? Colors.white10
                            : Colors.black.withValues(alpha: 0.04)),
                  ),
                ),
                child: ListTile(
                  dense: true,
                  onTap: () => _selectManualCity(city),
                  title: Text(
                    city.nameAr,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: textStrong,
                    ),
                  ),
                  subtitle: Text(
                    city.countryAr,
                    style: TextStyle(fontSize: 11, color: textSoft),
                  ),
                  trailing: isSelected
                      ? Icon(Icons.check_circle_rounded,
                          color: _primary, size: 20)
                      : null,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // الخطوة ٣: التنبيهات والجاهزية
  Widget _buildRemindersStep(bool isDark, Color textStrong, Color textSoft) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          _OnboardingStepHeader(
            icon: Icons.notifications_none_rounded,
            stepLabel: 'الخطوة ٣ من ٣',
            title: 'أنت المتحكم الكامل بكل تنبيه',
            subtitle:
                'لا يُفعَّل أي إشعار تلقائياً. اسمح بالإذن إن رغبت، ثم اختر فقط ما تريده من الأذان أو الإقامة أو الأذكار.',
            accent: _primary,
            isDark: isDark,
            textStrong: textStrong,
            textSoft: textSoft,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: isDark ? 0.12 : 0.06),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _primary.withValues(alpha: 0.22)),
            ),
            child: Column(
              children: [
                _CalmGuidanceBullet(
                  icon: Icons.mosque_outlined,
                  text: 'الأذان والإقامة: فعّل ما تريد لكل صلاة على حدة',
                  color: _primary,
                  textColor: textStrong,
                ),
                const SizedBox(height: 8),
                _CalmGuidanceBullet(
                  icon: Icons.notifications_paused_outlined,
                  text: 'التذكير قبل الصلاة وأذكار بعدها: معطّلة افتراضياً حتى تختارها',
                  color: _primary,
                  textColor: textStrong,
                ),
                const SizedBox(height: 8),
                _CalmGuidanceBullet(
                  icon: Icons.lock_outline_rounded,
                  text: 'يمكنك إيقاف أو تعديل أي تنبيه في أي وقت بضغطة واحدة',
                  color: _primary,
                  textColor: textStrong,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // بطاقة تفعيل التنبيهات
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _notificationsEnabled
                    ? _primary
                    : (isDark
                        ? Colors.white12
                        : Colors.black.withValues(alpha: 0.06)),
                width: _notificationsEnabled ? 1.6 : 1,
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _notificationsEnabled
                            ? _primary.withValues(alpha: 0.15)
                            : (isDark
                                ? Colors.white10
                                : Colors.black.withValues(alpha: 0.05)),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        _notificationsEnabled
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_none_rounded,
                        color: _notificationsEnabled
                            ? _primary
                            : textSoft,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تنبيهات الأذان والصلوات',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: textStrong,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _notificationsEnabled
                                ? 'التنبيهات مفعلة بصوت الأذان والنداء'
                                : 'تنبيهك قبل كل صلاة وعند دخول وقتها',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _notificationsEnabled
                          ? _primary
                          : textStrong,
                      side: BorderSide(
                        color: _notificationsEnabled
                            ? _primary
                            : (isDark ? Colors.white24 : Colors.black26),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isRequestingNotifs ? null : _requestNotifications,
                    icon: _isRequestingNotifs
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _notificationsEnabled
                                ? Icons.check_circle_rounded
                                : Icons.notification_add_rounded,
                            size: 18,
                          ),
                    label: Text(
                      _notificationsEnabled
                          ? 'مسموح بالإشعارات — يمكنك تخصيصها بالداخل'
                          : 'السماح بإشعارات التطبيق (اختياري)',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // تطمين الخصوصية والأمان
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined,
                    size: 20, color: textSoft),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'تطبيق هُمَام مجاني لوجه الله تعالى بالكامل، بلا أي إعلانات، وبياناتك محفوظة بأمان على جهازك.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textSoft,
                      height: 1.4,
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
}

class _OnboardingStepHeader extends StatelessWidget {
  const _OnboardingStepHeader({
    required this.icon,
    required this.stepLabel,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.isDark,
    required this.textStrong,
    required this.textSoft,
  });

  final IconData icon;
  final String stepLabel;
  final String title;
  final String subtitle;
  final Color accent;
  final bool isDark;
  final Color textStrong;
  final Color textSoft;

  @override
  Widget build(BuildContext context) {
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: isDark
              ? [const Color(0xFF132D26), const Color(0xFF0E201B)]
              : [const Color(0xFFFFFFFF), const Color(0xFFF3F8F5)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: gold.withValues(alpha: isDark ? 0.28 : 0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.22 : 0.1),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: gold.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: isDark ? AppColors.goldSoft : accent, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stepLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: gold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18.5,
                    fontWeight: FontWeight.w800,
                    color: textStrong,
                    height: 1.25,
                    fontFamily: 'IBMPlexSansArabic',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.2,
                    color: textSoft,
                    height: 1.45,
                    fontFamily: 'IBMPlexSansArabic',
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

class _CalmGuidanceBullet extends StatelessWidget {
  const _CalmGuidanceBullet({
    required this.icon,
    required this.text,
    required this.color,
    required this.textColor,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textColor,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

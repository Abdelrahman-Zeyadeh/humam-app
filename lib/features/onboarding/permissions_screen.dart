import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/platform/floating_dhikr_service.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../notifications/adhan_notification_service.dart';
import '../prayer/prayer_location_controller.dart';
import '../shell/root_shell.dart';
import 'onboarding_screen.dart';

/// مفتاح SharedPreferences لتسجيل إتمام شاشة الأذونات الترحيبية
const String kPermissionsSeenKey = 'permissions_seen_v1';

/// شاشة الأذونات الترحيبية — تظهر عند أول تشغيل للتطبيق لتوضيح سبب كل إذن
/// وتمكين المستخدم من تفعيله مباشرة من نفس الشاشة بنقرة واحدة ودون الحاجة
/// للذهاب إلى إعدادات الجهاز.
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key, this.onCompleted});

  final VoidCallback? onCompleted;

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen>
    with WidgetsBindingObserver {
  bool _notificationsGranted = false;
  bool _locationGranted = false;
  bool _exactAlarmsGranted = false;
  bool _overlayGranted = false;

  bool _isChecking = true;
  bool _isRequestingNotifications = false;
  bool _isRequestingLocation = false;
  bool _isRequestingExactAlarms = false;
  bool _isRequestingOverlay = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkInitialPermissions();
    }
  }

  Future<void> _checkInitialPermissions() async {
    try {
      final notifs = await AdhanNotificationService.instance
          .areNotificationsEnabled();
      final exactAlarms = await AdhanNotificationService.instance
          .canScheduleExactNotifications();
      final locPermission = await Geolocator.checkPermission();
      final loc =
          locPermission == LocationPermission.whileInUse ||
          locPermission == LocationPermission.always;
      final overlay = await FloatingDhikrService.canDrawOverlays();

      if (mounted) {
        setState(() {
          _notificationsGranted = notifs;
          _exactAlarmsGranted = exactAlarms;
          _locationGranted = loc;
          _overlayGranted = overlay;
          _isChecking = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  Future<void> _requestNotificationPermission() async {
    if (_notificationsGranted || _isRequestingNotifications) return;
    setState(() => _isRequestingNotifications = true);

    try {
      await AdhanNotificationService.instance.requestPermissions();
      final enabled = await AdhanNotificationService.instance
          .areNotificationsEnabled();
      if (mounted) {
        setState(() {
          _notificationsGranted = enabled;
          _isRequestingNotifications = false;
        });
      }
      if (enabled) {
        await rescheduleAdhanNotifications(
          ref,
          ref.read(locationPrefsProvider),
        );
      } else if (mounted) {
        // رفض صامت سابقاً (بند ٣-١٤) — نوضّح ونوفّر طريقاً مباشراً للإعدادات.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'لم يُمنح إذن الإشعارات — لن تصلك تنبيهات الأذان',
            ),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'الإعدادات',
              onPressed: Geolocator.openAppSettings,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('طلب إذن الإشعارات: $e');
      if (mounted) setState(() => _isRequestingNotifications = false);
    }
  }

  Future<void> _requestLocationPermission() async {
    if (_locationGranted || _isRequestingLocation) return;
    setState(() => _isRequestingLocation = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'خدمة الموقع (GPS) مغلقة على جهازك. يُرجى تشغيلها.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
          setState(() => _isRequestingLocation = false);
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        try {
          Position? position = await Geolocator.getLastKnownPosition();
          position ??= await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              timeLimit: Duration(seconds: 4),
            ),
          );

          final locPrefs = ref.read(locationPrefsProvider);
          await locPrefs.setLocation(
            lat: position.latitude,
            lon: position.longitude,
            cityName: 'الموقع الحالي (GPS)',
          );
          ref.read(locationVersionProvider.notifier).bump();
        } catch (_) {}

        if (mounted) {
          setState(() {
            _locationGranted = true;
            _isRequestingLocation = false;
          });
        }
        await rescheduleAdhanNotifications(
          ref,
          ref.read(locationPrefsProvider),
        );
      } else {
        if (mounted) {
          setState(() => _isRequestingLocation = false);
          final deniedForever = permission == LocationPermission.deniedForever;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                deniedForever
                    ? 'إذن الموقع مرفوض نهائياً — فعّله من إعدادات التطبيق لضبط المواقيت تلقائياً'
                    : 'لم يُمنح إذن الموقع — يمكنك تحديد مدينتك يدوياً من الإعدادات',
              ),
              behavior: SnackBarBehavior.floating,
              action: deniedForever
                  ? SnackBarAction(
                      label: 'الإعدادات',
                      onPressed: Geolocator.openAppSettings,
                    )
                  : null,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('طلب إذن الموقع: $e');
      if (mounted) setState(() => _isRequestingLocation = false);
    }
  }

  Future<void> _requestExactAlarmsPermission() async {
    if (_exactAlarmsGranted || _isRequestingExactAlarms) return;
    setState(() => _isRequestingExactAlarms = true);
    try {
      await AdhanNotificationService.instance.requestExactAlarmsPermission();
      await Future.delayed(const Duration(milliseconds: 400));
      final enabled = await AdhanNotificationService.instance
          .canScheduleExactNotifications();
      if (mounted) {
        setState(() {
          _exactAlarmsGranted = enabled;
          _isRequestingExactAlarms = false;
        });
      }
      if (enabled) {
        await rescheduleAdhanNotifications(
          ref,
          ref.read(locationPrefsProvider),
        );
      }
    } catch (e) {
      debugPrint('طلب إذن المنبهات الدقيقة: $e');
      if (mounted) setState(() => _isRequestingExactAlarms = false);
    }
  }

  Future<void> _requestOverlayPermission() async {
    if (_overlayGranted || _isRequestingOverlay) return;
    setState(() => _isRequestingOverlay = true);
    try {
      await FloatingDhikrService.requestOverlayPermission();
      await Future.delayed(const Duration(milliseconds: 400));
      final enabled = await FloatingDhikrService.canDrawOverlays();
      if (mounted) {
        setState(() {
          _overlayGranted = enabled;
          _isRequestingOverlay = false;
        });
      }
    } catch (e) {
      debugPrint('طلب إذن الذكر العائم: $e');
      if (mounted) setState(() => _isRequestingOverlay = false);
    }
  }

  Future<void> _requestAllPermissions() async {
    await _requestNotificationPermission();
    await _requestLocationPermission();
    if (!_exactAlarmsGranted) {
      await _requestExactAlarmsPermission();
    }
    if (FloatingDhikrService.isSupported && !_overlayGranted) {
      await _requestOverlayPermission();
    }
  }

  Future<void> _proceedToApp() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPermissionsSeenKey, true);

    if (!mounted) return;
    if (widget.onCompleted != null) {
      widget.onCompleted!();
    } else if (Navigator.canPop(context)) {
      Navigator.of(context).pop();
    } else {
      final seenOnboarding = prefs.getBool(kOnboardingSeenKey) ?? false;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => RootShell(startTour: !seenOnboarding),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalCount = FloatingDhikrService.isSupported ? 4 : 3;
    final grantedCount =
        (_notificationsGranted ? 1 : 0) +
        (_locationGranted ? 1 : 0) +
        (_exactAlarmsGranted ? 1 : 0) +
        (FloatingDhikrService.isSupported && _overlayGranted ? 1 : 0);
    final allGranted = grantedCount == totalCount;
    final pageBg = isDark ? const Color(0xFF0C161D) : AppColors.cream;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final canPop = Navigator.canPop(context);

    return Scaffold(
      backgroundColor: pageBg,
      appBar: canPop
          ? AppBar(
              title: const Text(
                'أذونات وصلاحيات التطبيق',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              centerTitle: true,
              backgroundColor: Colors.transparent,
              elevation: 0,
            )
          : null,
      body: IslamicPatternBackground(
        child: SafeArea(
        child: _isChecking
            ? const LoadingState(label: 'جارٍ التحقّق من الأذونات…')
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _PermissionsHero(
                            grantedCount: grantedCount,
                            totalCount: totalCount,
                            allGranted: allGranted,
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Text(
                                'الأذونات المطلوبة',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: onSurface,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '$grantedCount / $totalCount',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: allGranted
                                      ? const Color(0xFF2E7D32)
                                      : onSurface.withValues(alpha: 0.45),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _PermissionCard(
                            isDark: isDark,
                            title: 'التنبيهات والأذان',
                            reason:
                                'لإطلاق صوت الأذان في موعد كل صلاة بدقة، وتذكيرك بأذكار الصباح والمساء والورد اليومي دون تفويت.',
                            icon: Icons.notifications_active_rounded,
                            accentColor: AppColors.goldDeep,
                            isGranted: _notificationsGranted,
                            isLoading: _isRequestingNotifications,
                            onGrant: _requestNotificationPermission,
                          ),
                          const SizedBox(height: 10),
                          _PermissionCard(
                            isDark: isDark,
                            title: 'الموقع الجغرافي',
                            reason:
                                'لحساب مواقيت الصلاة الدقيقة لمدينتك تلقائياً، وتحديد اتجاه القبلة نحو الكعبة أينما كنت.',
                            icon: Icons.location_on_rounded,
                            accentColor: AppColors.teal,
                            isGranted: _locationGranted,
                            isLoading: _isRequestingLocation,
                            onGrant: _requestLocationPermission,
                          ),
                          const SizedBox(height: 10),
                          _PermissionCard(
                            isDark: isDark,
                            title: 'المنبهات الدقيقة',
                            reason:
                                'يسمح لأندرويد بإطلاق الأذان في وقته بالثانية حتى لو كان الهاتف مقفلاً أو في وضع السكون العميق.',
                            icon: Icons.alarm_on_rounded,
                            accentColor: const Color(0xFFA9822F),
                            isGranted: _exactAlarmsGranted,
                            isLoading: _isRequestingExactAlarms,
                            onGrant: _requestExactAlarmsPermission,
                          ),
                          if (FloatingDhikrService.isSupported) ...[
                            const SizedBox(height: 10),
                            _PermissionCard(
                              isDark: isDark,
                              title: 'الذكر العائم',
                              reason:
                                  'يتيح تشغيل كبسولة التسبيح العائمة أثناء تصفحك لتطبيقات أخرى، لتستمر في ذكر الله دون فتح التطبيق.',
                              icon: Icons.layers_rounded,
                              accentColor: const Color(0xFF8D6E4A),
                              isGranted: _overlayGranted,
                              isLoading: _isRequestingOverlay,
                              onGrant: _requestOverlayPermission,
                            ),
                          ],
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: (isDark ? Colors.white : AppColors.teal)
                                  .withValues(alpha: isDark ? 0.04 : 0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark
                                    ? AppColors.lineDark
                                    : AppColors.teal.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.lock_outline_rounded,
                                  size: 17,
                                  color: AppColors.teal,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'خصوصيتك أولاً: تبقى بياناتك وموقعك على جهازك، ولا تُشارك مع أي طرف ثالث.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.5,
                                      color: onSurface.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.surfaceDark : Colors.white,
                      border: Border(
                        top: BorderSide(
                          color: isDark
                              ? AppColors.lineDark
                              : AppColors.line.withValues(alpha: 0.8),
                        ),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.2 : 0.04,
                          ),
                          blurRadius: 18,
                          offset: const Offset(0, -6),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!allGranted) ...[
                          SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: OutlinedButton.icon(
                              onPressed: _requestAllPermissions,
                              icon: const Icon(Icons.bolt_rounded, size: 19),
                              label: const Text(
                                'تفعيل جميع الأذونات',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.teal,
                                side: BorderSide(
                                  color: AppColors.teal.withValues(alpha: 0.55),
                                  width: 1.3,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            onPressed: _proceedToApp,
                            style: FilledButton.styleFrom(
                              backgroundColor: allGranted
                                  ? AppColors.teal
                                  : AppColors.goldDeep,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              canPop
                                  ? 'حفظ والعودة'
                                  : (allGranted
                                        ? 'ابدأ رحلتك مع هُمَام'
                                        : 'متابعة إلى التطبيق'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                        if (!canPop)
                          TextButton(
                            onPressed: _proceedToApp,
                            style: TextButton.styleFrom(
                              minimumSize: const Size.fromHeight(30),
                              padding: EdgeInsets.zero,
                            ),
                            child: Text(
                              'سأفعّلها لاحقاً',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: onSurface.withValues(alpha: 0.4),
                              ),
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
}

class _PermissionsHero extends StatelessWidget {
  const _PermissionsHero({
    required this.grantedCount,
    required this.totalCount,
    required this.allGranted,
  });

  final int grantedCount;
  final int totalCount;
  final bool allGranted;

  @override
  Widget build(BuildContext context) {
    final progress = totalCount == 0 ? 0.0 : grantedCount / totalCount;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1B6E53), Color(0xFF0D3B30)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D3B30).withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -34,
            end: -24,
            child: Container(
              width: 116,
              height: 116,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.goldSoft.withValues(alpha: 0.16),
                  width: 18,
                ),
              ),
            ),
          ),
          PositionedDirectional(
            bottom: -46,
            start: -30,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.teal.withValues(alpha: 0.16),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.goldSoft.withValues(alpha: 0.28),
                      ),
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      color: AppColors.goldSoft,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          allGranted ? 'كل شيء جاهز' : 'خطوة أخيرة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.goldSoft.withValues(alpha: 0.9),
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'جهّز هُمَام لخدمتك',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                allGranted
                    ? 'تم تفعيل كل الأذونات، نتمنى لك رحلة إيمانية نافعة.'
                    : 'أذونات قليلة تساعدنا على تقديم الأذان والمواقيت والذكر العائم بدقة. يمكنك المتابعة وتفعيلها لاحقاً.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.55,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'اكتمل $grantedCount من $totalCount',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${(progress * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.goldSoft,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  valueColor: const AlwaysStoppedAnimation(AppColors.goldSoft),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.isDark,
    required this.title,
    required this.reason,
    required this.icon,
    required this.accentColor,
    required this.isGranted,
    required this.isLoading,
    required this.onGrant,
  });

  final bool isDark;
  final String title;
  final String reason;
  final IconData icon;
  final Color accentColor;
  final bool isGranted;
  final bool isLoading;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final grantedColor = const Color(0xFF2E7D32);
    final activeColor = isGranted ? grantedColor : accentColor;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final surface = isDark ? AppColors.surfaceDark : Colors.white;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isGranted
              ? grantedColor.withValues(alpha: 0.35)
              : (isDark ? AppColors.lineDark : AppColors.line),
          width: isGranted ? 1.3 : 1.0,
        ),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            surface,
            Color.alphaBlend(
              activeColor.withValues(alpha: isDark ? 0.08 : 0.035),
              surface,
            ),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: activeColor.withValues(alpha: isDark ? 0.18 : 0.1),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: activeColor.withValues(alpha: 0.16),
                  ),
                ),
                child: Icon(
                  isGranted ? Icons.check_rounded : icon,
                  size: 21,
                  color: activeColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: onSurface.withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: activeColor.withValues(
                              alpha: isDark ? 0.16 : 0.09,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isGranted
                                    ? Icons.check_circle_rounded
                                    : Icons.pending_outlined,
                                size: 11,
                                color: activeColor,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                isGranted ? 'مفعّل' : 'بانتظارك',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: activeColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isGranted
                          ? 'يعمل الآن ضمن التطبيق'
                          : 'تفعيل اختياري لكنه يحسّن التجربة',
                      style: TextStyle(
                        fontSize: 10,
                        color: onSurface.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: activeColor.withValues(alpha: isDark ? 0.07 : 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: activeColor.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    reason,
                    style: TextStyle(
                      fontSize: 10.8,
                      height: 1.5,
                      color: onSurface.withValues(alpha: 0.62),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!isGranted) ...[
            const SizedBox(height: 9),
            SizedBox(
              height: 38,
              child: FilledButton(
                onPressed: isLoading ? null : onGrant,
                style: FilledButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                child: isLoading
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'تفعيل الآن',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded, size: 17),
                        ],
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

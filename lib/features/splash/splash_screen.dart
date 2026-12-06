import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../onboarding/onboarding_screen.dart';
import '../onboarding/permissions_screen.dart';
import '../onboarding/quick_onboarding_screen.dart';
import '../shell/root_shell.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const _logoProvider = AssetImage('assets/images/splash_emblem.png');

  @override
  void initState() {
    super.initState();
    // بدء الانتقال بسرعة بعد أول رسمة لتفادي التأخير المزعج عند الإقلاع
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startQuickLaunch();
    });
  }

  Future<void> _startQuickLaunch() async {
    // مهلة بصرية سريعة جداً وأنيقة (150ms) لإبراز الشعار دون تعطيل المستخدم
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    await _navigate();
  }

  Future<void> _navigate() async {
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final seenPermissions = prefs.getBool(kPermissionsSeenKey) ?? false;
    final seenOnboarding = prefs.getBool(kOnboardingSeenKey) ?? false;
    if (!mounted) return;
    if (!seenPermissions || !seenOnboarding) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const QuickOnboardingScreen()),
      );
    } else {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, __, ___) => const RootShell(startTour: false),
          transitionDuration: const Duration(milliseconds: 250),
          transitionsBuilder: (_, animation, __, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E4D40),
      body: IslamicPatternBackground(
        color: AppColors.goldSoft,
        opacity: 0.085,
        tileSize: 68,
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.92, end: 1.0),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (context, scale, child) => Transform.scale(
              scale: scale,
              child: child,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 148,
                  height: 148,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.gold.withValues(alpha: 0.22),
                        AppColors.gold.withValues(alpha: 0.04),
                        Colors.transparent,
                      ],
                    ),
                    border: Border.all(
                      color: AppColors.goldSoft.withValues(alpha: 0.3),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 30,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Image(
                    image: _logoProvider,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'هُمَام',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: 38,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: AppColors.goldSoft,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'رفيق المسلم اليومي',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.goldSoft.withValues(alpha: 0.78),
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

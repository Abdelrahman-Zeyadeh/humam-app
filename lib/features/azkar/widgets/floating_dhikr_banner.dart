import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/floating_dhikr_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';

/// كبسولة/بطاقة تفعيل عداد الذكر والتسبيح العائم فوق التطبيقات
class FloatingDhikrBanner extends ConsumerStatefulWidget {
  const FloatingDhikrBanner({
    super.key,
    required this.currentPhrase,
    this.count,
    this.totalCount,
    this.target = 0,
    required this.accent,
    required this.isDark,
  });

  final String currentPhrase;
  final int? count;
  final int? totalCount;
  final int target;
  final Color accent;
  final bool isDark;

  @override
  ConsumerState<FloatingDhikrBanner> createState() =>
      _FloatingDhikrBannerState();
}

class _FloatingDhikrBannerState extends ConsumerState<FloatingDhikrBanner>
    with WidgetsBindingObserver {
  /// طلب تشغيل معلَّق بعد منح إذن "الظهور فوق التطبيقات" — كان المستخدم
  /// يُطلب منه ضغط الزر مرّة ثانية يدوياً بعد العودة من الإعدادات
  /// (بند ٣-١٣).
  bool _pendingEnableAfterPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _pendingEnableAfterPermission) {
      _pendingEnableAfterPermission = false;
      unawaited(_startIfPermitted());
    }
  }

  Future<void> _startIfPermitted() async {
    final granted = await FloatingDhikrService.canDrawOverlays();
    if (!granted || !mounted) return;
    if (ref.read(floatingDhikrProvider)) return;
    await _toggleFloating();
  }

  Future<void> _toggleFloating() async {
    final wasActive = ref.read(floatingDhikrProvider);
    await ref
        .read(floatingDhikrProvider.notifier)
        .toggle(
          dhikrText: widget.currentPhrase,
          count: widget.count,
          totalCount: widget.totalCount,
          target: widget.target,
        );
    if (!mounted) return;
    final activeNow = ref.read(floatingDhikrProvider);
    if (activeNow == wasActive) {
      _showSnack('تعذّر تشغيل عداد الذكر العائم', isError: true);
      return;
    }
    _showSnack(
      activeNow
          ? 'تم تفعيل عداد الذكر العائم على شاشتك'
          : 'تم إيقاف عداد الذكر العائم',
    );
  }

  Future<void> _onTap() async {
    if (ref.read(floatingDhikrProvider)) {
      await _toggleFloating();
      return;
    }

    final hasPerm = await FloatingDhikrService.canDrawOverlays();
    if (!hasPerm) {
      if (!mounted) return;
      final grant = await AppConfirmationDialog.show(
        context,
        title: 'الذكر العائم فوق التطبيقات',
        message: 'لعرض عدّاد التسبيح العائم على شاشة هاتفك أثناء تصفّح التطبيقات الأخرى، يُرجى منح إذن "الظهور فوق التطبيقات الأخرى".',
        icon: Icons.picture_in_picture_alt_rounded,
        iconColor: const Color(0xFFC5A059),
        confirmLabel: 'منح الإذن',
        cancelLabel: 'إلغاء',
      );

      if (grant != true) return;
      _pendingEnableAfterPermission = true;
      await FloatingDhikrService.requestOverlayPermission();
      return;
    }

    await _toggleFloating();
  }

  void _showSnack(String text, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? const Color(0xFFB3261E) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!FloatingDhikrService.isSupported) {
      return const SizedBox.shrink();
    }

    final isFloatingActive = ref.watch(floatingDhikrProvider);
    final accent = widget.accent;
    final isDark = widget.isDark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: isFloatingActive
            ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
            : (isDark ? AppColors.surfaceDark : Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isFloatingActive
                ? accent
                : (isDark ? Colors.white12 : Colors.black12),
            width: isFloatingActive ? 1.5 : 1,
          ),
        ),
        elevation: isDark ? 0 : 0.5,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isFloatingActive
                        ? accent
                        : accent.withValues(alpha: isDark ? 0.2 : 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.picture_in_picture_alt_rounded,
                    color: isFloatingActive ? Colors.white : accent,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'الذكر العائم فوق التطبيقات',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (isFloatingActive) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'نشط الآن',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.green,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isFloatingActive
                            ? 'اضغط للإيقاف • يظهر على الشاشة أثناء التصفح'
                            : 'سبّح أثناء تصفّح التطبيقات الأخرى',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: isFloatingActive,
                  activeTrackColor: accent.withValues(alpha: 0.6),
                  activeThumbColor: accent,
                  onChanged: (_) => _onTap(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

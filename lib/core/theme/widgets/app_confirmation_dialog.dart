import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../app_card.dart';
import '../app_colors.dart';

/// حوار تأكيد زجاجي ملكي موحَّد بتدرجات الزمردي والذهبي.
/// يستبدل حوارات AlertDialog البدائية في كامل التطبيق.
class AppConfirmationDialog extends StatelessWidget {
  const AppConfirmationDialog({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.help_outline_rounded,
    this.iconColor,
    this.confirmLabel = 'تأكيد',
    this.cancelLabel = 'إلغاء',
    this.showCancel = true,
    this.isDestructive = false,
    this.confirmEnabled = true,
    this.onConfirm,
    this.onCancel,
    this.content,
  });

  final String title;
  final String? message;
  final IconData icon;
  final Color? iconColor;
  final String confirmLabel;
  final String cancelLabel;
  final bool showCancel;
  final bool isDestructive;
  final bool confirmEnabled;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final Widget? content;

  static Future<bool?> show(
    BuildContext context, {
    required String title,
    String? message,
    IconData icon = Icons.help_outline_rounded,
    Color? iconColor,
    String confirmLabel = 'تأكيد',
    String cancelLabel = 'إلغاء',
    bool showCancel = true,
    bool isDestructive = false,
    bool confirmEnabled = true,
    Widget? content,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AppConfirmationDialog(
        title: title,
        message: message,
        icon: icon,
        iconColor: iconColor,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        showCancel: showCancel,
        isDestructive: isDestructive,
        confirmEnabled: confirmEnabled,
        content: content,
        onConfirm: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(size.width * 0.88, 380.0);

    final effectiveIconColor = iconColor ??
        (isDestructive
            ? const Color(0xFFE53935)
            : accent);

    final effectiveConfirmBg = isDestructive
        ? const Color(0xFFE53935)
        : accent;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: Container(
          width: dialogWidth,
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          decoration: BoxDecoration(
            color: AppCard.surface(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppCard.border(context).withValues(alpha: isDark ? 0.75 : 0.9),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.12),
                blurRadius: 28,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // الشارة العلوية الدائرية مع الأيقونة
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: effectiveIconColor.withValues(alpha: isDark ? 0.2 : 0.12),
                  border: Border.all(
                    color: effectiveIconColor.withValues(alpha: 0.25),
                    width: 1.5,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 28,
                  color: effectiveIconColor,
                ),
              ),
              const SizedBox(height: 16),

              // العنوان
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AppColors.inkOnDark : AppColors.ink,
                  height: 1.3,
                ),
              ),

              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft,
                  ),
                ),
              ],

              if (content != null) ...[
                const SizedBox(height: 16),
                content!,
              ],

              const SizedBox(height: 24),

              // أزرار الإجراءات
              Row(
                children: [
                  if (showCancel && cancelLabel.isNotEmpty) ...[
                    Expanded(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          foregroundColor: isDark
                              ? AppColors.inkSoftOnDark
                              : AppColors.inkSoft,
                        ),
                        onPressed: onCancel ?? () => Navigator.of(context).pop(false),
                        child: Text(
                          cancelLabel,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: effectiveConfirmBg,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: confirmEnabled
                          ? (onConfirm ?? () => Navigator.of(context).pop(true))
                          : null,
                      child: Text(
                        confirmLabel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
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

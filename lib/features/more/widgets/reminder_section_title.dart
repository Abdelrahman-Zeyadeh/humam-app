import 'package:flutter/material.dart';

/// عنوان قسم رئيسي بشاشة "التذكيرات" — نفس نمط `SectionTitle` بشاشة
/// الإعدادات، بس محلي هون تفادياً لتبعية بين المجلدين.
class ReminderSectionTitle extends StatelessWidget {
  const ReminderSectionTitle(
    this.label, {
    super.key,
    this.icon,
    this.subtitle,
  });
  final String label;
  final IconData? icon;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: accent),
            ),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: onSurface.withValues(alpha: 0.85),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 11,
                      color: onSurface.withValues(alpha: 0.52),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

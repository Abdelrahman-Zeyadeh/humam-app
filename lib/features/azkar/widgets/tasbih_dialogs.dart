import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/tasbih_prefs.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';

/// حوارا شاشة المسبحة (تصفير الدورة/الكل، وإضافة ذكر خاص) بتصميم ملكي موحد.
void showTasbihResetDialog(
  BuildContext context, {
  required VoidCallback onResetCycle,
  required VoidCallback onResetAll,
}) {
  showDialog(
    context: context,
    builder: (ctx) => AppConfirmationDialog(
      title: 'إعادة ضبط المسبحة',
      message: 'هل ترغب في تصفير عداد الدورة الحالية أم تصفير الإجمالي بالكامل؟',
      icon: Icons.refresh_rounded,
      confirmLabel: 'تصفير الكل',
      cancelLabel: 'إلغاء',
      isDestructive: true,
      onConfirm: () {
        Navigator.of(ctx).pop();
        onResetAll();
      },
      content: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              onResetCycle();
            },
            child: const Text('تصفير الدورة الحالية فقط'),
          ),
        ),
      ),
    ),
  );
}

/// حوار "إضافة ذكر خاص" — يضيف صيغة/هدفاً مخصَّصين إلى قائمة التفضيلات
Future<void> showAddCustomDhikrDialog(
  BuildContext context,
  WidgetRef ref, {
  required void Function(String phrase, int goal) onApply,
}) async {
  final phraseCtrl = TextEditingController();
  final goalCtrl = TextEditingController(text: '100');

  try {
    await showDialog(
      context: context,
      builder: (ctx) => AppConfirmationDialog(
        title: 'إضافة ذكر خاص',
        icon: Icons.add_circle_outline_rounded,
        confirmLabel: 'إضافة والبدء',
        cancelLabel: 'إلغاء',
        onConfirm: () async {
          final phrase = phraseCtrl.text.trim();
          final goal = int.tryParse(goalCtrl.text.trim()) ?? 100;
          if (phrase.isNotEmpty) {
            final prefs = ref.read(tasbihPrefsProvider);
            await prefs.addCustomPhrase(phrase);
            onApply(phrase, goal);
            if (ctx.mounted) Navigator.pop(ctx);
          }
        },
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: phraseCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'صيغة الذكر (مثلاً: أستغفر الله العظيم)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: goalCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'العدد المستهدف (مثلاً: 100 أو 33)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  } finally {
    phraseCtrl.dispose();
    goalCtrl.dispose();
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/platform/dnd_service.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../mushaf/mushaf_settings.dart';
import 'settings_section_helpers.dart';

/// قسم "القراءة والتدبر" — يضم تفضيلات وضع عدم الإزعاج أثناء التلاوة،
/// وحجم خط التفسير والأحاديث والترجمة.
class ReadingListeningSection extends ConsumerWidget {
  const ReadingListeningSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('القراءة والتدبر', icon: Icons.menu_book_outlined),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              const _DndWhileReadingTile(),
              Divider(height: 1, color: AppCard.border(context)),
              const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SubHeader('حجم خط التفسير والأحاديث والترجمة وقراءة المصحف مع التفسير'),
                    _TafsirFontSizeSection(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// مفتاح "لا تُزعجني وقت القراءة" — كتم إشعارات الجهاز تلقائياً أثناء فتح
/// المصحف (راجع `DndService`/`MushafScreen.initState`/`dispose`). تفعيله
/// أول مرة يطلب تصريح "الوصول لسياسة الإشعارات" الخاص من المستخدم صراحة
/// (لا رسالة إذن قياسية) — بلا هذا التصريح يبقى المفتاح مفعّلاً بالإعداد
/// لكن الكتم الفعلي لا يحدث أبداً (`DndService.setActive` تفشل بصمت).
class _DndWhileReadingTile extends ConsumerWidget {
  const _DndWhileReadingTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final userPrefs = ref.watch(userPrefsProvider);
    final enabled = userPrefs.dndWhileReadingEnabled;

    return SwitchListTile.adaptive(
      secondary: Icon(Icons.do_not_disturb_on_outlined, color: themeAccent(context)),
      title: const Text('لا تُزعجني وقت القراءة'),
      subtitle: Text(
        'يكتم إشعارات الجهاز تلقائياً أثناء فتح المصحف، ويعيدها فور الخروج',
        style: TextStyle(fontSize: 11.5, color: onSurface.withValues(alpha: 0.6)),
      ),
      value: enabled,
      onChanged: (v) async {
        if (v) {
          final granted = await DndService.isPolicyAccessGranted();
          if (!granted) {
            if (!context.mounted) return;
            final proceed = await AppConfirmationDialog.show(
              context,
              title: 'وضع الخشوع أثناء القراءة',
              message:
                  'لكتم إشعارات الهاتف مؤقتاً طوال وجودك داخل المصحف الشريف وإعادتها فور خروجك تلقائياً، يحتاج أندرويد إذناً خاصاً يسمى "الوصول لسياسة الإشعارات".\n\nسننقلك الآن للإعدادات، اختر تطبيق "هُمَام" وفعّل المفتاح.',
              icon: Icons.do_not_disturb_on_rounded,
              confirmLabel: 'الانتقال للإعدادات',
              cancelLabel: 'لاحقاً',
            );
            if (proceed == true) {
              await DndService.openPolicyAccessSettings();
            }
            // ما نفعّل الإعداد قبل رجوع المستخدم من الإعدادات وتأكيد الإذن
            // فعلياً — يبقى المفتاح مطفياً هون بانتظار محاولة تفعيل تالية.
            return;
          }
        }
        await ref.read(userPrefsProvider).setDndWhileReadingEnabled(v);
      },
    );
  }
}

/// شريحة انزلاق دقيقة لحجم خط التفسير والأحاديث والترجمة (وقرآن "قراءة مع
/// التفسير") مع معاينة حية — راجع توثيق `TafsirFontSizeNotifier`.
class _TafsirFontSizeSection extends ConsumerWidget {
  const _TafsirFontSizeSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontSize = ref.watch(tafsirFontSizeProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'أ',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
            Expanded(
              child: Slider(
                value: fontSize,
                min: 13.0,
                max: 34.0,
                divisions: 21,
                label: '${toArabicDigits(fontSize.toInt())} نقطة',
                activeColor: themeAccent(context),
                onChanged: (v) =>
                    ref.read(tafsirFontSizeProvider.notifier).setSize(v),
              ),
            ),
            Text(
              'أ',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: onSurface.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppCard.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'معاينة نص التفسير والحديث (${toArabicDigits(fontSize.toInt())} نقطة):',
                style: TextStyle(
                  fontSize: 11,
                  color: onSurface.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '﴿إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ﴾ أي: نخصّك وحدك بالعبادة ونستعين بك وحدك في جميع أمورنا.',
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1.6,
                  color: onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

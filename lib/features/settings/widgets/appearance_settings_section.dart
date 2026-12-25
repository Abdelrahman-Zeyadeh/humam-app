import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/text/time_format.dart';
import '../../../core/theme/app_accent_colors.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/mushaf_palettes.dart';
import '../../mushaf/font_download_screen.dart';
import '../../mushaf/font_download_service.dart';
import '../../mushaf/mushaf_page_provider.dart';
import '../../mushaf/mushaf_settings.dart';
import 'settings_section_helpers.dart';

const Map<ThemeMode, String> _kThemeLabels = {
  ThemeMode.system: 'حسب النظام',
  ThemeMode.light: 'فاتح',
  ThemeMode.dark: 'داكن',
};

/// قسم "المظهر والألوان" — وضع المظهر، لون تمييز التطبيق، ألوان صفحة
/// المصحف، طبعة خط المصحف، وحجم خط الصفحة. استُخرج من `settings_screen.dart`
/// أثناء تفكيكه بلا أي تغيير سلوكي.
class AppearanceSettingsSection extends ConsumerWidget {
  const AppearanceSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('المظهر والألوان', icon: Icons.palette_outlined),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SubHeader('وضع المظهر (فاتح / داكن)'),
              SegmentedButton<ThemeMode>(
                segments: [
                  for (final mode in ThemeMode.values)
                    ButtonSegment(
                      value: mode,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(_kThemeLabels[mode]!),
                      ),
                    ),
                ],
                selected: {themeMode},
                onSelectionChanged: (s) =>
                    ref.read(themeModeProvider.notifier).set(s.first),
              ),
              if (themeMode != ThemeMode.light) ...[
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'الوضع الليلي الصافي (AMOLED Black)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'خلفية سوداء نقية بالكامل لتوفير البطارية وإراحة العين',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: ref.watch(amoledDarkModeProvider),
                  onChanged: (val) =>
                      ref.read(amoledDarkModeProvider.notifier).set(val),
                ),
              ],
              const Divider(height: 24),
              const SubHeader('سمة وألوان التطبيق'),
              const _AccentThemeSelector(),
              const Divider(height: 24),
              const SubHeader('لون خلفية ونصوص صفحة المصحف'),
              const _MushafColorSection(),
              const Divider(height: 24),
              const SubHeader('حجم نصوص التطبيق العامة'),
              const _GlobalTextScaleSelector(),
              const Divider(height: 24),
              const SubHeader('نظام الأرقام في الواجهة'),
              const _NumeralStyleSelector(),
              const Divider(height: 24),
              const SubHeader('طبعة خط المصحف'),
              const _MushafFontEditionSection(),
              const Divider(height: 24),
              const SubHeader('حجم خط صفحة المصحف'),
              const _TextSizeSlider(),
            ],
          ),
        ),
      ],
    );
  }
}

class _AccentThemeSelector extends ConsumerWidget {
  const _AccentThemeSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(accentColorVersionProvider);
    final selectedId = ref.read(userPrefsProvider).accentColorId;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        for (var i = 0; i < kAppAccentColors.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                await ref
                    .read(userPrefsProvider)
                    .setAccentColorId(kAppAccentColors[i].id);
                ref.read(accentColorVersionProvider.notifier).bump();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  color: selectedId == kAppAccentColors[i].id
                      ? kAppAccentColors[i].color.withValues(alpha: isDark ? 0.18 : 0.1)
                      : (isDark ? AppColors.surface2Dark : AppColors.paper2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selectedId == kAppAccentColors[i].id
                        ? kAppAccentColors[i].color
                        : AppCard.border(context),
                    width: selectedId == kAppAccentColors[i].id ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: kAppAccentColors[i].color,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        kAppAccentColors[i].id == 'emerald'
                            ? 'الزمرد الأندلسي'
                            : 'الذهب العتيق',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selectedId == kAppAccentColors[i].id
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _GlobalTextScaleSelector extends ConsumerWidget {
  const _GlobalTextScaleSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appTextScaleProvider);
    return SegmentedButton<AppTextScale>(
      segments: [
        for (final scale in AppTextScale.values)
          ButtonSegment(
            value: scale,
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                scale.label,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
      ],
      selected: {current},
      onSelectionChanged: (s) =>
          ref.read(appTextScaleProvider.notifier).set(s.first),
    );
  }
}


/// شبكة لوحات ألوان صفحة المصحف — لوحات جاهزة (راجع `mushaf_palettes.dart`)
/// لا منتقي ألوان حرّ، بطلب صاحب المشروع "شو الأفضل" لقسم "ألوان" (توصية:
/// تصاميم متحفّظة تحافظ على الهوية البصرية بدل أي تركيبة تكسرها). كل بطاقة
/// معاينة صغيرة بلونَي الخلفية/النص الفعليين للوحة بوضع العرض الحالي
/// (فاتح/داكن)، فتحاكي شكل صفحة المصحف الحقيقي قبل الاختيار.
class _MushafColorSection extends ConsumerWidget {
  const _MushafColorSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(mushafPaletteVersionProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selected = ref.read(userPrefsProvider).mushafPaletteId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // صف واحد ثابت لجميع ألوان المصحف الأربعة حتى لا ينكسر أحدها لسطر ثانٍ
        Row(
          children: [
            for (final palette in kMushafPalettes)
              Expanded(
                child: _PaletteSwatch(
                  palette: palette,
                  isDark: isDark,
                  isSelected: palette.id == selected,
                  onTap: () async {
                    final prefs = ref.read(userPrefsProvider);
                    final prevId = prefs.mushafPaletteId;
                    await prefs.setMushafPaletteId(palette.id);
                    if (palette.id == 'amoled') {
                      await prefs.setMushafNightMode('on');
                      ref.read(amoledDarkModeProvider.notifier).set(true);
                      if (ref.read(themeModeProvider) == ThemeMode.light) {
                        ref
                            .read(themeModeProvider.notifier)
                            .set(ThemeMode.dark);
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              'تم تفعيل الوضع الليلي الأسود الصافي (AMOLED)',
                            ),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      }
                    } else if (prevId == 'amoled' &&
                        prefs.mushafNightMode == 'on') {
                      await prefs.setMushafNightMode('auto');
                    }
                    ref.read(mushafPaletteVersionProvider.notifier).bump();
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const _MushafNightModeSection(),
      ],
    );
  }
}

/// إعداد "المصحف الليلي" — قلب ألوان صفحة المصحف كاملة (راجع
/// `mushaf_page_widget.dart`)، بثلاث حالات: تلقائي (يتبع وضع الثيم العام
/// المظلم)، مفعَّل دائماً، معطَّل دائماً.
class _MushafNightModeSection extends ConsumerWidget {
  const _MushafNightModeSection();

  static const _options = [
    (value: 'auto', label: 'تلقائي', icon: Icons.brightness_auto_outlined),
    (value: 'on', label: 'مفعَّل دائماً', icon: Icons.dark_mode_outlined),
    (value: 'off', label: 'معطَّل دائماً', icon: Icons.light_mode_outlined),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(mushafPaletteVersionProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final selected = ref.read(userPrefsProvider).mushafNightMode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'المصحف الليلي',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: onSurface,
          ),
        ),
        const SizedBox(height: 8),
        // بطلب صاحب المشروع "خلي الخيارات الثلاث جنب بعض" — صفّ واحد بالثلاث
        // خيارات (بدل `Wrap` اللي كان يلفّ الخيار الثالث لسطر ثانٍ بأسماء
        // أطول)، كل خيار موسَّع بالتساوي (`Expanded`) فلا حاجة لتقصير الاسم.
        Row(
          children: [
            for (final option in _options) ...[
              if (option != _options.first) const SizedBox(width: 6),
              Expanded(
                child: ChoiceChip(
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      option.label,
                      maxLines: 1,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                  avatar: Icon(option.icon, size: 15),
                  selected: selected == option.value,
                  showCheckmark: false,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                  onSelected: (_) async {
                    await ref
                        .read(userPrefsProvider)
                        .setMushafNightMode(option.value);
                    ref.read(mushafPaletteVersionProvider.notifier).bump();
                  },
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// دائرة لونية مملوءة بخلفية اللوحة + اسمها تحتها — بطلب صاحب المشروع
/// "خلي شكل الاعدادات هيك" (تصميم مرجعي: دوائر ألوان مباشرة، لا بطاقة
/// معاينة صفحة). حلقة ذهبية حول الدائرة المختارة بدل تأطير الصندوق كاملاً.
class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.palette,
    required this.isDark,
    required this.isSelected,
    required this.onTap,
  });
  final MushafColorPalette palette;
  final bool isDark;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final previewBg = palette.id == 'amoled' ? palette.bgDark : palette.bgLight;
    final previewFg = palette.id == 'amoled' ? palette.fgDark : palette.fgLight;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: previewBg,
                border: Border.all(
                  color: isSelected
                      ? themeAccent(context)
                      : (isDark ? AppColors.lineDark : AppColors.line),
                  width: isSelected ? 3 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: isSelected
                  ? Icon(Icons.check_rounded, size: 18, color: previewFg)
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              palette.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? themeAccent(context)
                    : onSurface.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MushafFontEditionSection extends ConsumerWidget {
  const _MushafFontEditionSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(mushafFontEditionProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // بطاقات معاينة واختيار طبعة المصحف مباشرة (بدون SegmentedButton ممدّد)
        Row(
          children: [
            for (final edition in MushafFontEdition.values)
              Expanded(
                child: _FontEditionPreviewCard(
                  edition: edition,
                  isSelected: edition == current,
                  onTap: () =>
                      ref.read(mushafFontEditionProvider.notifier).set(edition),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Consumer(
          builder: (context, ref, _) {
            final (first, last) = downloadableRangeFor(current);
            final total = last - first + 1;
            final countAsync = ref.watch(fontDownloadedCountProvider(current));
            final downloaded = countAsync.value ?? 0;
            final isAllDone = downloaded >= total;

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: themeAccent(context).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: themeAccent(context).withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Icon(
                    isAllDone ? Icons.check_circle_outline : Icons.download_outlined,
                    size: 18,
                    color: isAllDone ? AppColors.tealDeep : themeAccent(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isAllDone
                          ? '${current.label} — مكتملة التحميل (${toArabicDigits(downloaded)}/${toArabicDigits(total)})'
                          : current == MushafFontEdition.v2
                              ? 'مضمّن ١–٥٠ محلياً + محمّل ${toArabicDigits(downloaded)} من ${toArabicDigits(total)} صفحة'
                              : 'المحمّل من هذه الطبعة: ${toArabicDigits(downloaded)} من ${toArabicDigits(total)} صفحة',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => FontDownloadScreen(edition: current)),
                    ),
                    child: Text(
                      isAllDone ? 'إدارة' : 'تنزيل الباقي',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: themeAccent(context),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _FontEditionPreviewCard extends ConsumerWidget {
  const _FontEditionPreviewCard({
    required this.edition,
    required this.isSelected,
    required this.onTap,
  });
  final MushafFontEdition edition;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final previewAsync = ref.watch(mushafEditionPreviewProvider(edition));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: isDark ? 0.16 : 0.08)
              : Colors.transparent,
          border: Border.all(
            color: isSelected ? accent : AppCard.border(context),
            width: isSelected ? 1.8 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 44,
              child: Center(
                child: previewAsync.when(
                  data: (p) => FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      p.text,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(fontFamily: p.fontFamily, fontSize: 22),
                    ),
                  ),
                  loading: () => const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  error: (_, __) => Text(
                    'بِسْمِ اللَّهِ',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'AmiriQuran',
                      fontSize: 17,
                      color: isDark ? Colors.white60 : AppColors.inkSoft,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isSelected) ...[
                  Icon(Icons.check_circle_rounded, size: 12, color: accent),
                  const SizedBox(width: 3),
                ],
                Flexible(
                  child: Text(
                    edition.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected
                          ? accent
                          : (isDark ? AppColors.inkSoftOnDark : AppColors.inkSoft),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Consumer(
              builder: (context, ref, _) {
                final countAsync = ref.watch(fontDownloadedCountProvider(edition));
                final (first, last) = downloadableRangeFor(edition);
                final total = last - first + 1;
                final count = countAsync.value ?? 0;
                final isComplete = count >= total;
                final countText = edition == MushafFontEdition.v2
                    ? 'مضمّن ٥٠ + ${toArabicDigits(count)}/${toArabicDigits(total)}'
                    : '${toArabicDigits(count)}/${toArabicDigits(total)}';
                return Text(
                  countText,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: isComplete
                        ? (isDark ? AppColors.greenOnDark : AppColors.green)
                        : (isDark ? AppColors.inkSoftOnDark : AppColors.inkFaint),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// شريحة انزلاق لحجم خط المصحف (٥ درجات، راجع `MushafTextSize`) — بدل
/// `SegmentedButton`، بطلب صاحب المشروع "زبط شكل حجم الخط" (تصميم مرجعي:
/// شريحة بحرف "نص" صغير بطرف وكبير بالآخر). عدد الدرجات مأخوذ من
/// `MushafTextSize.values.length` مباشرة — تكبر الشريحة تلقائياً لو زادت
/// الدرجات لاحقاً بلا تعديل هون. الانزلاق نفسه دوري عبر `cycle()` (لا
/// اختيار مباشر بالتصميم الأصلي) — يكرّرها حتى يصل الدرجة المطلوبة.
class _NumeralStyleSelector extends ConsumerWidget {
  const _NumeralStyleSelector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(numeralStyleProvider);
    return SegmentedButton<AppNumeralStyle>(
      segments: const [
        ButtonSegment(
          value: AppNumeralStyle.western,
          label: Text('غربية (0-9)'),
        ),
        ButtonSegment(
          value: AppNumeralStyle.eastern,
          label: Text('مشرقية (٠-٩)'),
        ),
      ],
      selected: {current},
      onSelectionChanged: (s) =>
          ref.read(numeralStyleProvider.notifier).set(s.first),
    );
  }
}

class _TextSizeSlider extends ConsumerWidget {
  const _TextSizeSlider();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textSize = ref.watch(mushafTextSizeProvider);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final index = MushafTextSize.values.indexOf(textSize).toDouble();

    return Row(
      children: [
        Text(
          'نص',
          style: TextStyle(
            fontSize: 12,
            color: onSurface.withValues(alpha: 0.6),
          ),
        ),
        Expanded(
          child: Slider(
            value: index,
            min: 0,
            max: (MushafTextSize.values.length - 1).toDouble(),
            divisions: MushafTextSize.values.length - 1,
            activeColor: themeAccent(context),
            onChanged: (v) {
              final target = MushafTextSize.values[v.round()];
              var current = ref.read(mushafTextSizeProvider);
              for (var step = 0;
                  step < MushafTextSize.values.length && current != target;
                  step++) {
                ref.read(mushafTextSizeProvider.notifier).cycle();
                current = ref.read(mushafTextSizeProvider);
              }
            },
          ),
        ),
        Text(
          'نص',
          style: TextStyle(
            fontSize: 20,
            color: onSurface.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_colors.dart';
import '../prayer_location_controller.dart';
import '../prayer_method_defaults.dart';
import '../prayer_times_service.dart';

/// مفتاح SharedPreferences لحفظ أن المستخدم اعتمد طريقة الحساب من نافذة
/// أول تشغيل — النافذة لا تظهر مرة أخرى بعدها.
const String kPrayerCalcMethodConfirmedKey = 'prayer_calc_method_confirmed_v1';

/// نافذة اختيار طريقة حساب المواقيت. تقترح الطريقة الأنسب حسب بلد الموقع
/// المحفوظ وتشرح سبب الاختلاف بين الطرق، ثم تحفظ الاختيار (أو الإبقاء على
/// الافتراضي) وتضع علامة "تم الاعتماد".
///
/// [initialKey]: الطريقة المحدَّدة مسبقاً في القائمة. تُمرَّر من شاشة
/// المواقيت عند الفتح من الإعدادات (`prefs.calculationMethod`) حتى لا تعود
/// القائمة للطريقة "المقترحة" وتُظهر للمستخدم أنه غيّر اختياره خطأً. إن لم
/// تُمرَّر (أول تشغيل) نستخدم الطريقة المقترحة لموقع المستخدم.
Future<void> showPrayerCalculationMethodDialog(
  BuildContext context,
  WidgetRef ref,
  LocationPrefs prefs, {
  String? initialKey,
}) async {
  final suggestedKey =
      initialKey ?? defaultCalculationMethodFor(cityName: prefs.cityName);
  final selectedKey = await showDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _CalculationMethodDialog(suggestedKey: suggestedKey),
  );

  await ref
      .read(sharedPreferencesProvider)
      .setBool(kPrayerCalcMethodConfirmedKey, true);

  if (selectedKey != null && selectedKey != prefs.calculationMethod) {
    ref
        .read(locationControllerProvider.notifier)
        .setCalculationMethod(selectedKey);
  }
}

class _CalculationMethodDialog extends StatefulWidget {
  const _CalculationMethodDialog({required this.suggestedKey});

  final String suggestedKey;

  @override
  State<_CalculationMethodDialog> createState() =>
      _CalculationMethodDialogState();
}

class _CalculationMethodDialogState extends State<_CalculationMethodDialog> {
  late String _selectedKey = widget.suggestedKey;

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    // ارتفاع القائمة يُحسب من المساحة الفعلية المتبقية بعد الترويسة والشرح
    // والأزرار (~296px إجمالاً) — ارتفاع ثابت 42% من الشاشة كان يتجاوز
    // النافذة بالأفقية/الخط المكبَّر فتنهار. القائمة وحدها هي التي تُمرَّر
    // فيبقى زر الاعتماد ظاهراً دائماً، والغلاف القابل للتمرير احتياط للشاشات
    // القصيرة جداً فقط.
    final listHeight = (media.size.height - media.padding.vertical - 296)
        .clamp(96.0, 360.0)
        .toDouble();

    return PopScope(
      canPop: true,
      child: Dialog(
        backgroundColor: isDark ? const Color(0xFF141F1C) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ترويسة أندلسية راقية
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [const Color(0xFF1B8A72), const Color(0xFF0D5E4D)]
                            : [AppColors.tealDeep, const Color(0xFF125647)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.tealDeep.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.mosque_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'طريقة حساب المواقيت',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'الهيئات الفلكية ودور الإفتاء المعتمدة',
                          style: TextStyle(
                            fontSize: 11,
                            color: onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Text(
                'تختلف معايير درجات زاويتي الفجر والعشاء بين الهيئات الإسلامية الرسمية، لذا اخترنا لك الهيئة الأنسب لموقعك الجغرافي ويمكنك تخصيصها بما يتطابق مع تقويم مسجدك المحلي.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: onSurface.withValues(alpha: 0.75),
                ),
              ),
              const SizedBox(height: 12),

              // قائمة الهيئات بتصميم بطاقات إسلامية فخمة
              SizedBox(
                height: listHeight,
                child: ListView.separated(
                  itemCount: kCalculationMethods.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final method = kCalculationMethods[i];
                    final isSelected = method.key == _selectedKey;

                    return Material(
                      color: isSelected
                          ? (isDark
                              ? AppColors.tealDeep.withValues(alpha: 0.25)
                              : const Color(0xFFE4F4EE))
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : const Color(0xFFF7F5F0)),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selectedKey = method.key),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? (isDark
                                      ? AppColors.goldOnDark
                                      : AppColors.tealDeep)
                                  : (isDark
                                      ? AppColors.lineDark
                                      : AppColors.line),
                              width: isSelected ? 1.4 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 19,
                                color: isSelected
                                    ? (isDark
                                        ? AppColors.goldOnDark
                                        : AppColors.tealDeep)
                                    : onSurface.withValues(alpha: 0.35),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  method.nameAr,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isSelected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: isSelected
                                        ? (isDark
                                            ? Colors.white
                                            : AppColors.tealDeep)
                                        : onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // زر الاعتماد
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      isDark ? const Color(0xFF1B8A72) : AppColors.tealDeep,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(_selectedKey),
                child: const Text(
                  'اعتماد وحفظ الطريقة',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'لاحقًا — يمكنك تغييرها من إعدادات المواقيت',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

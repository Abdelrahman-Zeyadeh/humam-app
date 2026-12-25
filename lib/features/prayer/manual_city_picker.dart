import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/location_prefs.dart';
import '../../core/theme/app_colors.dart';
import 'manual_cities.dart';
import 'prayer_location_controller.dart';
import 'widgets/calculation_method_dialog.dart';

/// يفتح ورقة اختيار مدينة يدوياً ثم يضبطها ويعيد جدولة الأذان — بديل كامل
/// عن GPS لمن رفض إذن الموقع (بند ٢-٣ من `FIX_PLAN.md`).
Future<void> showManualCityPicker(BuildContext context, WidgetRef ref) async {
  final selected = await showModalBottomSheet<ManualCity>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _ManualCitySheet(
      currentCityName: ref.read(locationPrefsProvider).cityName,
    ),
  );
  if (selected == null) return;

  await ref.read(locationControllerProvider.notifier).useManualCity(selected);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('تم ضبط الموقع على ${selected.nameAr}'),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// ورقة خيارات سريعة لتغيير موقع مواقيت الصلاة (GPS أو مدينة يدوية أو طريقة الحساب).
Future<void> showPrayerLocationOptionsSheet(
  BuildContext context,
  WidgetRef ref,
  LocationPrefs prefs,
) async {
  final currentCity = prefs.cityName ?? 'غير محدد';
  final accent = themeAccent(context);
  final onSurface = Theme.of(context).colorScheme.onSurface;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      // ``SingleChildScrollView``: أربعة خيارات + العنوان تتجاوز ارتفاع الشاشة
      // بالوضع الأفقي أو مع تكبير الخط فتنهار بـoverflow بدونه.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.location_on_rounded, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'تحديد موقع مواقيت الصلاة',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'الموقع الحالي: $currentCity',
                        style: TextStyle(
                          fontSize: 12,
                          color: onSurface.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: Icon(Icons.my_location_rounded, color: accent),
              title: const Text(
                'تحديث الموقع تلقائياً (GPS)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'يقرأ إحداثياتك الحالية ويحدّث اسم المنطقة والمواقيت',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                Navigator.of(ctx).pop();
                await ref.read(locationControllerProvider.notifier).useGps();
                if (!context.mounted) return;
                final locState = ref.read(locationControllerProvider);
                if (locState.hasError) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        locState.error.toString().replaceFirst(
                              'Bad state: ',
                              '',
                            ),
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                } else {
                  final updatedCity =
                      ref.read(locationPrefsProvider).cityName ??
                          'موقعك الحالي';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('تم تحديث الموقع إلى $updatedCity'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 6),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: Icon(Icons.location_city_rounded, color: accent),
              title: const Text(
                'اختيار المدينة أو المنطقة يدوياً',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'تغيير المنطقة من قائمة المدن بدون الحاجة لـ GPS',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(ctx).pop();
                showManualCityPicker(context, ref);
              },
            ),
            const SizedBox(height: 6),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: Icon(Icons.tune_rounded, color: accent),
              title: const Text(
                'طريقة حساب المواقيت',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'أم القرى، رابطة العالم الإسلامي، المصرية، وغيرها',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(ctx).pop();
                showPrayerCalculationMethodDialog(
                  context,
                  ref,
                  prefs,
                  initialKey: prefs.calculationMethod,
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _ManualCitySheet extends StatefulWidget {
  const _ManualCitySheet({this.currentCityName});

  final String? currentCityName;

  @override
  State<_ManualCitySheet> createState() => _ManualCitySheetState();
}

class _ManualCitySheetState extends State<_ManualCitySheet> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<ManualCity> get _filtered {
    final query = _search.text.trim();
    if (query.isEmpty) return kManualCities;
    return kManualCities
        .where(
          (c) =>
              c.nameAr.contains(query) ||
              c.countryAr.contains(query) ||
              c.nameAr.replaceAll('ال', '').contains(query),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(
                  children: [
                    Icon(Icons.location_city, color: themeAccent(context)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'اختر مدينتك يدوياً',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم المدينة أو الدولة',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: _filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'لا توجد مدينة مطابقة',
                            style: TextStyle(
                              color: onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final city = _filtered[index];
                          final isCurrent =
                              city.nameAr == widget.currentCityName;
                          return ListTile(
                            leading: Icon(
                              isCurrent
                                  ? Icons.check_circle
                                  : Icons.location_on_outlined,
                              color: isCurrent
                                  ? themeAccent(context)
                                  : onSurface.withValues(alpha: 0.5),
                            ),
                            title: Text(
                              city.nameAr,
                              style: TextStyle(
                                fontWeight: isCurrent
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              city.countryAr,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                            onTap: () => Navigator.of(context).pop(city),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

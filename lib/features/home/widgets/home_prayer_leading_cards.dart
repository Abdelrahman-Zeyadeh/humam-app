import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_accent_colors.dart';
import '../../../core/theme/app_colors.dart';
import '../../prayer/manual_city_picker.dart';
import '../../prayer/prayer_location_controller.dart';

/// بطاقة "بلا موقع بعد" — **بنفس هوية `PrayerCountdownCard` اللونية
/// تماماً** (تدرّج `accent.primaryLight/primaryDark` + نص أبيض/ذهبي فاتح)
/// عمداً لا بطاقة بيضاء عادية. قبل هالتعديل كانت بيضاء (`homeCardSurface`)
/// بينما البطاقة الحقيقية بعد تحديد الموقع كحلي/بلون التمييز — يعني
/// المستخدم يشوف "ومضة بيضاء" ثم تنقلب أزرق فجأة أول ما يحدَّد الموقع.
/// هلق الانتقال بلا قفزة لونية محسوسة، بس المحتوى يتبدّل. استُخرجت من
/// `home_screen.dart` أثناء تفكيك الملف بلا أي تغيير سلوكي.
class NoLocationPrayerCard extends ConsumerWidget {
  const NoLocationPrayerCard({super.key, this.footer});
  final Widget? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(accentColorVersionProvider);
    final accent = appAccentColorById(
      ref.read(userPrefsProvider).accentColorId,
    );

    return Card(
      color: accent.primaryDark,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: themeAccent(context).withValues(alpha: 0.35)),
      ),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [accent.primaryLight, accent.primaryDark],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () =>
                    ref.read(locationControllerProvider.notifier).useGps(),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.location_on_outlined,
                        color: AppColors.goldSoft,
                        size: 17,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'مواقيت الصلاة بحسب موقعك',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'اضغط لتحديد موقعك تلقائياً وعرض أوقات الأذان والقبلة',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.my_location,
                      color: AppColors.goldSoft,
                      size: 20,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.goldSoft,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    ),
                    icon: const Icon(Icons.location_city_rounded, size: 16),
                    label: const Text(
                      'أو اختر مدينتك يدوياً',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => showManualCityPicker(context, ref),
                  ),
                ],
              ),
              if (footer != null) ...[
                const SizedBox(height: 4),
                Divider(color: Colors.white.withValues(alpha: 0.14), height: 1),
                const SizedBox(height: 8),
                footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

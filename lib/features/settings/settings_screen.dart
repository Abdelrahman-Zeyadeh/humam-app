import 'package:flutter/material.dart';

import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';
import '../onboarding/app_catalog_screen.dart';
import 'storage_management_sheet.dart';
import 'widgets/account_data_section.dart';
import 'widgets/appearance_settings_section.dart';
import 'widgets/prayer_reminders_section.dart';
import 'widgets/privacy_settings_section.dart';
import 'widgets/reading_listening_section.dart';

/// الإعدادات بتصميم أندلسي هادئ ومنظّم — مع إبراز «إدارة التخزين» و«دليل التطبيق» في الأعلى.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final green = isDark ? AppColors.greenOnDark : AppColors.green;
    final gold = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

    return Scaffold(
      appBar: const GradientAppBar(
        title: 'الإعدادات',
        centerTitle: true,
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            // شريط وصول سريع ظاهر مباشرة لإدارة التخزين (الحافظة/المساحة) ودليل التطبيق
            Row(
              children: [
                Expanded(
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    borderRadius: 16,
                    onTap: () => StorageManagementSheet.show(context),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: green.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.storage_rounded,
                            size: 19,
                            color: green,
                          ),
                        ),
                        const SizedBox(width: 9),
                        const Expanded(
                          child: Text(
                            'التخزين\nوالمساحة',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    borderRadius: 16,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AppCatalogScreen(),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: gold.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.menu_book_outlined,
                            size: 19,
                            color: gold,
                          ),
                        ),
                        const SizedBox(width: 9),
                        const Expanded(
                          child: Text(
                            'دليل التطبيق\nومميزاته',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const AppearanceSettingsSection(),
            const SizedBox(height: 18),
            const ReadingListeningSection(),
            const SizedBox(height: 18),
            const PrayerRemindersSection(),
            const SizedBox(height: 18),
            const AccountDataSection(),
            const SizedBox(height: 18),
            const PrivacySettingsSection(),
          ],
        ),
      ),
    );
  }
}

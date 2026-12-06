import 'package:flutter/material.dart';

import '../../core/theme/app_card.dart';
import '../../core/theme/islamic_pattern.dart';
import 'widgets/account_data_section.dart';
import 'widgets/appearance_settings_section.dart';
import 'widgets/prayer_reminders_section.dart';
import 'widgets/privacy_settings_section.dart';
import 'widgets/reading_listening_section.dart';

/// الإعدادات: تجميع تفضيلات عامة مبعثرة سابقاً بين شاشات مختلفة
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: GradientAppBar(
        title: 'الإعدادات',
        centerTitle: true,
        colors: isDark
            ? const [Color(0xFF132E27), Color(0xFF0B1915)]
            : const [Color(0xFF135B4C), Color(0xFF0A3A2F)],
      ),
      body: IslamicPatternBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
          children: const [
            AppearanceSettingsSection(),
            SizedBox(height: 20),
            ReadingListeningSection(),
            SizedBox(height: 20),
            PrayerRemindersSection(),
            SizedBox(height: 20),
            AccountDataSection(),
            SizedBox(height: 20),
            PrivacySettingsSection(),
          ],
        ),
      ),
    );
  }
}

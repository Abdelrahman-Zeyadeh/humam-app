import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../prayer/adhan_voices.dart';
import '../../prayer/manual_city_picker.dart';
import '../../prayer/prayer_location_controller.dart';
import '../../prayer/widgets/prayer_voice_picker_sheet.dart';
import 'settings_section_helpers.dart';

class _AdhanVoiceSection extends ConsumerWidget {
  const _AdhanVoiceSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(adhanVoiceVersionProvider);
    final currentVoice = adhanVoiceById(
      ref.read(userPrefsProvider).adhanVoiceId,
    );
    final prefs = ref.watch(locationPrefsProvider);

    return ListTile(
      leading: Icon(
        Icons.record_voice_over_outlined,
        color: themeAccent(context),
      ),
      title: const Text('صوت الأذان (المؤذن)'),
      subtitle: Text(
        currentVoice.label,
        style: TextStyle(
          color: themeAccent(context),
          fontWeight: FontWeight.w700,
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showGlobalAdhanVoicePicker(context, ref, prefs),
    );
  }
}

/// قسم «الصلاة والأذان» — يضم الموقع والمؤذن فقط.
/// خيارات الصامت التلقائي وقت الصلاة والعذر الشرعي موجودة داخل شاشة الصلاة،
/// وتذكيرات التطبيق في «أدواتي» / الإشعارات منعاً للتكرار.
class PrayerRemindersSection extends StatelessWidget {
  const PrayerRemindersSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('الصلاة والأذان', icon: Icons.mosque_outlined),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              const _PrayerLocationRow(),
              Divider(height: 1, color: AppCard.border(context)),
              const _AdhanVoiceSection(),
            ],
          ),
        ),
      ],
    );
  }
}

class _PrayerLocationRow extends ConsumerWidget {
  const _PrayerLocationRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(locationVersionProvider);
    final prefs = ref.watch(locationPrefsProvider);
    final city = prefs.cityName?.isNotEmpty == true
        ? prefs.cityName!
        : 'غير محدد (اضغط للاختيار)';

    return ListTile(
      leading: Icon(
        Icons.location_on_outlined,
        color: themeAccent(context),
      ),
      title: const Text('موقع مواقيت الصلاة'),
      subtitle: Text(
        city,
        style: TextStyle(
          color: themeAccent(context),
          fontWeight: FontWeight.w700,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => showPrayerLocationOptionsSheet(context, ref, prefs),
    );
  }
}

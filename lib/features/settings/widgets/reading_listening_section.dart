import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/network_policy.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import 'settings_section_helpers.dart';

/// قسم «التنزيل والشبكة» — نُقلت خيارات «لا تُزعجني وقت القراءة» إلى قائمة
/// المصحف نفسه و«حجم خط التفسير» إلى شاشات التفسير مباشرة لمنع التكرار.
class ReadingListeningSection extends ConsumerWidget {
  const ReadingListeningSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle('التنزيل والشبكة', icon: Icons.wifi_rounded),
        AppCard(
          padding: EdgeInsets.zero,
          child: _WifiOnlyDownloadsTile(),
        ),
      ],
    );
  }
}

class _WifiOnlyDownloadsTile extends ConsumerWidget {
  const _WifiOnlyDownloadsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final wifiOnly = ref.watch(wifiOnlyDownloadsProvider);
    return SwitchListTile.adaptive(
      secondary: Icon(Icons.wifi_rounded, color: themeAccent(context)),
      title: const Text('التنزيل عبر Wi-Fi فقط'),
      subtitle: Text(
        'يمنع استهلاك بيانات الهاتف عند تنزيل الخطوط والتلاوات والكتب والتفاسير',
        style: TextStyle(
          fontSize: 11.5,
          color: onSurface.withValues(alpha: 0.6),
        ),
      ),
      value: wifiOnly,
      onChanged: (v) => ref.read(wifiOnlyDownloadsProvider.notifier).set(v),
    );
  }
}

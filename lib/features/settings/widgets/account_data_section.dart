import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/auth_dialog.dart';
import '../../auth/cloud_sync_service.dart';
import '../../auth/sync_status_indicator.dart';
import '../../onboarding/onboarding_screen.dart';
import '../about_screen.dart';
import 'settings_section_helpers.dart';

/// قسم «الحساب والبيانات» — المزامنة السحابية التلقائية فقط (دون تصدير/استيراد
/// ملفات يدوية بناءً على طلب المستخدم) + الجولة التعريفية + عن التطبيق.
class AccountDataSection extends ConsumerWidget {
  const AccountDataSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('الحساب والبيانات', icon: Icons.cloud_outlined),
        const _CloudBackupCard(),
        const SizedBox(height: 10),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.explore_outlined,
                  color: AppColors.goldDeep,
                ),
                title: const Text('إعادة الجولة التعريفية السريعة'),
                subtitle: const Text(
                  'خطوات قصيرة للتعريف بالتنقل داخل الرئيسية',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.of(context).pop();
                  ref.read(tourActiveProvider.notifier).start();
                },
              ),
              Divider(height: 1, color: AppCard.border(context)),
              ListTile(
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.infoBlue,
                ),
                title: const Text('عن هُمَام والمصادر المعتمدة'),
                subtitle: const Text(
                  'توثيق مصادر المصحف والتفاسير والأحاديث، سياسة الخصوصية، والتراخيص',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const AboutScreen())),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CloudBackupCard extends ConsumerWidget {
  const _CloudBackupCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final syncState = ref.watch(cloudSyncControllerProvider);

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: themeAccent(context).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: themeAccent(context).withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  syncState.isSignedIn
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_outlined,
                  color: themeAccent(context),
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        syncState.isSignedIn
                            ? (syncState.user?.email ?? 'متصل بالسحابة')
                            : 'المزامنة وحفظ التقدم سحابياً',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: onSurface,
                        ),
                      ),
                      Text(
                        syncState.isSignedIn
                            ? 'سلاسل الاستمرار والفواصل محفوظة سحابياً'
                            : 'احفظ بياناتك تلقائياً عند تغيير أو ضياع الجهاز',
                        style: TextStyle(
                          fontSize: 11,
                          color: onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      if (syncState.isSignedIn) ...[
                        const SizedBox(height: 4),
                        SyncStatusIndicator(
                          syncState: syncState,
                          onRetry: () => ref
                              .read(cloudSyncControllerProvider.notifier)
                              .syncNow(),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!syncState.isSignedIn)
                  FilledButton.tonal(
                    onPressed: () => AuthDialog.show(context),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: const Text(
                      'دخول / تسجيل',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.logout, size: 18),
                    tooltip: 'تسجيل الخروج',
                    onPressed: () => ref
                        .read(cloudSyncControllerProvider.notifier)
                        .signOut(),
                  ),
              ],
            ),
          ),
          if (syncState.isSignedIn) ...[
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'نسخ احتياطي سحابي تلقائي دوري',
                style: TextStyle(fontSize: 13),
              ),
              subtitle: const Text(
                'مزامنة صامتة عند التعديل والخروج، وكل ١٥ دقيقة عند فتح التطبيق',
                style: TextStyle(fontSize: 11),
              ),
              value: ref.watch(userPrefsProvider).autoCloudBackupEnabled,
              onChanged: (v) =>
                  ref.read(userPrefsProvider).setAutoCloudBackupEnabled(v),
            ),
          ],
        ],
      ),
    );
  }
}

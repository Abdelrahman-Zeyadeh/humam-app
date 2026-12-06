import 'dart:io' show exit;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/user/backup_service.dart' show BackupRestoreResult;
import '../../../core/data/user/user_prefs.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../audio/services/app_audio_coordinator.dart';
import '../../auth/auth_dialog.dart';
import '../../auth/cloud_sync_service.dart';
import '../../auth/sync_status_indicator.dart';
import '../../onboarding/onboarding_screen.dart';
import '../about_screen.dart';
import '../storage_management_sheet.dart';
import 'settings_section_helpers.dart';

/// قسم "الحساب والبيانات" — نسخة احتياطية + كتالوج التطبيق/الجولة
/// التعريفية + عن التطبيق. استُخرج من `settings_screen.dart` أثناء تفكيكه
/// بلا أي تغيير سلوكي.
class AccountDataSection extends ConsumerWidget {
  const AccountDataSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('الحساب والبيانات', icon: Icons.cloud_outlined),
        const _BackupSection(),
        const SizedBox(height: 10),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.goldDeep,
                ),
                title: const Text('دليل ومزايا تطبيق هُمَام'),
                subtitle: const Text(
                  'دليل موجز وأنيق يستعرض مميزات وأقسام التطبيق الأساسية',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () {
                  Navigator.of(context).pop();
                  ref.read(tourActiveProvider.notifier).start();
                },
              ),
              Divider(height: 1, color: AppCard.border(context)),
              ListTile(
                leading: const Icon(
                  Icons.storage_rounded,
                  color: AppColors.tealDeep,
                ),
                title: const Text('إدارة مساحة التخزين والذاكرة'),
                subtitle: const Text(
                  'التحكم بحجم التلاوات المحملة وتنظيف الذاكرة المؤقتة (الكاش)',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => StorageManagementSheet.show(context),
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
                trailing: const Icon(Icons.chevron_left_rounded),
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

/// تصدير/استيراد نسخة احتياطية محلية كاملة (`backup_service.dart`) —
/// بلا أي اعتماد شبكي أو حساب، بطلب صاحب المشروع "نسخ احتياطي محلي
/// للبيانات". "استيراد" يستبدل بيانات هذا الجهاز بالكامل — تحذير صريح
/// قبل التنفيذ، وتنويه بإعادة فتح التطبيق بعد النجاح (راجع توثيق
/// `BackupService.pickAndInstallBackup`: لا إعادة تحميل حيّة لمنتصف الجلسة).
class _BackupSection extends ConsumerStatefulWidget {
  const _BackupSection();

  @override
  ConsumerState<_BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends ConsumerState<_BackupSection> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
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
                            onRetry: () => ref.read(cloudSyncControllerProvider.notifier).syncNow(),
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
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'نسخ احتياطي سحابي تلقائي دوري',
                  style: TextStyle(fontSize: 13),
                ),
                subtitle: const Text(
                  'مزامنة صامتة كل ٢٤ ساعة تقريباً عند فتح التطبيق، بلا تدخّل يدوي',
                  style: TextStyle(fontSize: 11),
                ),
                value: ref.watch(userPrefsProvider).autoCloudBackupEnabled,
                onChanged: (v) =>
                    ref.read(userPrefsProvider).setAutoCloudBackupEnabled(v),
              ),
            ],
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text(
              'تصدير نسخة كاملة من بياناتك (علامات، خطط حفظ، سلاسل استمرار، إعدادات...) لملف تحفظه بنفسك، أو استعادتها لاحقاً على هذا الجهاز أو غيره.',
              style: TextStyle(
                fontSize: 12.5,
                color: onSurface.withValues(alpha: 0.65),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.ios_share_outlined),
                    label: const Text('تصدير'),
                    onPressed: _busy ? null : _export,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.settings_backup_restore_outlined),
                    label: const Text('استيراد'),
                    onPressed: _busy ? null : _confirmAndImport,
                  ),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 10),
              const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ],
        ),
    );
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      await ref.read(userPrefsProvider).backup.exportAndShare();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر تصدير النسخة الاحتياطية: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAndImport() async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'استيراد نسخة احتياطية؟',
      message:
          'سيستبدل هذا كل بيانات هذا الجهاز الحالية (علامات، خطط حفظ، سلاسل استمرار...) بمحتوى الملف المختار، ولا يمكن التراجع بعدها.',
      confirmLabel: 'متابعة',
      isDestructive: true,
      icon: Icons.restore_page_outlined,
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    BackupRestoreResult result;
    try {
      await ref.read(appAudioCoordinatorProvider).stopAll();
      result = await ref.read(userPrefsProvider).backup.pickAndInstallBackup();
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر استيراد النسخة الاحتياطية: $e')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case BackupRestoreResult.cancelled:
        return;
      case BackupRestoreResult.invalidFile:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'الملف المختار ليس نسخة احتياطية صالحة لهذا الإصدار من التطبيق',
            ),
          ),
        );
        return;
      case BackupRestoreResult.success:
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => PopScope(
            canPop: false,
            child: AppConfirmationDialog(
              title: 'تمّت الاستعادة بنجاح',
              message:
                  'أُعيدت بياناتك بنجاح. يجب إغلاق التطبيق الآن وإعادة فتحه لتحميل البيانات المستعادة بالكامل دون أي تعارض.',
              icon: Icons.check_circle_outline_rounded,
              confirmLabel: 'إغلاق التطبيق الآن',
              showCancel: false,
              onConfirm: () async {
                await SystemNavigator.pop();
                exit(0);
              },
            ),
          ),
        );
    }
  }
}

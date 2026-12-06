import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/github_update_service.dart';
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../auth/cloud_sync_service.dart';
import '../../onboarding/permissions_screen.dart';
import '../privacy_policy_screen.dart';
import 'settings_section_helpers.dart';

/// قسم الخصوصية والشفافية — دليل الأذونات، سياسة الخصوصية، وحذف الحساب
/// والبيانات (متطلب Google Play: الحذف من داخل التطبيق).
///
/// **بلا أي تكرار للحساب/المزامنة** بطلب صاحب المشروع: كان يعرض صفّي
/// "المزامنة السحابية والبيانات" و"إدارة الحساب" (دخول/خروج/إحصاءات)
/// وهما نفس ما يعرضه قسم "الحساب والبيانات" أعلاه فعلياً — تسجيل الدخول
/// والخروج والنسخ السحابي صارت حصراً هناك، ويبقى هنا ما هو خصوصية فعلاً.
class PrivacySettingsSection extends ConsumerWidget {
  const PrivacySettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(cloudSyncControllerProvider);
    final user = syncState.user;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('الخصوصية والشفافية', icon: Icons.shield_outlined),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              // 0. إدارة وتفعيل أذونات التطبيق
              ListTile(
                leading: const Icon(
                  Icons.security_rounded,
                  color: AppColors.green,
                ),
                title: const Text('أذونات وصلاحيات التطبيق'),
                subtitle: const Text(
                  'توضيح وتفعيل أذونات الإشعارات والأذان والموقع والبطارية',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PermissionsScreen(),
                  ),
                ),
              ),
              Divider(height: 1, color: AppCard.border(context)),

              // 1. سياسة الخصوصية
              ListTile(
                leading: const Icon(
                  Icons.policy_outlined,
                  color: AppColors.tealDeep,
                ),
                title: const Text('سياسة الخصوصية'),
                subtitle: const Text(
                  'تفاصيل البيانات المحلية، المزامنة السحابية، وحماية الخصوصية',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PrivacyPolicyScreen(),
                  ),
                ),
              ),
              Divider(height: 1, color: AppCard.border(context)),

              // 2. التحقق من تحديثات التطبيق داخل التطبيق
              ListTile(
                leading: const Icon(
                  Icons.system_update_rounded,
                  color: AppColors.goldDeep,
                ),
                title: const Text('التحقق من تحديثات التطبيق'),
                subtitle: const Text(
                  'فحص وتثبيت أحدث نسخة متوفرة مباشرة داخل التطبيق',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => GithubUpdateService.instance.checkForUpdate(
                  context,
                  manual: true,
                ),
              ),

              // 3. حذف الحساب والبيانات — يظهر فقط لمن سجّل الدخول
              if (user != null) ...[
                Divider(height: 1, color: AppCard.border(context)),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  title: const Text('حذف الحساب والبيانات'),
                  subtitle: const Text(
                    'إلغاء الحساب وحذف البيانات السحابية',
                    style: TextStyle(fontSize: 12),
                  ),
                  onTap: () => _showDeleteAccountDialog(context, ref),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// حوار حذف الحساب — تنفيذ فعلي (كان سابقاً نصاً يشرح أن الميزة "قيد
  /// الاستكمال" ويقترح تسجيل الخروج فقط، وهو **غير كافٍ لمتطلب Google Play**
  /// الذي يُلزم بحذف الحساب والبيانات فعلياً من داخل التطبيق).
  Future<void> _showDeleteAccountDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'حذف الحساب والبيانات',
      message:
          'سيتم حذف حسابك نهائياً مع بياناتك السحابية (التقدم، الختمات، الحفظ، العلامات، الأذكار) '
          'ومغادرة كل مجموعات الصحبة. لا يمكن التراجع عن هذا الإجراء.',
      confirmLabel: 'حذف نهائياً',
      isDestructive: true,
      icon: Icons.warning_amber_rounded,
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('جارٍ حذف الحساب...'),
        duration: Duration(seconds: 1),
      ),
    );
    final succeeded = await ref
        .read(cloudSyncControllerProvider.notifier)
        .deleteAccount();
    if (succeeded) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('تم حذف الحساب والبيانات السحابية بنجاح.'),
        ),
      );
    } else {
      final msg =
          ref.read(cloudSyncControllerProvider).errorMessage ??
          'تعذّر حذف الحساب.';
      messenger.showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
      );
    }
  }
}

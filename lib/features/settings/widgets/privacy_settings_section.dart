import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../auth/auth_dialog.dart';
import '../../auth/cloud_sync_service.dart';
import '../../profile/profile_stats_screen.dart';
import '../permissions_guide_screen.dart';
import '../privacy_policy_screen.dart';
import 'settings_section_helpers.dart';

/// قسم الخصوصية والشفافية — يجمع سياسة الخصوصية، حالة المزامنة والحساب،
/// وتوضيح خيارات حذف البيانات والحساب.
class PrivacySettingsSection extends ConsumerWidget {
  const PrivacySettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(cloudSyncControllerProvider);
    final user = syncState.user;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('الخصوصية والشفافية'),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              // 0. إدارة وتفعيل أذونات التطبيق
              ListTile(
                leading: const Icon(
                  Icons.security_rounded,
                  color: Color(0xFF1B8A72),
                ),
                title: const Text('أذونات وصلاحيات التطبيق'),
                subtitle: const Text(
                  'توضيح وتفعيل أذونات الإشعارات والأذان والموقع والبطارية',
                  style: TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PermissionsGuideScreen()),
                ),
              ),
              const Divider(height: 1),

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
                  MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
                ),
              ),
              const Divider(height: 1),

              // 2. المزامنة والبيانات (Data & Sync)
              ListTile(
                leading: const Icon(
                  Icons.cloud_sync_outlined,
                  color: AppColors.infoBlue,
                ),
                title: const Text('المزامنة السحابية والبيانات'),
                subtitle: Text(
                  user == null
                      ? 'غير متصل — بياناتك محفوظة محلياً على هذا الجهاز فقط'
                      : 'متصل بحساب (${user.email ?? user.displayName ?? "المستخدم"})',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () {
                  if (user == null) {
                    AuthDialog.show(context);
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ProfileStatsScreen(),
                      ),
                    );
                  }
                },
              ),
              const Divider(height: 1),

              // 3. الحساب (Account)
              ListTile(
                leading: const Icon(
                  Icons.account_circle_outlined,
                  color: AppColors.goldDeep,
                ),
                title: const Text('إدارة الحساب'),
                subtitle: Text(
                  user == null
                      ? 'تسجيل الدخول لمزامنة تقدمك واستعادته عند تغيير هاتفك'
                      : 'معرّف الحساب: ${user.uid.substring(0, user.uid.length.clamp(0, 10))}...',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: TextButton(
                  onPressed: () {
                    if (user == null) {
                      AuthDialog.show(context);
                    } else {
                      ref.read(cloudSyncControllerProvider.notifier).signOut();
                    }
                  },
                  child: Text(
                    user == null ? 'دخول' : 'خروج',
                    style: TextStyle(
                      color: user == null ? themeAccent(context) : Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              if (user != null) ...[
                const Divider(height: 1),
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
  Future<void> _showDeleteAccountDialog(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('حذف الحساب والبيانات'),
          ],
        ),
        content: const Text(
          'سيتم حذف حسابك نهائياً مع بياناتك السحابية (التقدم، الختمات، الحفظ، العلامات، الأذكار) '
          'ومغادرة كل مجموعات الصحبة. لا يمكن التراجع عن هذا الإجراء.',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف نهائياً', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('جارٍ حذف الحساب...'), duration: Duration(seconds: 1)),
    );
    final succeeded = await ref.read(cloudSyncControllerProvider.notifier).deleteAccount();
    if (succeeded) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تم حذف الحساب والبيانات السحابية بنجاح.')),
      );
    } else {
      final msg = ref.read(cloudSyncControllerProvider).errorMessage ?? 'تعذّر حذف الحساب.';
      messenger.showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
      );
    }
  }
}

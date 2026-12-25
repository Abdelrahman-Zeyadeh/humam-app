import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/user/user_prefs.dart';
import '../../../../core/data/user/user_providers.dart';
import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../providers/groups_providers.dart';
import '../../services/groups_service.dart';
import '../group_details_screen.dart';

/// حوار "الانضمام برمز المجموعة" — يُفتح من زر الانضمام بأعلى مركز
/// المجموعات، أو تلقائياً برمز مُعبَّأ مسبقاً عند فتح رابط دعوة مباشر
/// (`initialCode`، راجع `deep_link_service.dart`).
Future<void> showJoinGroupDialog(
  BuildContext context,
  WidgetRef ref, {
  String? initialCode,
}) async {
  final codeCtrl = TextEditingController(text: initialCode ?? '');
  var isLoading = false;
  var selectedAvatarIndex = await GroupsService.instance.getMyAvatarIndex();
  if (!context.mounted) {
    codeCtrl.dispose();
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlgState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.vpn_key_rounded, color: AppColors.goldDeep, size: 22),
            SizedBox(width: 8),
            Expanded(child: Text('الانضمام برمز المجموعة')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'أدخل رمز الانضمام المكوّن من ٦ خانات الذي شاركه معك منشئ المجموعة:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: codeCtrl,
                maxLength: 6,
                textDirection: TextDirection.ltr,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
                decoration: const InputDecoration(
                  hintText: 'HM1234',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: isLoading ? null : () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          AppPrimaryButton(
            label: 'انضمام',
            color: AppColors.gold,
            loading: isLoading,
            onPressed: isLoading
                ? null
                : () async {
                    final code = codeCtrl.text.trim().toUpperCase();
                    if (code.length < 4) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('يرجى إدخال رمز انضمام صحيح (٦ خانات)'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }
                    setDlgState(() => isLoading = true);
                    try {
                      final myProgress = ref.read(
                        myDailyDeedsProgressProvider,
                      );
                      final userPrefs = ref.read(userPrefsProvider);
                      final name = userPrefs.userName.isNotEmpty
                          ? userPrefs.userName
                          : 'صاحب همّة';
                      final streak = ref
                          .read(userRepositoryProvider)
                          .bestCurrentStreakDays();
                      await GroupsService.instance.setMyAvatarIndex(
                        selectedAvatarIndex,
                      );
                      final photoBase64 =
                          await GroupsService.encodeAvatarBase64(
                            userPrefs.userAvatar,
                          );
                      final group = await GroupsService.instance
                          .joinGroupByCode(
                            code: code,
                            displayName: name,
                            streak: streak,
                            avatarIndex: selectedAvatarIndex,
                            photoBase64: photoBase64,
                            initialProgress: myProgress,
                          );
                      ref.read(myGroupIdsProvider.notifier).addGroup(group.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => GroupDetailsScreen(
                              groupId: group.id,
                              groupName: group.name,
                            ),
                          ),
                        );
                      }
                    } catch (e) {
                      setDlgState(() => isLoading = false);
                      if (ctx.mounted) {
                        final raw = e.toString();
                        final String msg;
                        if (raw.contains('permission-denied')) {
                          msg = 'تعذّر الانضمام لعدم توفر صلاحية الوصول (تأكد من الاتصال أو تحديث القواعد)';
                        } else if (raw.contains('unavailable') ||
                            raw.contains('network')) {
                          msg = 'تعذّر الاتصال بالخادم — تحقّق من اتصالك بالإنترنت';
                        } else {
                          msg = raw.replaceFirst('Exception: ', '');
                        }
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(msg)),
                        );
                      }
                    }
                  },
          ),
        ],
      ),
    ),
  );
  codeCtrl.dispose();
}

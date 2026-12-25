import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/faith_group.dart';
import '../../services/groups_service.dart';
import '../../services/social_safety_service.dart';
import '../../../../core/theme/widgets/app_confirmation_dialog.dart';

/// عرض نافذة الإبلاغ عن عضو
Future<void> showReportMemberDialog(
  BuildContext context,
  WidgetRef ref, {
  required GroupMember member,
  required String groupId,
}) async {
  ReportReason selectedReason = ReportReason.inappropriateContent;
  final detailsController = TextEditingController();

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AppConfirmationDialog(
        title: 'إبلاغ عن (${member.displayName})',
        icon: Icons.flag_outlined,
        iconColor: Colors.amber,
        confirmLabel: 'إرسال البلاغ',
        cancelLabel: 'إلغاء',
        onConfirm: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'يرجى تحديد سبب الإبلاغ لمساعدتنا في الحفاظ على بيئة إيمانية آمنة وصادقة:',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 12),
              RadioGroup<ReportReason>(
                groupValue: selectedReason,
                onChanged: (val) {
                  if (val != null) setState(() => selectedReason = val);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...ReportReason.values.map(
                      (reason) => RadioListTile<ReportReason>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(
                          reason.title,
                          style: const TextStyle(fontSize: 13),
                        ),
                        value: reason,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: detailsController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'تفاصيل إضافية (اختياري)',
                  hintText: 'وضّح ما حدث بإيجاز...',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.all(10),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  final detailsText = detailsController.text.trim();
  detailsController.dispose();

  if (confirmed != true) return;

  final reporterId = GroupsService.instance.currentUserId ?? 'anonymous';
  final report = UserReport(
    reporterId: reporterId,
    reportedUserId: member.userId,
    reportedUserName: member.displayName,
    groupId: groupId,
    reason: selectedReason,
    details: detailsText,
    timestamp: DateTime.now(),
  );

  // فشل الإرسال لم يكن يعرض أي إجراء لإعادة المحاولة (بند ٣-١٥).
  late final Future<void> Function() sendReport;
  sendReport = () async {
    final cloudSent = await SocialSafetyService.instance.submitReport(report);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          cloudSent
              ? 'تم استلام بلاغك وسيقوم الفريق بمراجعته. جزاك الله خيراً.'
              : 'تعذّر إرسال البلاغ للخادم الآن (سيُراجع محلياً). تأكد من اتصالك بالإنترنت وحاول مجدداً.',
        ),
        action: cloudSent
            ? null
            : SnackBarAction(
                label: 'إعادة المحاولة',
                onPressed: () => sendReport(),
              ),
      ),
    );
  };
  await sendReport();
}

/// عرض نافذة تأكيد حظر عضو
Future<void> showBlockMemberDialog(
  BuildContext context,
  WidgetRef ref, {
  required GroupMember member,
}) async {
  final confirmed = await AppConfirmationDialog.show(
    context,
    title: 'حظر هذا العضو؟',
    message:
        'هل أنت متأكد من رغبتك في حظر "${member.displayName}"؟ لن تظهر رسائل التشجيع الواردة منه ولن تتمكن من مراسلته.',
    icon: Icons.block,
    confirmLabel: 'تأكيد الحظر',
    cancelLabel: 'إلغاء',
    isDestructive: true,
  );

  if (confirmed != true) return;

  await ref.read(blockedUsersProvider.notifier).blockUser(member.userId);

  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم حظر "${member.displayName}".'),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () {
            ref.read(blockedUsersProvider.notifier).unblockUser(member.userId);
          },
        ),
      ),
    );
  }
}

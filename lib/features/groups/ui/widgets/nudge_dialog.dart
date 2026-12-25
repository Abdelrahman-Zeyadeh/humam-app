import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/user/user_prefs.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../notifications/adhan_notification_service.dart';
import '../../models/faith_group.dart';
import '../../services/groups_service.dart';

/// أيقونة تشجيع بحسب نوعه — تُستخدم بحوار إرسال التشجيع وبحائط التواصي
/// معاً.
IconData nudgeIconFor(String type) {
  switch (type) {
    case 'prayer':
      return Icons.mosque_rounded;
    case 'azkar':
      return Icons.touch_app_rounded;
    case 'quran':
      return Icons.menu_book_rounded;
    case 'cheer':
      return Icons.star_rounded;
    case 'reminder':
      return Icons.notifications_active_rounded;
    default:
      return Icons.favorite_rounded;
  }
}

/// حوار إرسال تشجيع إيماني سريع لعضو معيّن بالمجموعة.
void showNudgeDialog(
  BuildContext context,
  WidgetRef ref,
  String groupId,
  GroupMember member,
) {
  final myId = GroupsService.instance.currentUserId;
  if (member.userId == myId) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('لا يمكنك إرسال تشجيع لنفسك')),
    );
    return;
  }

  final quickPhrases = [
    ('prayer', 'حيّ على الصلاة وتجهّز لبيت الله'),
    ('azkar', 'أخي الحبيب، لا تنسَ أذكار اليوم والليلة'),
    ('quran', 'رتّل آيات من كتاب الله ونوّر به يومك'),
    ('dua', 'تقبل الله طاعتك وزادك همّة وحرصاً'),
    ('cheer', 'ما شاء الله تبارك الله، واصل ثباتك وتميزك'),
  ];

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final accent = themeAccent(context);

      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'إرسال تشجيع إيماني إلى: ${member.displayName}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            for (final phrase in quickPhrases) ...[
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 2,
                ),
                leading: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(nudgeIconFor(phrase.$1), size: 20, color: accent),
                ),
                title: Text(
                  phrase.$2,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                onTap: () async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  Navigator.pop(ctx);
                  final userPrefs = ref.read(userPrefsProvider);
                  final myName = userPrefs.userName.isNotEmpty
                      ? userPrefs.userName
                      : 'أخوك في الله';
                  try {
                    await GroupsService.instance.sendNudge(
                      groupId: groupId,
                      toUserId: member.userId,
                      toUserName: member.displayName,
                      fromUserName: myName,
                      message: phrase.$2,
                      type: phrase.$1,
                    );
                    messenger?.showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          'تم إرسال التشجيع إلى ${member.displayName} بنجاح',
                        ),
                      ),
                    );
                  } catch (e) {
                    messenger?.showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        content: Text('تعذّر إرسال التشجيع: $e'),
                      ),
                    );
                  }
                },
              ),
              Divider(
                height: 1,
                color: (isDark ? AppColors.lineDark : AppColors.line)
                    .withValues(alpha: 0.5),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                showGroupReminderDialog(
                  context,
                  ref,
                  groupId,
                  [member],
                  initialTarget: member,
                );
              },
              icon: const Icon(Icons.edit_notifications_outlined, size: 18),
              label: const Text('كتابة تذكير مخصّص أو جدولته بوقت'),
            ),
          ],
        ),
      );
    },
  );
}

/// نافذة إرسال تذكير أو إشعار جماعي/فردي (فوري أو مجدول بوقت محدّد) مع
/// اقتراحات جاهزة من التطبيق أو نص حر يكتبه المستخدم.
Future<void> showGroupReminderDialog(
  BuildContext context,
  WidgetRef ref,
  String groupId,
  List<GroupMember> members, {
  GroupMember? initialTarget,
}) async {
  final myId = GroupsService.instance.currentUserId;
  final otherMembers = members.where((m) => m.userId != myId).toList();
  if (otherMembers.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يوجد أعضاء آخرون في المجموعة بعد لإرسال الإشعار إليهم'),
        ),
      );
    }
    return;
  }

  const suggestedReminders = [
    ('quran', 'لا تنسَ وردك اليومي من القرآن الكريم والمراجعة'),
    ('azkar', 'تذكير بأذكار الصباح والمساء، حصّن يومك بذكر الله'),
    ('prayer', 'حيّ على الصلاة — بادر إلى الصف الأول وصلاة الجماعة'),
    ('dua', 'تذكير بركعتي الضحى والاستغفار في هذا الوقت المبارك'),
    ('reminder', 'اقترب موعد مراجعة حفظ المجموعة، هيّا لنُنجز معاً'),
  ];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _GroupReminderSheet(
      groupId: groupId,
      otherMembers: otherMembers,
      initialTarget: initialTarget,
      suggestions: suggestedReminders,
      ref: ref,
    ),
  );
}

class _GroupReminderSheet extends StatefulWidget {
  const _GroupReminderSheet({
    required this.groupId,
    required this.otherMembers,
    required this.suggestions,
    required this.ref,
    this.initialTarget,
  });

  final String groupId;
  final List<GroupMember> otherMembers;
  final List<(String, String)> suggestions;
  final WidgetRef ref;
  final GroupMember? initialTarget;

  @override
  State<_GroupReminderSheet> createState() => _GroupReminderSheetState();
}

class _GroupReminderSheetState extends State<_GroupReminderSheet> {
  final TextEditingController _msgCtrl = TextEditingController();
  late bool _sendToAll;
  late Set<String> _selectedIds;
  String _selectedType = 'reminder';
  bool _isScheduled = false;
  TimeOfDay _pickedTime = const TimeOfDay(hour: 20, minute: 0);
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _sendToAll = widget.initialTarget == null;
    _selectedIds = widget.initialTarget != null
        ? {widget.initialTarget!.userId}
        : widget.otherMembers.map((m) => m.userId).toSet();
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final msg = _msgCtrl.text.trim();
    if (msg.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى اختيار أو كتابة نص الإشعار')),
      );
      return;
    }

    final recipients = _sendToAll
        ? widget.otherMembers
        : widget.otherMembers
            .where((m) => _selectedIds.contains(m.userId))
            .toList();
    if (recipients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر عضواً واحداً على الأقل أو كامل المجموعة')),
      );
      return;
    }

    setState(() => _sending = true);
    try {
      final userPrefs = widget.ref.read(userPrefsProvider);
      final myName = userPrefs.userName.isNotEmpty
          ? userPrefs.userName
          : 'أخوك في الله';

      final sentCount = await GroupsService.instance.sendGroupNotification(
        groupId: widget.groupId,
        recipients: recipients,
        fromUserName: myName,
        message: msg,
        type: _selectedType,
        scheduledHour: _isScheduled ? _pickedTime.hour : null,
        scheduledMinute: _isScheduled ? _pickedTime.minute : null,
      );

      if (_isScheduled) {
        final hh = _pickedTime.hour.toString().padLeft(2, '0');
        final mm = _pickedTime.minute.toString().padLeft(2, '0');
        await AdhanNotificationService.instance.scheduleGroupMemberReminder(
          key: '${widget.groupId}_${DateTime.now().millisecondsSinceEpoch}',
          title: 'تذكير الصحبة المجدول ($hh:$mm)',
          body: msg,
          hour: _pickedTime.hour,
          minute: _pickedTime.minute,
        );
      }

      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.pop(context);
      messenger?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            _sendToAll
                ? 'تم إرسال التذكير للمجموعة بنجاح'
                : 'تم إرسال التذكير ($sentCount) بنجاح',
          ),
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isScheduled
                ? 'تم إرسال وجدولة التذكير لـ $sentCount عضو'
                : 'تم إرسال الإشعار إلى $sentCount عضو بنجاح',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر إرسال الإشعار: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final hh = _pickedTime.hour.toString().padLeft(2, '0');
    final mm = _pickedTime.minute.toString().padLeft(2, '0');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.notifications_active_rounded, color: accent, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'إرسال تذكير أو إشعار للصحبة',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'المُستلِمون:',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text('كامل المجموعة (${widget.otherMembers.length})'),
                    selected: _sendToAll,
                    onSelected: (_) => setState(() => _sendToAll = true),
                  ),
                  ChoiceChip(
                    label: const Text('أعضاء محدّدون'),
                    selected: !_sendToAll,
                    onSelected: (_) => setState(() => _sendToAll = false),
                  ),
                ],
              ),
              if (!_sendToAll) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in widget.otherMembers)
                      FilterChip(
                        label: Text(m.displayName, style: const TextStyle(fontSize: 12)),
                        selected: _selectedIds.contains(m.userId),
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _selectedIds.add(m.userId);
                            } else {
                              _selectedIds.remove(m.userId);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text(
                'اقتراحات جاهزة:',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in widget.suggestions)
                    ActionChip(
                      avatar: Icon(nudgeIconFor(s.$1), size: 15, color: accent),
                      label: Text(
                        s.$2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onPressed: () {
                        setState(() {
                          _selectedType = s.$1;
                          _msgCtrl.text = s.$2;
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _msgCtrl,
                maxLines: 3,
                minLines: 2,
                maxLength: 240,
                decoration: const InputDecoration(
                  labelText: 'نص التذكير أو الإشعار',
                  hintText: 'اكتب رسالتك التشجيعية أو اختر من الاقتراحات أعلاه...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('إرسال الآن'),
                    selected: !_isScheduled,
                    onSelected: (_) => setState(() => _isScheduled = false),
                  ),
                  ChoiceChip(
                    label: const Text('جدولة في وقت محدّد'),
                    selected: _isScheduled,
                    onSelected: (_) => setState(() => _isScheduled = true),
                  ),
                  if (_isScheduled)
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _pickedTime,
                        );
                        if (picked != null && mounted) {
                          setState(() => _pickedTime = picked);
                        }
                      },
                      icon: const Icon(Icons.schedule_rounded, size: 17),
                      label: Text('$hh:$mm'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _isScheduled
                            ? Icons.schedule_send_rounded
                            : Icons.send_rounded,
                        size: 18,
                      ),
                label: Text(_isScheduled ? 'إرسال وجدولة التذكير' : 'إرسال الإشعار الآن'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

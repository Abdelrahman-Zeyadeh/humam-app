import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/user/user_prefs.dart';
import '../../../../core/theme/app_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/widgets/app_confirmation_dialog.dart';
import '../../../notifications/adhan_notification_service.dart';
import '../../models/faith_group.dart';
import '../../services/groups_service.dart';
import '../../services/social_safety_service.dart';

/// تبويب "تحدي جماعي": يعرض التحدي النشط الحالي (إن وُجد) بموعد نهائي
/// وتقدّم كل عضو نحو الهدف الرقمي، مع زر لإنشاء تحدٍ جديد ولإضافة تقدّمك،
/// وسجل قابل للطي للتحديات المؤرشَفة السابقة. راجع توثيق `GroupChallenge`/
/// `GroupsService.createChallenge` لتفاصيل النموذج والأرشفة.
class ChallengeTab extends ConsumerWidget {
  const ChallengeTab({super.key, required this.groupId, required this.isDark});

  final String groupId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = themeAccent(context);
    final activeAsync = ref.watch(_activeChallengeStreamProvider(groupId));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Icon(Icons.flag_circle_rounded, size: 20, color: accent),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'التحدي الجماعي الحالي',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('تحدٍ جديد'),
              onPressed: () =>
                  _showCreateChallengeDialog(context, ref, groupId),
            ),
          ],
        ),
        const SizedBox(height: 12),
        activeAsync.when(
          data: (challenge) {
            if (challenge == null) {
              return const EmptyState(
                icon: Icons.flag_outlined,
                message:
                    'لا يوجد تحدٍ جماعي نشط الآن — أنشئ واحداً وادعُ أعضاء مجموعتك',
                padding: EdgeInsets.all(32),
              );
            }
            return _ActiveChallengeCard(
              groupId: groupId,
              challenge: challenge,
              isDark: isDark,
            );
          },
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (_, __) => const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'تعذّر تحميل التحدي الحالي. يرجى التحقق من اتصال الإنترنت.',
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        _ChallengeHistorySection(groupId: groupId, isDark: isDark),
      ],
    );
  }
}

final _activeChallengeStreamProvider =
    StreamProvider.family<GroupChallenge?, String>((ref, groupId) {
      return GroupsService.instance.streamActiveChallenge(groupId);
    });

final _challengeProgressStreamProvider =
    StreamProvider.family<
      List<ChallengeProgress>,
      ({String groupId, String challengeId})
    >((ref, args) {
      return GroupsService.instance.streamChallengeProgress(
        groupId: args.groupId,
        challengeId: args.challengeId,
      );
    });

class _ActiveChallengeCard extends ConsumerWidget {
  const _ActiveChallengeCard({
    required this.groupId,
    required this.challenge,
    required this.isDark,
  });

  final String groupId;
  final GroupChallenge challenge;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = themeAccent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final currentUid = GroupsService.instance.currentUserId;
    final isCreator = challenge.createdBy == currentUid;
    final progressAsync = ref.watch(
      _challengeProgressStreamProvider((
        groupId: groupId,
        challengeId: challenge.id,
      )),
    );

    final remaining = challenge.remaining;
    final isEnded = challenge.isEnded;

    final String endedLabel;
    final Color statusColor;
    if (isEnded) {
      endedLabel = 'انتهت المهلة';
      statusColor = Colors.redAccent;
    } else if (remaining.inDays >= 1) {
      endedLabel =
          'باقي ${remaining.inDays} يوم و${remaining.inHours % 24} ساعة';
      statusColor = remaining.inDays > 2 ? accent : Colors.orangeAccent;
    } else if (remaining.inHours >= 1) {
      endedLabel =
          'باقي ${remaining.inHours} ساعة و${remaining.inMinutes % 60} دقيقة';
      statusColor = Colors.orangeAccent;
    } else {
      endedLabel = 'باقي ${remaining.inMinutes} دقيقة فقط!';
      statusColor = Colors.redAccent;
    }

    return AppCard(
      child: Padding(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    challenge.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isEnded
                            ? Icons.timer_off_outlined
                            : Icons.timer_outlined,
                        size: 13,
                        color: statusColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        endedLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'الهدف: ${challenge.targetValue} ${challenge.unit} لكل عضو — أنشأه ${challenge.createdByName}',
              style: TextStyle(
                fontSize: 12,
                color: onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 16),
            progressAsync.when(
              data: (progressList) {
                final mine = progressList
                    .where((p) => p.userId == currentUid)
                    .toList();
                final myValue = mine.isEmpty ? 0 : mine.first.value;
                final myPercent = (myValue / challenge.targetValue).clamp(
                  0.0,
                  1.0,
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'تقدّمك: $myValue / ${challenge.targetValue} ${challenge.unit}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        Text(
                          '${(myPercent * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: myPercent,
                        minHeight: 8,
                        backgroundColor: onSurface.withValues(alpha: 0.08),
                        valueColor: AlwaysStoppedAnimation(accent),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'لوحة شرف وإنجاز الأعضاء',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (progressList.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'لا أحد بدأ التقدّم بعد — كن أول من يشارك',
                          style: TextStyle(
                            fontSize: 12,
                            color: onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < progressList.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Text(
                                i == 0
                                    ? '🥇'
                                    : i == 1
                                    ? '🥈'
                                    : i == 2
                                    ? '🥉'
                                    : '${i + 1}.',
                                style: const TextStyle(fontSize: 13),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  progressList[i].displayName,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight:
                                        progressList[i].userId == currentUid
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    color: progressList[i].userId == currentUid
                                        ? accent
                                        : onSurface,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${progressList[i].value} ${challenge.unit}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: onSurface.withValues(alpha: 0.75),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (e, _) =>
                  const Text('تعذّر جلب التقدّم — أعد المحاولة بعد لحظات'),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.add_task_rounded, size: 18),
                    label: const Text('تسجيل إنجاز'),
                    onPressed: () =>
                        _showContributeDialog(context, ref, groupId, challenge),
                  ),
                ),
                if (isCreator && challenge.isEnded) ...[
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.archive_outlined, size: 18),
                    label: const Text('أرشفة'),
                    onPressed: () => GroupsService.instance.archiveChallenge(
                      groupId: groupId,
                      challengeId: challenge.id,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChallengeHistorySection extends ConsumerWidget {
  const _ChallengeHistorySection({required this.groupId, required this.isDark});

  final String groupId;
  final bool isDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(_challengeHistoryStreamProvider(groupId));
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return historyAsync.when(
      data: (history) {
        if (history.isEmpty) return const SizedBox.shrink();
        return ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            'سجل التحديات السابقة (${history.length})',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
          children: [
            for (final c in history)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.emoji_events_outlined),
                title: Text(c.title, style: const TextStyle(fontSize: 13)),
                subtitle: Text(
                  'الهدف ${c.targetValue} ${c.unit} — انتهى ${_formatDate(c.endDate)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  static String _formatDate(DateTime d) => '${d.year}/${d.month}/${d.day}';
}

final _challengeHistoryStreamProvider =
    StreamProvider.family<List<GroupChallenge>, String>((ref, groupId) {
      return GroupsService.instance.streamChallengeHistory(groupId);
    });

Future<void> _showCreateChallengeDialog(
  BuildContext context,
  WidgetRef ref,
  String groupId,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _CreateChallengeDialog(groupId: groupId, parentRef: ref),
  );
}

class _CreateChallengeDialog extends StatefulWidget {
  const _CreateChallengeDialog({
    required this.groupId,
    required this.parentRef,
  });

  final String groupId;
  final WidgetRef parentRef;

  @override
  State<_CreateChallengeDialog> createState() => _CreateChallengeDialogState();
}

class _CreateChallengeDialogState extends State<_CreateChallengeDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _unitCtrl = TextEditingController(text: 'صفحة');
  final TextEditingController _targetCtrl = TextEditingController(text: '100');
  final TextEditingController _surahCtrl = TextEditingController(
    text: 'سورة الملك',
  );
  final TextEditingController _dailyQuotaCtrl = TextEditingController(text: '5');

  bool _isHifzTask = false;
  String _hifzUnit = 'آية';
  int _durationDays = 7;
  final List<TimeOfDay> _hifzReminderTimes = [
    const TimeOfDay(hour: 6, minute: 0),
    const TimeOfDay(hour: 20, minute: 0),
  ];
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _unitCtrl.dispose();
    _targetCtrl.dispose();
    _surahCtrl.dispose();
    _dailyQuotaCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    String title;
    String unit;
    int target;

    if (_isHifzTask) {
      final scope = _surahCtrl.text.trim();
      final quota = int.tryParse(_dailyQuotaCtrl.text.trim()) ?? 0;
      if (scope.isEmpty || quota <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('يرجى إدخال اسم السورة/الورد والكمية اليومية'),
          ),
        );
        return;
      }
      unit = _hifzUnit;
      target = (quota * _durationDays).clamp(1, 100000);
      final rawTitle = 'حفظ جماعي: $scope ($quota $unit/يوم)';
      title = rawTitle.length > 80 ? rawTitle.substring(0, 80) : rawTitle;
    } else {
      title = _titleCtrl.text.trim();
      unit = _unitCtrl.text.trim().isEmpty ? 'نقطة' : _unitCtrl.text.trim();
      target = int.tryParse(_targetCtrl.text.trim()) ?? 0;
      if (title.isEmpty || target <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('يرجى إدخال عنوان التحدي وهدف رقمي صحيح')),
        );
        return;
      }
      if (title.length > 80) title = title.substring(0, 80);
    }

    setState(() => _saving = true);
    final userPrefs = widget.parentRef.read(userPrefsProvider);
    final startDate = DateTime.now();
    final endDate = startDate.add(Duration(days: _durationDays));

    try {
      final challenge = await GroupsService.instance.createChallenge(
        groupId: widget.groupId,
        title: title,
        unit: unit,
        targetValue: target,
        startDate: startDate,
        endDate: endDate,
        creatorName: userPrefs.userName.isNotEmpty
            ? userPrefs.userName
            : 'صاحب همّة',
      );
      await AdhanNotificationService.instance
          .scheduleGroupChallengeDeadlineReminder(
            challengeId: challenge.id,
            challengeTitle: challenge.title,
            endDate: challenge.endDate,
          );

      if (_isHifzTask) {
        for (var i = 0; i < _hifzReminderTimes.length; i++) {
          final t = _hifzReminderTimes[i];
          await AdhanNotificationService.instance.scheduleGroupMemberReminder(
            key: 'hifz_${challenge.id}_$i',
            title: 'موعد ورد الحفظ الجماعي',
            body: challenge.title,
            hour: t.hour,
            minute: t.minute,
            daily: true,
          );
        }
      }

      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('تعذّر إنشاء التحدي: $e')));
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppConfirmationDialog(
      title: _isHifzTask ? 'مهمة حفظ جماعية' : 'إنشاء تحدٍ جماعي جديد',
      icon: _isHifzTask
          ? Icons.menu_book_rounded
          : Icons.emoji_events_outlined,
      confirmLabel: _saving ? 'جارٍ الحفظ...' : 'إنشاء',
      cancelLabel: 'إلغاء',
      onConfirm: _saving ? () {} : _submit,
      onCancel: () => Navigator.pop(context),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('تحدٍ عام'),
                  selected: !_isHifzTask,
                  onSelected: (_) => setState(() => _isHifzTask = false),
                ),
                ChoiceChip(
                  label: const Text('مهمة حفظ جماعية'),
                  selected: _isHifzTask,
                  onSelected: (_) => setState(() => _isHifzTask = true),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!_isHifzTask) ...[
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'عنوان التحدي',
                  hintText: 'مثلاً: ختمة جماعية بالعشر الأواخر',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _targetCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'الهدف (رقم)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _unitCtrl,
                      decoration: const InputDecoration(labelText: 'الوحدة'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              TextField(
                controller: _surahCtrl,
                decoration: const InputDecoration(
                  labelText: 'السورة أو نطاق الحفظ',
                  hintText: 'مثلاً: سورة الملك / جزء عمّ',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _dailyQuotaCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'الورد اليومي',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  DropdownButton<String>(
                    value: _hifzUnit,
                    items: const [
                      DropdownMenuItem(value: 'آية', child: Text('آية/يوم')),
                      DropdownMenuItem(value: 'صفحة', child: Text('صفحة/يوم')),
                    ],
                    onChanged: (v) =>
                        setState(() => _hifzUnit = v ?? _hifzUnit),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'مواعيد التذكير اليومية (يمكن إضافة عدة مواعيد):',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < _hifzReminderTimes.length; i++)
                    InputChip(
                      label: Text(
                        '${_hifzReminderTimes[i].hour.toString().padLeft(2, '0')}:${_hifzReminderTimes[i].minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onDeleted: _hifzReminderTimes.length > 1
                          ? () => setState(() => _hifzReminderTimes.removeAt(i))
                          : null,
                    ),
                  if (_hifzReminderTimes.length < 4)
                    ActionChip(
                      avatar: const Icon(Icons.add_alarm_rounded, size: 16),
                      label: const Text(
                        'إضافة موعد',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: const TimeOfDay(hour: 16, minute: 0),
                        );
                        if (picked != null && mounted) {
                          setState(() => _hifzReminderTimes.add(picked));
                        }
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('المدة:', style: TextStyle(fontSize: 13)),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: _durationDays,
                  items: const [3, 7, 14, 30]
                      .map(
                        (d) => DropdownMenuItem(
                          value: d,
                          child: Text('$d أيام'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _durationDays = v ?? _durationDays),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showContributeDialog(
  BuildContext context,
  WidgetRef ref,
  String groupId,
  GroupChallenge challenge,
) async {
  final addValue = await showDialog<int>(
    context: context,
    builder: (_) => _ContributeDialog(challenge: challenge),
  );
  if (addValue == null || addValue <= 0) return;

  final validation = ProgressValidator.validateChallengeContribution(
    unit: challenge.unit,
    addValue: addValue,
  );
  if (!validation.isValid) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validation.error ?? 'قيمة غير صالحة'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
    return;
  }

  final userPrefs = ref.read(userPrefsProvider);
  await GroupsService.instance.contributeToChallenge(
    groupId: groupId,
    challengeId: challenge.id,
    addValue: addValue,
    displayName: userPrefs.userName.isNotEmpty
        ? userPrefs.userName
        : 'صاحب همّة',
    avatarIndex: await GroupsService.instance.getMyAvatarIndex(),
  );
  await AdhanNotificationService.instance
      .scheduleGroupChallengeDeadlineReminder(
        challengeId: challenge.id,
        challengeTitle: challenge.title,
        endDate: challenge.endDate,
      );
}

class _ContributeDialog extends StatefulWidget {
  const _ContributeDialog({required this.challenge});

  final GroupChallenge challenge;

  @override
  State<_ContributeDialog> createState() => _ContributeDialogState();
}

class _ContributeDialogState extends State<_ContributeDialog> {
  final TextEditingController _valueCtrl = TextEditingController();

  @override
  void dispose() {
    _valueCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppConfirmationDialog(
      title: 'أضف تقدّمك',
      icon: Icons.trending_up_rounded,
      confirmLabel: 'إضافة',
      cancelLabel: 'إلغاء',
      onConfirm: () {
        final v = int.tryParse(_valueCtrl.text.trim()) ?? 0;
        Navigator.pop(context, v);
      },
      onCancel: () => Navigator.pop(context),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _valueCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'عدد ${widget.challenge.unit} المنجَزة الآن',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: [
              for (final preset in const [1, 5, 10])
                ActionChip(
                  label: Text('+$preset ${widget.challenge.unit}'),
                  onPressed: () => Navigator.pop(context, preset),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

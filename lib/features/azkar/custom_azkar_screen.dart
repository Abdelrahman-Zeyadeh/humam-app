import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/text/time_format.dart';
import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/islamic_pattern.dart';

/// نموذج لذكر خاص يضيفه المستخدم مع تتبّع تكراره اليومي
class CustomDhikrEntry {
  const CustomDhikrEntry({
    required this.id,
    required this.title,
    required this.text,
    required this.targetCount,
  });

  final String id;
  final String title;
  final String text;
  final int targetCount;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'text': text,
    'count': targetCount,
  };

  factory CustomDhikrEntry.fromJson(Map<String, dynamic> json, int index) {
    final text = (json['text'] as String? ?? '').trim();
    final title = (json['title'] as String? ?? '').trim();
    final id = (json['id'] as String? ?? '').trim();
    final count = (json['count'] as num?)?.toInt() ?? 1;
    return CustomDhikrEntry(
      id: id.isEmpty ? 'legacy_$index' : id,
      title: title.isEmpty ? 'ذكر خاص' : title,
      text: text,
      targetCount: count < 1 ? 1 : count,
    );
  }
}

/// شاشة "أذكاري الخاصة" — إدارة وتكرار الأذكار والأدعية المخصّصة بتصميم أندلسي.
class CustomAzkarScreen extends StatefulWidget {
  const CustomAzkarScreen({super.key});

  static const String storageKey = 'user_custom_azkar_v1';

  @override
  State<CustomAzkarScreen> createState() => _CustomAzkarScreenState();
}

class _CustomAzkarScreenState extends State<CustomAzkarScreen> {
  List<CustomDhikrEntry> _items = [];
  Map<String, int> _progress = {};
  bool _loading = true;

  String get _todayProgressKey {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return 'user_custom_azkar_progress_$y-$m-$d';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(CustomAzkarScreen.storageKey);
    final loaded = <CustomDhikrEntry>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
        for (var i = 0; i < decoded.length; i++) {
          final entry = CustomDhikrEntry.fromJson(decoded[i], i);
          if (entry.text.isNotEmpty) loaded.add(entry);
        }
      } catch (_) {}
    }

    final progRaw = sp.getString(_todayProgressKey);
    final progMap = <String, int>{};
    if (progRaw != null && progRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(progRaw) as Map<String, dynamic>;
        for (final e in decoded.entries) {
          progMap[e.key] = (e.value as num).toInt();
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _items = loaded;
        _progress = progMap;
        _loading = false;
      });
    }
  }

  Future<void> _saveItems() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      CustomAzkarScreen.storageKey,
      jsonEncode([for (final item in _items) item.toJson()]),
    );
  }

  Future<void> _saveProgress() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_todayProgressKey, jsonEncode(_progress));
  }

  Future<void> _increment(CustomDhikrEntry item) async {
    final current = _progress[item.id] ?? 0;
    if (current >= item.targetCount) {
      HapticFeedback.selectionClick();
      return;
    }
    final next = current + 1;
    if (next == item.targetCount) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    setState(() => _progress[item.id] = next);
    await _saveProgress();
  }

  Future<void> _resetOne(CustomDhikrEntry item) async {
    HapticFeedback.selectionClick();
    setState(() => _progress.remove(item.id));
    await _saveProgress();
  }

  Future<void> _resetAll() async {
    if (_progress.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() => _progress.clear());
    await _saveProgress();
  }

  Future<void> _openEditor({CustomDhikrEntry? existing, int? index}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final textCtrl = TextEditingController(text: existing?.text ?? '');
    final countCtrl = TextEditingController(
      text: (existing?.targetCount ?? 33).toString(),
    );

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppCard.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final accent = isDark ? AppColors.goldOnDark : AppColors.green;
        return SafeArea(
          child: StatefulBuilder(
            builder: (ctx, setSheetState) {
              return Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  12,
                  18,
                  MediaQuery.of(ctx).viewInsets.bottom + 18,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        existing == null ? 'إضافة ذكر جديد' : 'تعديل الذكر',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: titleCtrl,
                        textDirection: TextDirection.rtl,
                        decoration: InputDecoration(
                          labelText: 'عنوان مختصر (مثل: دعاء تيسير الأمر)',
                          filled: true,
                          fillColor: isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : const Color(0xFFF6F2EA),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: textCtrl,
                        maxLines: 4,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 17,
                          height: 1.6,
                        ),
                        decoration: InputDecoration(
                          labelText: 'نص الذكر أو الدعاء *',
                          alignLabelWithHint: true,
                          filled: true,
                          fillColor: isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : const Color(0xFFF6F2EA),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: countCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'عدد التكرار المستهدف',
                          filled: true,
                          fillColor: isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : const Color(0xFFF6F2EA),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final preset in const [1, 3, 7, 10, 33, 100])
                            ChoiceChip(
                              label: Text(toArabicDigits(preset)),
                              selected: countCtrl.text.trim() == '$preset',
                              onSelected: (_) {
                                setSheetState(() => countCtrl.text = '$preset');
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: isDark ? Colors.black : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          if (textCtrl.text.trim().isEmpty) return;
                          Navigator.of(ctx).pop(true);
                        },
                        icon: const Icon(Icons.check_rounded, size: 19),
                        label: Text(
                          existing == null ? 'حفظ الذكر' : 'حفظ التعديلات',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );

    if (saved == true && textCtrl.text.trim().isNotEmpty) {
      final target = (int.tryParse(countCtrl.text.trim()) ?? 33).clamp(1, 9999);
      final entry = CustomDhikrEntry(
        id: existing?.id ?? 'cz_${DateTime.now().microsecondsSinceEpoch}',
        title: titleCtrl.text.trim().isEmpty
            ? 'ذكر خاص'
            : titleCtrl.text.trim(),
        text: textCtrl.text.trim(),
        targetCount: target,
      );
      setState(() {
        if (index != null) {
          _items[index] = entry;
        } else {
          _items.insert(0, entry);
        }
      });
      await _saveItems();
    }

    titleCtrl.dispose();
    textCtrl.dispose();
    countCtrl.dispose();
  }

  Future<void> _deleteItem(int index) async {
    final removed = _items[index];
    setState(() {
      _items.removeAt(index);
      _progress.remove(removed.id);
    });
    await _saveItems();
    await _saveProgress();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? AppColors.goldOnDark : const Color(0xFF135B4C);
    final completedCount = _items
        .where((e) => (_progress[e.id] ?? 0) >= e.targetCount)
        .length;

    return Scaffold(
      appBar: GradientAppBar(
        title: 'أذكاري الخاصة',
        centerTitle: true,
        colors: const [Color(0xFF135B4C), Color(0xFF0D3B31)],
        actions: [
          if (_progress.isNotEmpty)
            IconButton(
              tooltip: 'تصفير عداد اليوم',
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              onPressed: _resetAll,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        backgroundColor: isDark ? AppColors.goldOnDark : const Color(0xFF135B4C),
        foregroundColor: isDark ? Colors.black : Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'إضافة ذكر',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: IslamicPatternBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.bookmark_add_outlined,
                          size: 34,
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'لا توجد أذكار مخصّصة بعد',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'أضف أدعيتك وأذكارك اليومية الخاصة مع عداد تكرار تفاعلي مريح.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: isDark ? Colors.white60 : AppColors.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: isDark ? Colors.black : Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _openEditor(),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text(
                          'إضافة أول ذكر',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
                itemCount: _items.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, idx) {
                  if (idx == 0) {
                    return AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.auto_stories_rounded,
                              color: accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'إنجاز اليوم في أذكارك',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark ? Colors.white : AppColors.ink,
                                  ),
                                ),
                                Text(
                                  'أتممت ${toArabicDigits(completedCount)} من ${toArabicDigits(_items.length)} • اضغط على البطاقة للتسبيح',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: isDark
                                        ? Colors.white60
                                        : AppColors.inkSoft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final index = idx - 1;
                  final item = _items[index];
                  final current = _progress[item.id] ?? 0;
                  final done = current >= item.targetCount;
                  final progress = (current / item.targetCount).clamp(0.0, 1.0);

                  return AppCard(
                    onTap: () => _increment(item),
                    borderColor: done
                        ? const Color(0xFF1B8A72).withValues(alpha: 0.55)
                        : null,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: done
                                      ? const Color(0xFF1B8A72)
                                      : accent,
                                ),
                              ),
                            ),
                            if (current > 0)
                              IconButton(
                                tooltip: 'تصفير',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.replay_rounded, size: 18),
                                onPressed: () => _resetOne(item),
                              ),
                            IconButton(
                              tooltip: 'تعديل',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () =>
                                  _openEditor(existing: item, index: index),
                            ),
                            IconButton(
                              tooltip: 'حذف',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              onPressed: () => _deleteItem(index),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.text,
                          textAlign: TextAlign.right,
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 18,
                            height: 1.7,
                            color: isDark ? Colors.white : AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 6,
                                  backgroundColor: accent.withValues(alpha: 0.12),
                                  valueColor: AlwaysStoppedAnimation(
                                    done ? const Color(0xFF1B8A72) : accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (done
                                        ? const Color(0xFF1B8A72)
                                        : accent)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (done) ...[
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      size: 14,
                                      color: Color(0xFF1B8A72),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    '${toArabicDigits(current)} / ${toArabicDigits(item.targetCount)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: done
                                          ? const Color(0xFF1B8A72)
                                          : accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

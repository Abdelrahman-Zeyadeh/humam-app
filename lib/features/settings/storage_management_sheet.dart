import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../audio/audio_downloads_screen.dart';

/// بطاقة/نافذة إدارة مساحة التخزين والذاكرة المؤقتة
/// توفر للمستخدم رؤية واضحة لحجم الملفات وإمكانية تنظيف الكاش وحذف التنزيلات
class StorageManagementSheet extends ConsumerStatefulWidget {
  const StorageManagementSheet({
    super.key,
    this.initialCacheBytes,
    this.initialAudioBytes,
  });

  final int? initialCacheBytes;
  final int? initialAudioBytes;

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const StorageManagementSheet(),
    );
  }

  @override
  ConsumerState<StorageManagementSheet> createState() =>
      _StorageManagementSheetState();
}

class _StorageManagementSheetState
    extends ConsumerState<StorageManagementSheet> {
  bool _loading = true;
  int _cacheSizeBytes = 0;
  int _audioSizeBytes = 0;
  bool _clearingCache = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialCacheBytes != null) {
      _cacheSizeBytes = widget.initialCacheBytes!;
      _audioSizeBytes = widget.initialAudioBytes ?? 0;
      _loading = false;
    } else {
      _calculateStorage();
    }
  }

  Future<void> _calculateStorage() async {
    setState(() => _loading = true);
    try {
      final tempDir = await getTemporaryDirectory();
      final cacheBytes = await _getDirSize(tempDir);

      final appDocDir = await getApplicationDocumentsDirectory();
      final audioDir = Directory(p.join(appDocDir.path, 'downloaded_audio'));
      final audioBytes = await audioDir.exists() ? await _getDirSize(audioDir) : 0;

      if (mounted) {
        setState(() {
          _cacheSizeBytes = cacheBytes;
          _audioSizeBytes = audioBytes;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<int> _getDirSize(Directory dir) async {
    int total = 0;
    try {
      if (dir.path == '.' || dir.path.isEmpty) return 0;
      if (await dir.exists()) {
        await for (final file in dir.list(recursive: true, followLinks: false)) {
          if (file is File) {
            total += await file.length();
          }
        }
      }
    } catch (_) {}
    return total;
  }

  Future<void> _clearCache() async {
    setState(() => _clearingCache = true);
    try {
      final tempDir = await getTemporaryDirectory();
      if (await tempDir.exists()) {
        await for (final entity in tempDir.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تفريغ الذاكرة المؤقتة بنجاح'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _clearingCache = false);
        _calculateStorage();
      }
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 ميغابايت';
    final mb = bytes / (1024 * 1024);
    if (mb < 0.1) return '${(bytes / 1024).toStringAsFixed(1)} كيلوبايت';
    return '${mb.toStringAsFixed(1)} ميغابايت';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: AppCard.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // مقبض السحب
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppCard.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // العنوان
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.tealDeep.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.storage_rounded,
                  color: AppColors.tealDeep,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'إدارة مساحة التخزين',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'مراقبة استهلاك المساحة والتحكم بالتنزيلات والكاش',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            // إجمالي الحجم
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surface2Dark : AppColors.paper2,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppCard.border(context),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'المساحة المستخدمة حالياً',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatBytes(_cacheSizeBytes + _audioSizeBytes),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    tooltip: 'تحديث الحساب',
                    onPressed: _calculateStorage,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // بند الذاكرة المؤقتة (الكاش)
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.cached_rounded, color: AppColors.goldDeep),
                title: const Text('الذاكرة المؤقتة (الكاش)'),
                subtitle: Text('الملفات المؤقتة وصور المشاركة: ${_formatBytes(_cacheSizeBytes)}'),
                trailing: _clearingCache
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : OutlinedButton(
                        onPressed: _cacheSizeBytes > 0 ? _clearCache : null,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('تنظيف'),
                      ),
              ),
            ),
            const SizedBox(height: 10),

            // بند التلاوات الصوتية المحملة
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.audiotrack_rounded, color: AppColors.tealDeep),
                title: const Text('التلاوات الصوتية المحمّلة'),
                subtitle: Text('سور المصحف المسموعة دون إنترنت: ${_formatBytes(_audioSizeBytes)}'),
                trailing: TextButton.icon(
                  icon: const Icon(Icons.chevron_left_rounded, size: 18),
                  label: const Text('إدارة'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AudioDownloadsScreen()),
                    );
                  },
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],
        ),
      ),
    );
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../core/theme/app_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/widgets/app_confirmation_dialog.dart';
import '../audio/audio_downloads_screen.dart';
import '../hifz/quran_recitation_model_service.dart';
import '../mushaf/font_download_screen.dart';
import '../prayer/adhan_download_service.dart';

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
  int _adhanSizeBytes = 0;
  int _fontsSizeBytes = 0;
  int _tafsirSizeBytes = 0;
  int _recitationModelBytes = 0;
  bool _clearingCache = false;
  bool _clearingAdhan = false;
  bool _clearingTafsir = false;
  bool _clearingRecitationModel = false;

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
      final adhanDir = Directory(p.join(appDocDir.path, 'adhan_voices'));
      final adhanBytes = await adhanDir.exists() ? await _getDirSize(adhanDir) : 0;
      final fontsDir = Directory(p.join(appDocDir.path, 'mushaf_fonts'));
      final fontsBytes = await fontsDir.exists() ? await _getDirSize(fontsDir) : 0;
      final tafsirDir = Directory(p.join(appDocDir.path, 'tafsir_packs'));
      final tafsirBytes = await tafsirDir.exists() ? await _getDirSize(tafsirDir) : 0;
      final recitationModelBytes =
          await QuranRecitationModelService.instance.totalDownloadedBytes();

      if (mounted) {
        setState(() {
          _cacheSizeBytes = cacheBytes;
          _audioSizeBytes = audioBytes;
          _adhanSizeBytes = adhanBytes;
          _fontsSizeBytes = fontsBytes;
          _tafsirSizeBytes = tafsirBytes;
          _recitationModelBytes = recitationModelBytes;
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

  Future<bool> _confirmDelete(String title, String message) async {
    final res = await AppConfirmationDialog.show(
      context,
      title: title,
      message: message,
      confirmLabel: 'حذف',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    return res == true;
  }

  Future<void> _clearAdhanVoices() async {
    if (!await _confirmDelete('حذف أصوات الأذان؟', 'سيتم حذف جميع أصوات المؤذنين المحمّلة إضافياً ويمكنك إعادة تنزيلها لاحقاً.')) return;
    setState(() => _clearingAdhan = true);
    try {
      final appDocDir = await getApplicationDocumentsDirectory();
      final adhanDir = Directory(p.join(appDocDir.path, 'adhan_voices'));
      if (await adhanDir.exists()) {
        await for (final entity in adhanDir.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
      await ref.read(adhanDownloadedVoicesProvider.notifier).refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حذف أصوات الأذان المحمّلة'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _clearingAdhan = false);
        _calculateStorage();
      }
    }
  }

  Future<void> _clearTafsirPacks() async {
    if (!await _confirmDelete('حذف حزم التفسير؟', 'سيتم حذف التفاسير المحمّلة محلياً ويمكنك إعادة تنزيلها لاحقاً.')) return;
    setState(() => _clearingTafsir = true);
    try {
      final appDocDir = await getApplicationDocumentsDirectory();
      final tafsirDir = Directory(p.join(appDocDir.path, 'tafsir_packs'));
      if (await tafsirDir.exists()) {
        await for (final entity in tafsirDir.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حذف حزم التفسير المحمّلة'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _clearingTafsir = false);
        _calculateStorage();
      }
    }
  }

  Future<void> _clearRecitationModel() async {
    if (!await _confirmDelete('حذف نموذج التسميع؟', 'سيتم حذف ملفات النموذج المحلي للمراجعة الصوتية.')) return;
    setState(() => _clearingRecitationModel = true);
    try {
      await QuranRecitationModelService.instance.deleteAllModels();
      ref.invalidate(quranAsrModelPathsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حذف نموذج التسميع الصوتي المحلي'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _clearingRecitationModel = false);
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
    final tealAccent = isDark ? AppColors.greenOnDark : AppColors.tealDeep;
    final goldAccent = isDark ? AppColors.goldOnDark : AppColors.goldDeep;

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
                  color: tealAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.storage_rounded,
                  color: tealAccent,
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
                          _formatBytes(
                            _cacheSizeBytes +
                                _audioSizeBytes +
                                _adhanSizeBytes +
                                _fontsSizeBytes +
                                _tafsirSizeBytes +
                                _recitationModelBytes,
                          ),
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
                leading: Icon(Icons.cached_rounded, color: goldAccent),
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
                leading: Icon(Icons.audiotrack_rounded, color: tealAccent),
                title: const Text('التلاوات الصوتية المحمّلة'),
                subtitle: Text('سور المصحف المسموعة دون إنترنت: ${_formatBytes(_audioSizeBytes)}'),
                trailing: TextButton.icon(
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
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
            const SizedBox(height: 10),

            // بند خطوط المصحف العثماني
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.font_download_outlined, color: tealAccent),
                title: const Text('خطوط صفحات المصحف (QCF)'),
                subtitle: Text('حزم الخطوط العثمانية المحمّلة: ${_formatBytes(_fontsSizeBytes)}'),
                trailing: TextButton.icon(
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                  label: const Text('إدارة'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const FontDownloadScreen()),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),

            // بند حزم التفسير
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.menu_book_outlined, color: goldAccent),
                title: const Text('حزم التفاسير المحمّلة'),
                subtitle: Text('ملفات التفسير المحلية: ${_formatBytes(_tafsirSizeBytes)}'),
                trailing: _clearingTafsir
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : OutlinedButton(
                        onPressed: _tafsirSizeBytes > 0 ? _clearTafsirPacks : null,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('حذف'),
                      ),
              ),
            ),
            const SizedBox(height: 10),

            // بند أصوات الأذان المحمّلة
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.graphic_eq_rounded, color: goldAccent),
                title: const Text('أصوات الأذان المحمّلة'),
                subtitle: Text('مؤذنو الخلفية المضافون: ${_formatBytes(_adhanSizeBytes)}'),
                trailing: _clearingAdhan
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : OutlinedButton(
                        onPressed: _adhanSizeBytes > 0 ? _clearAdhanVoices : null,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('حذف'),
                      ),
              ),
            ),
            const SizedBox(height: 10),

            // بند نموذج التسميع الصوتي المحلي
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.mic_none_rounded, color: tealAccent),
                title: const Text('نموذج التسميع الصوتي المحلي'),
                subtitle: Text(
                  'ملفات الذكاء الاصطناعي للمراجعة: ${_formatBytes(_recitationModelBytes)}',
                ),
                trailing: _clearingRecitationModel
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : OutlinedButton(
                        onPressed: _recitationModelBytes > 0
                            ? _clearRecitationModel
                            : null,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('حذف'),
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

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_colors.dart';

/// خدمة التحديث التلقائي المباشر من مستودع GitHub العام (`Abdelrahman-Zeyadeh/humam-app`)
/// دون فتح متصفح خارجي ودون إعادة تنزيل نفس الحزمة المحفوظة مسبقاً على الجهاز.
class GithubUpdateService {
  GithubUpdateService._();

  static final GithubUpdateService instance = GithubUpdateService._();

  static const String _releasesListUrl =
      'https://api.github.com/repos/Abdelrahman-Zeyadeh/humam-app/releases?per_page=15';
  static const MethodChannel _channel = MethodChannel('com.humam.humam_app/updater');

  static const String _prefDownloadedTag = 'github_update_downloaded_tag';
  static const String _prefDownloadedPath = 'github_update_downloaded_path';
  static const String _prefDownloadedSize = 'github_update_downloaded_size';
  static const String _prefSnoozedTag = 'github_update_snoozed_tag';
  static const String _prefSnoozedAt = 'github_update_snoozed_at_ms';

  static const String fallbackVersion = '1.0.5';

  bool _checking = false;
  bool _dialogVisible = false;
  bool _checkedStartupOnce = false;

  /// فحص غير معطِّل عند الإقلاع (مرة واحدة لكل جلسة ما لم يرفض المستخدم التنبيه قبل أقل من ١٢ ساعة).
  Future<void> checkForUpdateOnStartup(BuildContext context) async {
    if (_checkedStartupOnce || !Platform.isAndroid) return;
    _checkedStartupOnce = true;
    await Future<void>.delayed(const Duration(seconds: 4));
    if (!context.mounted) return;
    await checkForUpdate(context, manual: false);
  }

  /// يجلب الإصدار الحالي المثبّت على الجهاز عبر Android PackageManager.
  Future<String> getInstalledVersion() async {
    if (!Platform.isAndroid) return fallbackVersion;
    try {
      final v = await _channel.invokeMethod<String>('getAppVersion');
      if (v != null && v.trim().isNotEmpty) return v.trim();
    } catch (_) {}
    return fallbackVersion;
  }

  /// يقارن رقمَي إصدار دلاليَّين (`> 0` يعني `a` أحدث من `b`).
  static int compareVersions(String a, String b) {
    final pa = _parseVersionParts(a);
    final pb = _parseVersionParts(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  static List<int> _parseVersionParts(String raw) {
    var clean = raw.trim().toLowerCase();
    if (clean.startsWith('v')) clean = clean.substring(1);
    final plusIdx = clean.indexOf('+');
    if (plusIdx >= 0) clean = clean.substring(0, plusIdx);
    final dashIdx = clean.indexOf('-');
    if (dashIdx >= 0) clean = clean.substring(0, dashIdx);
    return clean
        .split('.')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .toList();
  }

  Future<void> checkForUpdate(
    BuildContext context, {
    bool manual = false,
  }) async {
    if (_checking || _dialogVisible) return;
    if (!Platform.isAndroid) {
      if (manual && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('التحديث المباشر لحزم APK متاح على نظام أندرويد فقط'),
          ),
        );
      }
      return;
    }

    _checking = true;
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'HumamApp-Updater',
          },
        ),
      );
      final resp = await dio.get<List<dynamic>>(_releasesListUrl);
      final releases = resp.data;
      if (releases == null) {
        if (manual && context.mounted) {
          _showSnack(context, 'تعذّر قراءة بيانات الإصدار من الخادم');
        }
        return;
      }

      // لأن المستودع يستضيف أيضاً إصدارات للبيانات (fonts-v1 / hadith-v1 / Tafsir-v1)،
      // نبحث هنا تحديداً عن أحدث إصدار تطبيقي مستقر يحوي حزمة `.apk` فعلية.
      Map<String, dynamic>? latestAppRelease;
      Map<String, dynamic>? apkAsset;
      for (final item in releases) {
        if (item is! Map<String, dynamic>) continue;
        if (item['draft'] == true || item['prerelease'] == true) continue;
        final assets = (item['assets'] as List?) ?? const [];
        Map<String, dynamic>? foundApk;
        for (final rawAsset in assets) {
          if (rawAsset is Map<String, dynamic>) {
            final name = (rawAsset['name'] as String? ?? '').toLowerCase();
            if (name.endsWith('.apk') &&
                (rawAsset['browser_download_url'] as String? ?? '').isNotEmpty) {
              foundApk = rawAsset;
              if (name.contains('universal') || name.contains('release')) break;
            }
          }
        }
        if (foundApk != null) {
          latestAppRelease = item;
          apkAsset = foundApk;
          break;
        }
      }

      final currentVersion = await getInstalledVersion();
      if (latestAppRelease == null || apkAsset == null) {
        await _cleanupDownloadedApks();
        if (manual && context.mounted) {
          _showSnack(
            context,
            'تطبيق هُمَام محدَّث بالفعل (الإصدار $currentVersion)',
          );
        }
        return;
      }

      final tagName = (latestAppRelease['tag_name'] as String? ?? '').trim();
      final body = (latestAppRelease['body'] as String? ?? '').trim();

      if (tagName.isEmpty || compareVersions(tagName, currentVersion) <= 0) {
        await _cleanupDownloadedApks();
        if (manual && context.mounted) {
          _showSnack(
            context,
            'تطبيق هُمَام محدَّث بالفعل (الإصدار $currentVersion)',
          );
        }
        return;
      }

      final downloadUrl = apkAsset['browser_download_url'] as String;
      final assetSize = (apkAsset['size'] as num?)?.toInt() ?? 0;

      final prefs = await SharedPreferences.getInstance();
      if (!manual) {
        final snoozedTag = prefs.getString(_prefSnoozedTag);
        final snoozedAtMs = prefs.getInt(_prefSnoozedAt) ?? 0;
        if (snoozedTag == tagName &&
            DateTime.now().millisecondsSinceEpoch - snoozedAtMs <
                const Duration(hours: 12).inMilliseconds) {
          return;
        }
      }

      // التحقق هل الحزمة محمَّلة مسبقاً وبسليمتها على الجهاز (تجنّب إعادة التنزيل)
      String? readyLocalPath;
      final cachedTag = prefs.getString(_prefDownloadedTag);
      final cachedPath = prefs.getString(_prefDownloadedPath);
      final cachedSize = prefs.getInt(_prefDownloadedSize) ?? 0;
      if (cachedTag == tagName && cachedPath != null && cachedPath.isNotEmpty) {
        final file = File(cachedPath);
        if (file.existsSync()) {
          final len = file.lengthSync();
          final matchesExpected =
              (assetSize > 0 && len == assetSize) ||
              (assetSize <= 0 && cachedSize > 0 && len == cachedSize) ||
              (assetSize <= 0 && len > 1000000);
          if (matchesExpected) {
            readyLocalPath = cachedPath;
          }
        }
      }

      if (!context.mounted) return;
      _dialogVisible = true;
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (_) => _GithubUpdateDialog(
          currentVersion: currentVersion,
          latestTag: tagName,
          releaseNotes: body,
          downloadUrl: downloadUrl,
          assetSizeBytes: assetSize,
          preDownloadedPath: readyLocalPath,
        ),
      );
      _dialogVisible = false;
    } on DioException catch (_) {
      if (manual && context.mounted) {
        _showSnack(
          context,
          'تعذّر التحقق من التحديثات — تأكد من اتصالك بالإنترنت',
        );
      }
    } catch (_) {
      if (manual && context.mounted) {
        _showSnack(context, 'حدث خطأ أثناء التحقق من التحديثات');
      }
    } finally {
      _checking = false;
      _dialogVisible = false;
    }
  }

  static Future<void> markSnoozed(String tag) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefSnoozedTag, tag);
    await prefs.setInt(_prefSnoozedAt, DateTime.now().millisecondsSinceEpoch);
  }

  static Future<String> _getCacheDir() async {
    try {
      final dir = await _channel.invokeMethod<String>('getAppCacheDir');
      if (dir != null && dir.isNotEmpty) return dir;
    } catch (_) {}
    return Directory.systemTemp.path;
  }

  static Future<void> _cleanupDownloadedApks({String? keepPath}) async {
    try {
      final cachePath = await _getCacheDir();
      final dir = Directory(cachePath);
      if (dir.existsSync()) {
        for (final entry in dir.listSync()) {
          if (entry is File &&
              entry.path.contains('humam_update_') &&
              entry.path != keepPath) {
            entry.deleteSync();
          }
        }
      }
      if (keepPath == null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_prefDownloadedTag);
        await prefs.remove(_prefDownloadedPath);
        await prefs.remove(_prefDownloadedSize);
      }
    } catch (_) {}
  }

  static Future<String> downloadUpdateApk({
    required String tagName,
    required String url,
    required int expectedSize,
    required void Function(int received, int total) onProgress,
    required CancelToken cancelToken,
  }) async {
    final cacheDir = await _getCacheDir();
    final safeTag = tagName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final finalPath = '$cacheDir${Platform.pathSeparator}humam_update_$safeTag.apk';
    final tmpPath = '$finalPath.part';

    final finalFile = File(finalPath);
    if (finalFile.existsSync()) {
      final len = finalFile.lengthSync();
      if ((expectedSize > 0 && len == expectedSize) ||
          (expectedSize <= 0 && len > 1000000)) {
        return finalPath;
      }
      finalFile.deleteSync();
    }

    await _cleanupDownloadedApks(keepPath: finalPath);

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 10),
        headers: const {'User-Agent': 'HumamApp-Updater'},
      ),
    );
    await dio.download(
      url,
      tmpPath,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
    );

    final tmpFile = File(tmpPath);
    if (!tmpFile.existsSync() || tmpFile.lengthSync() < 500000) {
      throw Exception('ملف التحديث المحمّل غير مكتمل');
    }
    await tmpFile.rename(finalPath);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefDownloadedTag, tagName);
    await prefs.setString(_prefDownloadedPath, finalPath);
    await prefs.setInt(_prefDownloadedSize, File(finalPath).lengthSync());
    return finalPath;
  }

  static Future<Map<String, dynamic>> installLocalApk(String path) async {
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'installApk',
      {'path': path},
    );
    return res ?? const {'status': 'error', 'message': 'استجابة غير متوقعة'};
  }

  static void _showSnack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _GithubUpdateDialog extends StatefulWidget {
  const _GithubUpdateDialog({
    required this.currentVersion,
    required this.latestTag,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.assetSizeBytes,
    this.preDownloadedPath,
  });

  final String currentVersion;
  final String latestTag;
  final String releaseNotes;
  final String downloadUrl;
  final int assetSizeBytes;
  final String? preDownloadedPath;

  @override
  State<_GithubUpdateDialog> createState() => _GithubUpdateDialogState();
}

class _GithubUpdateDialogState extends State<_GithubUpdateDialog> {
  final CancelToken _cancelToken = CancelToken();
  late String? _readyApkPath = widget.preDownloadedPath;
  bool _downloading = false;
  double _progress = 0.0;
  String? _statusMessage;
  bool _needsInstallPerm = false;

  @override
  void dispose() {
    if (_downloading && !_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    super.dispose();
  }

  Future<void> _startOrInstall() async {
    if (_downloading) return;

    if (_readyApkPath != null && File(_readyApkPath!).existsSync()) {
      await _triggerInstall(_readyApkPath!);
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0.0;
      _statusMessage = 'جارٍ تنزيل التحديث داخل التطبيق...';
      _needsInstallPerm = false;
    });

    try {
      final path = await GithubUpdateService.downloadUpdateApk(
        tagName: widget.latestTag,
        url: widget.downloadUrl,
        expectedSize: widget.assetSizeBytes,
        cancelToken: _cancelToken,
        onProgress: (received, total) {
          if (!mounted) return;
          final effectiveTotal = total > 0 ? total : widget.assetSizeBytes;
          if (effectiveTotal > 0) {
            setState(() {
              _progress = (received / effectiveTotal).clamp(0.0, 1.0);
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _readyApkPath = path;
        _progress = 1.0;
        _statusMessage = 'اكتمل تنزيل الحزمة بنجاح، جارٍ فتح المثبّت...';
      });
      await _triggerInstall(path);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return;
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusMessage = 'فشل تنزيل التحديث — تحقق من الإنترنت وحاول مجدداً';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusMessage = 'تعذّر تجهيز ملف التحديث: $e';
      });
    }
  }

  Future<void> _triggerInstall(String path) async {
    final res = await GithubUpdateService.installLocalApk(path);
    if (!mounted) return;
    final status = res['status'] as String?;
    if (status == 'needs_permission') {
      setState(() {
        _needsInstallPerm = true;
        _statusMessage =
            'اسمح بتثبيت التطبيقات من هُمَام في الإعدادات ثم اضغط "تثبيت الآن"';
      });
    } else if (status == 'error') {
      setState(() {
        _statusMessage =
            (res['message'] as String?) ?? 'تعذّر تشغيل مثبت التحديث';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = themeAccent(context);
    final surface = isDark ? AppColors.surfaceDark : Colors.white;
    final sizeMb = widget.assetSizeBytes > 0
        ? '${(widget.assetSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : null;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.system_update_rounded, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'يتوفر تحديث جديد لهُمَام',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'من ${widget.currentVersion} إلى ${widget.latestTag}${sizeMb != null ? ' • $sizeMb' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.releaseNotes.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accent.withValues(alpha: 0.18)),
                  ),
                  child: Text(
                    widget.releaseNotes,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, height: 1.5),
                  ),
                ),
              if (_readyApkPath != null && !_downloading) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.download_done_rounded,
                      size: 18,
                      color: AppColors.green,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'ملف التحديث محمّل وجاهز على جهازك (لن يُعاد تنزيله)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_downloading) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    minHeight: 8,
                    valueColor: AlwaysStoppedAnimation(accent),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${(_progress * 100).toStringAsFixed(0)}%',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _needsInstallPerm ? AppColors.goldDeep : null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (_downloading) {
                _cancelToken.cancel();
              } else {
                GithubUpdateService.markSnoozed(widget.latestTag);
              }
              Navigator.pop(context);
            },
            child: Text(_downloading ? 'إلغاء التنزيل' : 'لاحقاً'),
          ),
          FilledButton.icon(
            onPressed: _downloading ? null : _startOrInstall,
            icon: Icon(
              _readyApkPath != null
                  ? Icons.install_mobile_rounded
                  : Icons.download_rounded,
              size: 18,
            ),
            label: Text(
              _readyApkPath != null
                  ? 'تثبيت التحديث الآن'
                  : 'تنزيل وتثبيت الآن',
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async' show StreamSubscription;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/data/user/location_prefs.dart';
import '../../../core/data/user/user_prefs.dart';
import '../../../core/text/time_format.dart' show toArabicDigits;
import '../../../core/theme/app_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../notifications/adhan_notification_prefs.dart';
import '../adhan_download_service.dart';
import '../adhan_voices.dart';
import '../prayer_location_controller.dart' show rescheduleAdhanNotifications;
import '../prayer_times_service.dart';

/// ورقة سفلية لاختيار مؤذن مخصَّص لصلاة واحدة بعينها.
void showVoicePickerForMoment(
  BuildContext context,
  WidgetRef ref,
  LocationPrefs prefs,
  PrayerMoment moment,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppCard.surface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return _VoicePickerContent(
        prefs: prefs,
        moment: moment,
        sheetCtx: sheetCtx,
      );
    },
  );
}

/// ورقة سفلية موحّدة لاختيار المؤذن الافتراضي لجميع الصلوات (تُستخدَم من الإعدادات).
void showGlobalAdhanVoicePicker(
  BuildContext context,
  WidgetRef ref,
  LocationPrefs prefs,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppCard.surface(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return _VoicePickerContent(
        prefs: prefs,
        moment: null,
        sheetCtx: sheetCtx,
      );
    },
  );
}

class _VoicePickerContent extends ConsumerStatefulWidget {
  const _VoicePickerContent({
    required this.prefs,
    required this.moment,
    required this.sheetCtx,
  });

  final LocationPrefs prefs;
  final PrayerMoment? moment;
  final BuildContext sheetCtx;

  @override
  ConsumerState<_VoicePickerContent> createState() =>
      _VoicePickerContentState();
}

class _VoicePickerContentState extends ConsumerState<_VoicePickerContent> {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _playerSub;
  String? _playingVoiceId;
  String? _loadingVoiceId;
  late bool _applyToAllPrayers;

  @override
  void initState() {
    super.initState();
    _applyToAllPrayers = widget.moment == null;
    _player = AudioPlayer();
    _playerSub = _player!.playerStateStream.listen((state) {
      if (!mounted) return;
      if (state.processingState == ProcessingState.completed) {
        setState(() {
          _playingVoiceId = null;
          _loadingVoiceId = null;
        });
      } else if (state.processingState == ProcessingState.loading ||
          state.processingState == ProcessingState.buffering) {
        if (_playingVoiceId != null && _loadingVoiceId == null) {
          setState(() => _loadingVoiceId = _playingVoiceId);
        }
      } else if (state.processingState == ProcessingState.ready &&
          state.playing &&
          _loadingVoiceId != null) {
        setState(() => _loadingVoiceId = null);
      }
    });
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    _player?.stop();
    _player?.dispose();
    super.dispose();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  Future<void> _togglePlay(AdhanVoice voice) async {
    if (_playingVoiceId == voice.id || _loadingVoiceId == voice.id) {
      await _player?.stop();
      if (mounted) {
        setState(() {
          _playingVoiceId = null;
          _loadingVoiceId = null;
        });
      }
      return;
    }

    try {
      await _player?.stop();
      if (mounted) {
        setState(() {
          _playingVoiceId = voice.id;
          _loadingVoiceId = voice.id;
        });
      }
      final path = await AdhanDownloadService.instance.getEffectiveAudioPath(
        voice,
      );
      if (path == null) {
        if (mounted) {
          setState(() {
            _playingVoiceId = null;
            _loadingVoiceId = null;
          });
        }
        _showSnack('لا يوجد ملف صوت متاح للمعاينة', isError: true);
        return;
      }
      if (path.startsWith('assets/')) {
        await _player?.setAsset(path);
      } else if (path.startsWith('http')) {
        await _player?.setUrl(path);
      } else {
        await _player?.setFilePath(path);
      }
      if (!mounted) return;
      setState(() => _loadingVoiceId = null);
      await _player?.play();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _playingVoiceId = null;
        _loadingVoiceId = null;
      });
      final raw = e.toString();
      final msg = raw.contains('404') || raw.contains('Source error')
          ? 'تعذّر معاينة "${voice.label}" — الملف غير متاح على الخادم حالياً أو تحقّق من الاتصال'
          : 'تعذّر تشغيل المعاينة لصوت "${voice.label}" — تحقّق من اتصالك بالإنترنت';
      _showSnack(msg, isError: true);
    }
  }

  Future<void> _downloadVoice(AdhanVoice voice) async {
    final outcome = await ref
        .read(adhanDownloadControllerProvider.notifier)
        .download(voice);
    if (!mounted || outcome.cancelled || outcome.inProgress) return;
    if (outcome.success) {
      _showSnack('تم تنزيل صوت "${voice.label}" بنجاح');
    } else {
      _showSnack(
        outcome.errorMessage ?? 'تعذّر تنزيل صوت "${voice.label}"',
        isError: true,
      );
    }
  }

  Future<void> _deleteVoice(AdhanVoice voice) async {
    if (_playingVoiceId == voice.id) {
      await _player?.stop();
      if (mounted) {
        setState(() {
          _playingVoiceId = null;
          _loadingVoiceId = null;
        });
      }
    }
    await AdhanDownloadService.instance.deleteVoice(voice.id);
    await ref.read(adhanDownloadedVoicesProvider.notifier).refresh();

    // إذا كان هناك أي صلاة تستخدم هذا الصوت المحذوف، نعيدها فوراً لنغمة النظام
    // ونعيد جدولة المنبّهات حتى لا يُشغَّل صوت قديم أو غير موجود.
    final userPrefs = ref.read(userPrefsProvider);
    var changed = false;
    if (userPrefs.adhanVoiceId == voice.id) {
      await userPrefs.setAdhanVoiceId('system');
      changed = true;
    }
    for (final m in PrayerMoment.values) {
      if (m.isPrayer && userPrefs.adhanVoiceFor(m.name) == voice.id) {
        await userPrefs.setAdhanVoiceFor(m.name, 'system');
        changed = true;
      }
    }
    if (changed) {
      ref.read(adhanVoiceVersionProvider.notifier).bump();
      ref.read(adhanNotificationVersionProvider.notifier).bump();
      if (widget.prefs.hasLocation) {
        await rescheduleAdhanNotifications(ref, widget.prefs);
      }
    }
    _showSnack('تم حذف ملف "${voice.label}" وتحديث جدولة الأذان');
  }

  Future<void> _selectVoice(AdhanVoice voice) async {
    await _player?.stop();
    if (mounted) {
      setState(() {
        _playingVoiceId = null;
        _loadingVoiceId = null;
      });
    }

    if (voice.assetPath == null && voice.remoteUrl != null) {
      final alreadyDownloaded =
          await AdhanDownloadService.instance.isDownloaded(voice.id);
      if (!alreadyDownloaded) {
        final outcome = await ref
            .read(adhanDownloadControllerProvider.notifier)
            .download(voice);
        if (!outcome.success) {
          if (!outcome.cancelled && !outcome.inProgress) {
            _showSnack(
              outcome.errorMessage ??
                  'تعذّر تنزيل صوت "${voice.label}" — تحقّق من اتصالك بالإنترنت',
              isError: true,
            );
          }
          return;
        }
      }
    }

    final userPrefs = ref.read(userPrefsProvider);
    final isAll = _applyToAllPrayers || widget.moment == null;
    if (isAll) {
      await userPrefs.clearPerPrayerVoices();
      await userPrefs.setAdhanVoiceId(voice.id);
    } else {
      await userPrefs.setAdhanVoiceFor(widget.moment!.name, voice.id);
    }

    ref.read(adhanVoiceVersionProvider.notifier).bump();
    ref.read(adhanNotificationVersionProvider.notifier).bump();

    // انتظار إعادة الجدولة الفعلية يمنع تشغيل صوت قديم في حال كان هناك
    // منبّه سابق لم يُلغَ بعد.
    if (widget.prefs.hasLocation) {
      try {
        await rescheduleAdhanNotifications(ref, widget.prefs);
      } catch (e) {
        _showSnack('تعذّر تحديث جدولة الأذان: $e', isError: true);
      }
    }

    final messenger = mounted ? ScaffoldMessenger.maybeOf(context) : null;
    if (widget.sheetCtx.mounted) {
      Navigator.of(widget.sheetCtx).pop();
    }
    if (isAll && messenger != null) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تم اعتماد مؤذن "${voice.label}" لجميع الصلوات الخمس'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(adhanVoiceVersionProvider);
    final downloadedVoices = ref.watch(adhanDownloadedVoicesProvider);
    final dlState = ref.watch(adhanDownloadControllerProvider);
    final userPrefs = ref.read(userPrefsProvider);
    final currentVoiceId = widget.moment != null
        ? userPrefs.adhanVoiceFor(widget.moment!.name)
        : adhanVoiceById(userPrefs.adhanVoiceId).id;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final accent = themeAccent(context);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppCard.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.moment != null
                  ? 'مؤذن صلاة ${widget.moment!.nameAr}'
                  : 'اختيار صوت الأذان (المؤذن)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                widget.moment != null
                    ? 'يُحفظ الاختيار لصلاة ${widget.moment!.nameAr} وتُعاد جدولة المنبّه فوراً'
                    : 'يُعتمد المؤذن المختار لجميع الصلوات الخمس وتُعاد الجدولة فوراً',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
            ),
            Divider(height: 18, color: AppCard.border(context)),
            Expanded(
              child: ListView.separated(
                itemCount: kAdhanVoices.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, indent: 16, endIndent: 16, color: AppCard.border(context)),
                itemBuilder: (ctx, idx) {
                  final voice = kAdhanVoices[idx];
                  final isSelected = voice.id == currentVoiceId;
                  final isPlaying = _playingVoiceId == voice.id;
                  final isLoading = _loadingVoiceId == voice.id;
                  final isDownloaded = downloadedVoices.contains(voice.id);
                  final progress = dlState.progressFor(voice.id);
                  final isDownloading = progress != null;
                  final errText = dlState.errorFor(voice.id);
                  final canPreview =
                      voice.assetPath != null || voice.remoteUrl != null;
                  final isRemote = voice.remoteUrl != null && !voice.isBundled;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: ListTile(
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              voice.label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isSelected ? accent : onSurface,
                              ),
                            ),
                          ),
                          if (isRemote && isDownloaded)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'محمّل',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (voice.subLabel != null)
                            Text(
                              voice.subLabel!,
                              style: TextStyle(
                                fontSize: 11,
                                color: onSurface.withValues(alpha: 0.62),
                              ),
                            ),
                          if (isDownloading) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: progress > 0 ? progress : null,
                                      minHeight: 4,
                                      color: accent,
                                      backgroundColor: AppCard.border(context),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${toArabicDigits((progress * 100).round())}٪',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                          ] else if (errText != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              errText,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Theme.of(context).colorScheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                      leading: canPreview
                          ? IconButton(
                              tooltip: isPlaying
                                  ? 'إيقاف الاستماع'
                                  : 'استماع لصوت المؤذن',
                              onPressed: () => _togglePlay(voice),
                              icon: isLoading
                                  ? SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: accent,
                                      ),
                                    )
                                  : Icon(
                                      isPlaying
                                          ? Icons.stop_circle_rounded
                                          : Icons.play_circle_fill_rounded,
                                      color: isPlaying
                                          ? Colors.redAccent
                                          : accent,
                                      size: 28,
                                    ),
                            )
                          : const SizedBox(width: 40),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isRemote && isDownloading)
                            IconButton(
                              tooltip: 'إلغاء التنزيل',
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: Colors.redAccent,
                              ),
                              onPressed: () => ref
                                  .read(adhanDownloadControllerProvider.notifier)
                                  .cancel(voice.id),
                            )
                          else if (isRemote && !isDownloaded)
                            IconButton(
                              tooltip: 'تنزيل صوت المؤذن',
                              icon: Icon(
                                Icons.cloud_download_outlined,
                                color: accent,
                                size: 22,
                              ),
                              onPressed: () => _downloadVoice(voice),
                            )
                          else if (isRemote && isDownloaded)
                            IconButton(
                              tooltip: 'حذف الملف المحمّل',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: onSurface.withValues(alpha: 0.45),
                                size: 20,
                              ),
                              onPressed: () => _deleteVoice(voice),
                            ),
                          Icon(
                            isSelected
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: isSelected
                                ? accent
                                : onSurface.withValues(alpha: 0.25),
                            size: 22,
                          ),
                        ],
                      ),
                      onTap: () => _selectVoice(voice),
                    ),
                  );
                },
              ),
            ),
            if (widget.moment != null) ...[
              Divider(height: 1, color: AppCard.border(context)),
              CheckboxListTile(
                value: _applyToAllPrayers,
                activeColor: accent,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'تطبيق على جميع الصلوات',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'عند التفعيل سيُعتمد المؤذن المختار لجميع الصلوات الخمس',
                  style: TextStyle(
                    fontSize: 11,
                    color: onSurface.withValues(alpha: 0.62),
                  ),
                ),
                onChanged: (v) =>
                    setState(() => _applyToAllPrayers = v ?? false),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// حالة كلمة داخل جلسة التسميع المباشر.
enum TasmeeWordStatus {
  pending,
  current,
  correct,
  harakat,
  wrong;

  static TasmeeWordStatus fromName(String? raw) => switch (raw) {
        'CURRENT' => TasmeeWordStatus.current,
        'CORRECT' => TasmeeWordStatus.correct,
        'HARAKAT' => TasmeeWordStatus.harakat,
        'WRONG' => TasmeeWordStatus.wrong,
        _ => TasmeeWordStatus.pending,
      };
}

/// سبب تنبيه التجويد عند كون الكلمة `harakat`.
enum TasmeeMistakeReason {
  none,
  vowel,
  madd,
  ghunnah,
  qalqalah;

  static TasmeeMistakeReason fromName(String? raw) => switch (raw) {
        'VOWEL' => TasmeeMistakeReason.vowel,
        'MADD' => TasmeeMistakeReason.madd,
        'GHUNNAH' => TasmeeMistakeReason.ghunnah,
        'QALQALAH' => TasmeeMistakeReason.qalqalah,
        _ => TasmeeMistakeReason.none,
      };
}

class TasmeeWord {
  const TasmeeWord({
    required this.text,
    required this.spokenText,
    required this.status,
    required this.reason,
    required this.excluded,
  });

  final String text;
  final String spokenText;
  final TasmeeWordStatus status;
  final TasmeeMistakeReason reason;
  final bool excluded;

  factory TasmeeWord.fromMap(Map<dynamic, dynamic> map) {
    return TasmeeWord(
      text: (map['text'] as String?) ?? '',
      spokenText: (map['spokenText'] as String?) ?? '',
      status: TasmeeWordStatus.fromName(map['status'] as String?),
      reason: TasmeeMistakeReason.fromName(map['reason'] as String?),
      excluded: (map['excluded'] as bool?) ?? false,
    );
  }
}

class TasmeeAyah {
  const TasmeeAyah({
    required this.number,
    required this.isComplete,
    required this.words,
  });

  final int number;
  final bool isComplete;
  final List<TasmeeWord> words;

  factory TasmeeAyah.fromMap(Map<dynamic, dynamic> map) {
    final rawWords = (map['words'] as List<dynamic>?) ?? const <dynamic>[];
    return TasmeeAyah(
      number: (map['number'] as num?)?.toInt() ?? 0,
      isComplete: (map['isComplete'] as bool?) ?? false,
      words: rawWords
          .whereType<Map<dynamic, dynamic>>()
          .map(TasmeeWord.fromMap)
          .toList(growable: false),
    );
  }
}

sealed class TasmeeEvent {
  const TasmeeEvent();
}

class TasmeeProgressEvent extends TasmeeEvent {
  const TasmeeProgressEvent({
    required this.ayahs,
    required this.currentAyah,
    this.isComplete = false,
  });

  final List<TasmeeAyah> ayahs;
  final int currentAyah;
  final bool isComplete;
}

class TasmeeListeningEvent extends TasmeeEvent {
  const TasmeeListeningEvent();
}

class TasmeeLevelEvent extends TasmeeEvent {
  const TasmeeLevelEvent({required this.level, required this.speech});
  final double level;
  final bool speech;
}

class TasmeeErrorEvent extends TasmeeEvent {
  const TasmeeErrorEvent(this.message);
  final String message;
}

class TasmeeCapabilitiesEvent extends TasmeeEvent {
  const TasmeeCapabilitiesEvent({required this.phonemeAvailable});
  final bool phonemeAvailable;
}

/// عميل Dart خفيف يتصل بمحرك `org.goldenquran:tasmee-engine:0.4.9`
/// الأصلي على أندرويد عبر `MethodChannel` / `EventChannel`.
class TasmeeNativeClient {
  TasmeeNativeClient();

  static const MethodChannel _methods =
      MethodChannel('com.humam.humam_app/tasmee');
  static const EventChannel _events =
      EventChannel('com.humam.humam_app/tasmee/events');

  static bool get isSupportedPlatform => Platform.isAndroid;

  Stream<TasmeeEvent> get events => _events.receiveBroadcastStream().map((raw) {
        final map = (raw is Map<dynamic, dynamic>) ? raw : const {};
        final type = map['type'] as String? ?? '';
        switch (type) {
          case 'progress':
            final rawAyahs = (map['ayahs'] as List<dynamic>?) ?? const [];
            return TasmeeProgressEvent(
              ayahs: rawAyahs
                  .whereType<Map<dynamic, dynamic>>()
                  .map(TasmeeAyah.fromMap)
                  .toList(growable: false),
              currentAyah: (map['currentAyah'] as num?)?.toInt() ?? 0,
            );
          case 'complete':
            final rawAyahs = (map['ayahs'] as List<dynamic>?) ?? const [];
            return TasmeeProgressEvent(
              ayahs: rawAyahs
                  .whereType<Map<dynamic, dynamic>>()
                  .map(TasmeeAyah.fromMap)
                  .toList(growable: false),
              currentAyah: rawAyahs.isEmpty ? 0 : rawAyahs.length - 1,
              isComplete: true,
            );
          case 'listening':
            return const TasmeeListeningEvent();
          case 'capabilities':
            return TasmeeCapabilitiesEvent(
              phonemeAvailable: (map['phonemeAvailable'] as bool?) ?? true,
            );
          case 'level':
            return TasmeeLevelEvent(
              level: ((map['level'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
              speech: (map['speech'] as bool?) ?? false,
            );
          case 'error':
            return TasmeeErrorEvent((map['message'] as String?) ?? 'unknown');
          default:
            return const TasmeeErrorEvent('unknown_event');
        }
      });

  Future<List<TasmeeAyah>> loadSession({
    required int sura,
    required int fromAyah,
    required int toAyah,
    required Map<String, List<String>> ayahWords,
    bool autoStart = false,
  }) async {
    final res = await _methods.invokeMapMethod<String, dynamic>(
      'loadSession',
      {
        'sura': sura,
        'fromAyah': fromAyah,
        'toAyah': toAyah,
        'ayahWords': ayahWords,
        'autoStart': autoStart,
      },
    );
    final rawAyahs = (res?['ayahs'] as List<dynamic>?) ?? const [];
    return rawAyahs
        .whereType<Map<dynamic, dynamic>>()
        .map(TasmeeAyah.fromMap)
        .toList(growable: false);
  }

  Future<bool> start() async {
    return (await _methods.invokeMethod<bool>('start')) ?? false;
  }

  Future<bool> stop() async {
    return (await _methods.invokeMethod<bool>('stop')) ?? false;
  }

  Future<List<TasmeeAyah>> reset() async {
    final res = await _methods.invokeMapMethod<String, dynamic>('reset');
    final rawAyahs = (res?['ayahs'] as List<dynamic>?) ?? const [];
    return rawAyahs
        .whereType<Map<dynamic, dynamic>>()
        .map(TasmeeAyah.fromMap)
        .toList(growable: false);
  }

  Future<void> release() async {
    try {
      await _methods.invokeMethod<bool>('release');
    } catch (_) {}
  }

  /// تقسيم نص الآية العثماني إلى كلمات مطابقة لجدول `word_spans.json`
  /// مع إزالة علامات الوقف والسجدة المنفردة ومحارف الاتجاه الخفية.
  static List<String> splitDisplayWords(String textUthmani) {
    final markerOnly = RegExp(r'^[\u06D6-\u06ED\u06DD\u06DE\u06E9]+$');
    final bidiMarks = RegExp(r'[\u200E\u200F\u202A-\u202E\u2066-\u2069]');
    return textUthmani
        .replaceAll(bidiMarks, '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty && !markerOnly.hasMatch(token))
        .toList(growable: false);
  }
}

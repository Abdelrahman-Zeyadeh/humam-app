import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'user_prefs.dart' show sharedPreferencesProvider;

/// نموذج حفظ عنصر المفضلة للدروس
class DuroosFavoriteItem {
  const DuroosFavoriteItem({
    required this.id,
    required this.title,
    required this.scholarName,
    this.audioUrl,
    this.midadLessonId,
    this.midadEntryType = 'lesson',
    this.midadIsRecitation = false,
    required this.addedAt,
  });

  final String id;
  final String title;
  final String scholarName;
  final String? audioUrl;
  final int? midadLessonId;
  final String midadEntryType;
  final bool midadIsRecitation;
  final DateTime addedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'scholarName': scholarName,
        'audioUrl': audioUrl,
        'midadLessonId': midadLessonId,
        'midadEntryType': midadEntryType,
        'midadIsRecitation': midadIsRecitation,
        'addedAt': addedAt.toIso8601String(),
      };

  factory DuroosFavoriteItem.fromJson(Map<String, dynamic> json) =>
      DuroosFavoriteItem(
        id: json['id'] as String,
        title: json['title'] as String,
        scholarName: json['scholarName'] as String? ?? '',
        audioUrl: json['audioUrl'] as String?,
        midadLessonId: json['midadLessonId'] as int?,
        midadEntryType: json['midadEntryType'] as String? ?? 'lesson',
        midadIsRecitation: json['midadIsRecitation'] as bool? ?? false,
        addedAt: DateTime.tryParse(json['addedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

/// نموذج سجل الاستماع والمشاهدة مع مؤشر الدقيقة/الثانية
class DuroosHistoryItem {
  const DuroosHistoryItem({
    required this.id,
    required this.title,
    required this.scholarName,
    this.audioUrl,
    this.midadLessonId,
    this.midadEntryType = 'lesson',
    this.midadIsRecitation = false,
    required this.positionSeconds,
    required this.totalDurationSeconds,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String scholarName;
  final String? audioUrl;
  final int? midadLessonId;
  final String midadEntryType;
  final bool midadIsRecitation;
  final int positionSeconds;
  final int totalDurationSeconds;
  final DateTime updatedAt;

  double get progress => totalDurationSeconds > 0
      ? (positionSeconds / totalDurationSeconds).clamp(0.0, 1.0)
      : 0.0;

  bool get isCompleted =>
      totalDurationSeconds > 0 &&
      positionSeconds >= (totalDurationSeconds - 15);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'scholarName': scholarName,
        'audioUrl': audioUrl,
        'midadLessonId': midadLessonId,
        'midadEntryType': midadEntryType,
        'midadIsRecitation': midadIsRecitation,
        'positionSeconds': positionSeconds,
        'totalDurationSeconds': totalDurationSeconds,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory DuroosHistoryItem.fromJson(Map<String, dynamic> json) =>
      DuroosHistoryItem(
        id: json['id'] as String,
        title: json['title'] as String,
        scholarName: json['scholarName'] as String? ?? '',
        audioUrl: json['audioUrl'] as String?,
        midadLessonId: json['midadLessonId'] as int?,
        midadEntryType: json['midadEntryType'] as String? ?? 'lesson',
        midadIsRecitation: json['midadIsRecitation'] as bool? ?? false,
        positionSeconds: json['positionSeconds'] as int? ?? 0,
        totalDurationSeconds: json['totalDurationSeconds'] as int? ?? 0,
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}

const _kFavoritesKey = 'duroos_favorites_list_v1';
const _kHistoryKey = 'duroos_history_list_v1';
const _kMaxHistoryItems = 50;

/// موفّر المفضلة للدروس والمحاضرات
class DuroosFavoritesNotifier extends Notifier<List<DuroosFavoriteItem>> {
  @override
  List<DuroosFavoriteItem> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getStringList(_kFavoritesKey) ?? const [];
    return raw
        .map((str) {
          try {
            return DuroosFavoriteItem.fromJson(
                jsonDecode(str) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<DuroosFavoriteItem>()
        .toList();
  }

  bool isFavorite(String id) => state.any((item) => item.id == id);

  Future<void> toggleFavorite({
    required String id,
    required String title,
    required String scholarName,
    String? audioUrl,
    int? midadLessonId,
    String midadEntryType = 'lesson',
    bool midadIsRecitation = false,
  }) async {
    final current = List<DuroosFavoriteItem>.from(state);
    final existingIdx = current.indexWhere((item) => item.id == id);

    if (existingIdx >= 0) {
      current.removeAt(existingIdx);
    } else {
      current.insert(
        0,
        DuroosFavoriteItem(
          id: id,
          title: title,
          scholarName: scholarName,
          audioUrl: audioUrl,
          midadLessonId: midadLessonId,
          midadEntryType: midadEntryType,
          midadIsRecitation: midadIsRecitation,
          addedAt: DateTime.now(),
        ),
      );
    }

    state = current;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(
      _kFavoritesKey,
      current.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }
}

final duroosFavoritesProvider =
    NotifierProvider<DuroosFavoritesNotifier, List<DuroosFavoriteItem>>(
  DuroosFavoritesNotifier.new,
);

/// موفّر سجل استماع الدروس والمحاضرات
class DuroosHistoryNotifier extends Notifier<List<DuroosHistoryItem>> {
  @override
  List<DuroosHistoryItem> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getStringList(_kHistoryKey) ?? const [];
    return raw
        .map((str) {
          try {
            return DuroosHistoryItem.fromJson(
                jsonDecode(str) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<DuroosHistoryItem>()
        .toList();
  }

  Future<void> recordProgress({
    required String id,
    required String title,
    required String scholarName,
    String? audioUrl,
    int? midadLessonId,
    String midadEntryType = 'lesson',
    bool midadIsRecitation = false,
    required int positionSeconds,
    required int totalDurationSeconds,
  }) async {
    if (positionSeconds < 3) return; // لا نسجل نقرات البداية الخاطفة

    final current = List<DuroosHistoryItem>.from(state);
    current.removeWhere((item) => item.id == id);

    current.insert(
      0,
      DuroosHistoryItem(
        id: id,
        title: title,
        scholarName: scholarName,
        audioUrl: audioUrl,
        midadLessonId: midadLessonId,
        midadEntryType: midadEntryType,
        midadIsRecitation: midadIsRecitation,
        positionSeconds: positionSeconds,
        totalDurationSeconds: totalDurationSeconds,
        updatedAt: DateTime.now(),
      ),
    );

    if (current.length > _kMaxHistoryItems) {
      current.removeRange(_kMaxHistoryItems, current.length);
    }

    state = current;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(
      _kHistoryKey,
      current.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }

  Future<void> clearHistory() async {
    state = const [];
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(_kHistoryKey);
  }
}

final duroosHistoryProvider =
    NotifierProvider<DuroosHistoryNotifier, List<DuroosHistoryItem>>(
  DuroosHistoryNotifier.new,
);

/// المحاضرة الأخيرة غير المكتملة لاستئنافها في الداشبورد
final duroosResumeLectureProvider = Provider<DuroosHistoryItem?>((ref) {
  final history = ref.watch(duroosHistoryProvider);
  if (history.isEmpty) return null;

  for (final item in history) {
    // أن يكون استمع لأكثر من 10 ثوانٍ ولم ينتهِ منها بالكامل
    if (item.positionSeconds >= 10 && !item.isCompleted) {
      return item;
    }
  }
  return null;
});

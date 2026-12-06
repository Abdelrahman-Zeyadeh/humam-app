import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'user_prefs.dart' show sharedPreferencesProvider;

/// نطاق البحث (قرآن، حديث، أذكار، موحد)
enum SearchScope {
  unified('search_history_unified_v1'),
  quran('search_history_quran_v1'),
  hadith('search_history_hadith_v1'),
  azkar('search_history_azkar_v1'),
  tools('search_history_tools_v1');

  const SearchScope(this.prefKey);
  final String prefKey;

  static SearchScope fromString(String val) {
    for (final s in values) {
      if (s.name == val) return s;
    }
    return SearchScope.unified;
  }
}

const int _kMaxHistoryItems = 12;

/// مزوّد إدارة سجل البحث المحفوظ لكل نطاق
class SearchHistoryNotifier extends Notifier<List<String>> {
  final SearchScope scope;
  SearchHistoryNotifier(this.scope);

  @override
  List<String> build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getStringList(scope.prefKey) ?? const [];
  }

  Future<void> addQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return;

    final current = List<String>.from(state);
    // إزالة الكلمة إن كانت موجودة مسبقاً، وإزالة أي مقاطع سابقة منها حُفظت أثناء الكتابة
    current.removeWhere((item) {
      final t = item.trim();
      return t == trimmed || (trimmed.startsWith(t) && t.length < trimmed.length);
    });
    current.insert(0, trimmed);

    if (current.length > _kMaxHistoryItems) {
      current.removeRange(_kMaxHistoryItems, current.length);
    }

    state = current;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(scope.prefKey, current);
  }

  Future<void> removeQuery(String query) async {
    final current = List<String>.from(state)..remove(query);
    state = current;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(scope.prefKey, current);
  }

  Future<void> clearAll() async {
    state = const [];
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(scope.prefKey);
  }
}

final searchHistoryProvider =
    NotifierProvider.family<SearchHistoryNotifier, List<String>, SearchScope>(
  (scope) => SearchHistoryNotifier(scope),
);

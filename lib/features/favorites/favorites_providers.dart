import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/user/user_database.dart';
import '../../core/data/user/user_providers.dart';

/// أنواع العناصر المدعومة في المفضلة الشاملة (لكل نوع مجلده الافتراضي الخاص).
class FavoriteItemTypes {
  const FavoriteItemTypes._();

  static const String ayah = 'ayah';
  static const String surah = 'surah';
  static const String dorarHadith = 'dorar_hadith';
  static const String localHadith = 'local_hadith';
  static const String tafsir = 'tafsir';

  static const List<({String type, String key, String nameAr, IconData icon})>
  defaults = [
    (
      type: ayah,
      key: 'default_ayah',
      nameAr: 'الآيات الكريمة',
      icon: Icons.auto_awesome_outlined,
    ),
    (
      type: surah,
      key: 'default_surah',
      nameAr: 'السور المفضلة',
      icon: Icons.menu_book_rounded,
    ),
    (
      type: dorarHadith,
      key: 'default_dorar_hadith',
      nameAr: 'أحاديث الدرر السنية',
      icon: Icons.verified_outlined,
    ),
    (
      type: localHadith,
      key: 'default_local_hadith',
      nameAr: 'أحاديث الكتب المحلية',
      icon: Icons.auto_stories_outlined,
    ),
    (
      type: tafsir,
      key: 'default_tafsir',
      nameAr: 'التفاسير المحفوظة',
      icon: Icons.library_books_outlined,
    ),
  ];

  static String labelFor(String itemType) {
    for (final d in defaults) {
      if (d.type == itemType) return d.nameAr;
    }
    return 'مجلد مخصّص';
  }

  static IconData iconFor(String? itemType) {
    for (final d in defaults) {
      if (d.type == itemType) return d.icon;
    }
    return Icons.folder_rounded;
  }
}

/// مستودع المفضلة الشاملة بنظام المجلدات فوق `UserDatabase`.
class FavoritesRepository {
  FavoritesRepository(this._db);
  final UserDatabase _db;

  Future<void> ensureDefaultFolders() async {
    final now = DateTime.now();
    for (final def in FavoriteItemTypes.defaults) {
      await _db
          .into(_db.favoriteFolders)
          .insert(
            FavoriteFoldersCompanion.insert(
              folderKey: def.key,
              nameAr: def.nameAr,
              itemType: Value(def.type),
              isDefault: const Value(true),
              createdAt: now,
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<List<FavoriteFolder>> allFolders() async {
    await ensureDefaultFolders();
    return (_db.select(_db.favoriteFolders)..orderBy([
          (t) => OrderingTerm.desc(t.isDefault),
          (t) => OrderingTerm.asc(t.id),
        ]))
        .get();
  }

  Future<FavoriteFolder?> defaultFolderForType(String itemType) async {
    await ensureDefaultFolders();
    final key = 'default_$itemType';
    return (_db.select(_db.favoriteFolders)
          ..where((t) => t.folderKey.equals(key)))
        .getSingleOrNull();
  }

  Future<int> createCustomFolder(String nameAr) async {
    final trimmed = nameAr.trim();
    if (trimmed.isEmpty) return -1;
    final key = 'custom_${DateTime.now().microsecondsSinceEpoch}';
    return _db
        .into(_db.favoriteFolders)
        .insert(
          FavoriteFoldersCompanion.insert(
            folderKey: key,
            nameAr: trimmed,
            isDefault: const Value(false),
            createdAt: DateTime.now(),
          ),
        );
  }

  Future<void> deleteCustomFolder(int folderId) async {
    final folder = await (_db.select(_db.favoriteFolders)
          ..where((t) => t.id.equals(folderId)))
        .getSingleOrNull();
    if (folder == null || folder.isDefault) return;
    // نقل العناصر لمجلد نوعها الافتراضي بدل حذفها مع المجلد
    final items = await (_db.select(_db.favorites)
          ..where((t) => t.folderId.equals(folderId)))
        .get();
    for (final item in items) {
      final fallback = await defaultFolderForType(item.itemType);
      await (_db.update(_db.favorites)..where((t) => t.id.equals(item.id)))
          .write(FavoritesCompanion(folderId: Value(fallback?.id)));
    }
    await (_db.delete(_db.favoriteFolders)
          ..where((t) => t.id.equals(folderId)))
        .go();
  }

  Future<bool> isFavorite({
    required String itemType,
    required String itemKey,
  }) async {
    final row = await (_db.select(_db.favorites)
          ..where(
            (t) => t.itemType.equals(itemType) & t.itemKey.equals(itemKey),
          ))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> addFavorite({
    required String itemType,
    required String itemKey,
    required String title,
    required String bodyText,
    String? sourceMeta,
    int? folderId,
    int? refId,
    int? refSubId,
  }) async {
    final targetFolderId =
        folderId ?? (await defaultFolderForType(itemType))?.id;
    await _db
        .into(_db.favorites)
        .insert(
          FavoritesCompanion.insert(
            itemType: itemType,
            itemKey: itemKey,
            folderId: Value(targetFolderId),
            title: title,
            bodyText: bodyText,
            sourceMeta: Value(sourceMeta),
            refId: Value(refId),
            refSubId: Value(refSubId),
            createdAt: DateTime.now(),
          ),
          onConflict: DoUpdate(
            (old) => FavoritesCompanion(
              folderId: Value(targetFolderId),
              title: Value(title),
              bodyText: Value(bodyText),
              sourceMeta: Value(sourceMeta),
              refId: Value(refId),
              refSubId: Value(refSubId),
            ),
            target: [_db.favorites.itemType, _db.favorites.itemKey],
          ),
        );
  }

  Future<bool> toggleFavorite({
    required String itemType,
    required String itemKey,
    required String title,
    required String bodyText,
    String? sourceMeta,
    int? folderId,
    int? refId,
    int? refSubId,
  }) async {
    final exists = await isFavorite(itemType: itemType, itemKey: itemKey);
    if (exists) {
      await removeFavorite(itemType: itemType, itemKey: itemKey);
      return false;
    }
    await addFavorite(
      itemType: itemType,
      itemKey: itemKey,
      title: title,
      bodyText: bodyText,
      sourceMeta: sourceMeta,
      folderId: folderId,
      refId: refId,
      refSubId: refSubId,
    );
    return true;
  }

  Future<void> removeFavorite({
    required String itemType,
    required String itemKey,
  }) async {
    await (_db.delete(_db.favorites)
          ..where(
            (t) => t.itemType.equals(itemType) & t.itemKey.equals(itemKey),
          ))
        .go();
  }

  Future<void> removeFavoriteById(int id) async {
    await (_db.delete(_db.favorites)..where((t) => t.id.equals(id))).go();
  }

  Future<void> moveToFolder(int favoriteId, int folderId) async {
    await (_db.update(_db.favorites)..where((t) => t.id.equals(favoriteId)))
        .write(FavoritesCompanion(folderId: Value(folderId)));
  }

  Future<List<Favorite>> allFavorites({int? folderId}) async {
    final q = _db.select(_db.favorites);
    if (folderId != null) {
      q.where((t) => t.folderId.equals(folderId));
    }
    q.orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
    return q.get();
  }

  Future<Map<int, int>> folderCounts() async {
    final all = await _db.select(_db.favorites).get();
    final counts = <int, int>{};
    for (final item in all) {
      final fid = item.folderId;
      if (fid != null) {
        counts[fid] = (counts[fid] ?? 0) + 1;
      }
    }
    return counts;
  }
}

final favoritesRepositoryProvider = Provider<FavoritesRepository>((ref) {
  return FavoritesRepository(ref.watch(userDatabaseProvider));
});

class FavoritesVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final favoritesVersionProvider =
    NotifierProvider<FavoritesVersionNotifier, int>(
      FavoritesVersionNotifier.new,
    );

final favoriteFoldersProvider = FutureProvider<List<FavoriteFolder>>((ref) {
  ref.watch(favoritesVersionProvider);
  return ref.watch(favoritesRepositoryProvider).allFolders();
});

final favoriteFolderCountsProvider = FutureProvider<Map<int, int>>((ref) {
  ref.watch(favoritesVersionProvider);
  return ref.watch(favoritesRepositoryProvider).folderCounts();
});

final favoritesInFolderProvider = FutureProvider.family<List<Favorite>, int?>(
  (ref, folderId) {
    ref.watch(favoritesVersionProvider);
    return ref
        .watch(favoritesRepositoryProvider)
        .allFavorites(folderId: folderId);
  },
);

final isFavoriteProvider =
    FutureProvider.family<bool, ({String itemType, String itemKey})>(
      (ref, arg) {
        ref.watch(favoritesVersionProvider);
        return ref
            .watch(favoritesRepositoryProvider)
            .isFavorite(itemType: arg.itemType, itemKey: arg.itemKey);
      },
    );

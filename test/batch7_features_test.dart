import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:humam_app/core/data/user/user_database.dart';
import 'package:humam_app/core/text/arabic_normalizer.dart';
import 'package:humam_app/features/azkar/azkar_repository.dart';
import 'package:humam_app/features/azkar/azkar_screen.dart';
import 'package:humam_app/features/favorites/favorites_providers.dart';
import 'package:humam_app/features/hifz/mutashabihat_screen.dart';
import 'package:humam_app/features/mushaf/word_audio_meaning_service.dart';

void main() {
  group('Mutashabihat highlighting', () {
    test('highlights exact search phrase words (normalized, ignoring diacritics)', () {
      final words = ['فَبِأَيِّ', 'آلَاءِ', 'رَبِّكُمَا', 'تُكَذِّبَانِ']
          .map(normalizeArabicSearch)
          .toList();
      final flags = computeMutashabihatSearchMatchFlags(words, 'فبأي آلاء');
      expect(flags, [true, true, false, false]);
    });

    test('LCS diff marks only genuinely differing words and ignores diacritic noise', () {
      final a = ['فَبِأَيِّ', 'آلَاءِ', 'رَبِّكَ', 'تَتَمَارَىٰ']
          .map(normalizeArabicSearch)
          .toList();
      final b = ['فَبِأَيِّ', 'آلَاءِ', 'رَبِّكُمَا', 'تُكَذِّبَانِ']
          .map(normalizeArabicSearch)
          .toList();
      final diff = computeMutashabihatDiffFlags(a, b);
      expect(diff, [false, false, true, true]);
    });

    test('identical ayahs produce zero diff highlights', () {
      final a = ['فَبِأَيِّ', 'آلَاءِ', 'رَبِّكُمَا', 'تُكَذِّبَانِ']
          .map(normalizeArabicSearch)
          .toList();
      final diff = computeMutashabihatDiffFlags(a, a);
      expect(diff, [false, false, false, false]);
    });
  });

  group('Favorites folders repository', () {
    late UserDatabase db;
    late FavoritesRepository repo;

    setUp(() {
      db = UserDatabase.forTesting(NativeDatabase.memory());
      repo = FavoritesRepository(db);
    });

    tearDown(() async => db.close());

    test('creates default folders for every item type', () async {
      final folders = await repo.allFolders();
      final keys = folders.map((f) => f.folderKey).toSet();
      expect(keys, containsAll([
        'default_ayah',
        'default_surah',
        'default_dorar_hadith',
        'default_local_hadith',
        'default_tafsir',
      ]));
    });

    test('saves Dorar hadith offline into its default folder and toggles cleanly', () async {
      final added = await repo.toggleFavorite(
        itemType: FavoriteItemTypes.dorarHadith,
        itemKey: 'dorar_test_1',
        title: 'حديث (صحيح)',
        bodyText: 'إنما الأعمال بالنيات',
        sourceMeta: 'صحيح البخاري',
      );
      expect(added, isTrue);

      final folder = await repo.defaultFolderForType(FavoriteItemTypes.dorarHadith);
      final items = await repo.allFavorites(folderId: folder!.id);
      expect(items.length, 1);
      expect(items.first.bodyText, 'إنما الأعمال بالنيات');

      final removed = await repo.toggleFavorite(
        itemType: FavoriteItemTypes.dorarHadith,
        itemKey: 'dorar_test_1',
        title: 'حديث (صحيح)',
        bodyText: 'إنما الأعمال بالنيات',
      );
      expect(removed, isFalse);
      expect(await repo.allFavorites(folderId: folder.id), isEmpty);
    });

    test('moves item to custom folder and restores it when custom folder is deleted', () async {
      final customId = await repo.createCustomFolder('آيات السكينة');
      await repo.addFavorite(
        itemType: FavoriteItemTypes.ayah,
        itemKey: 'ayah_1',
        title: 'الفاتحة · آية 1',
        bodyText: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
      );
      final all = await repo.allFavorites();
      await repo.moveToFolder(all.first.id, customId);
      expect((await repo.allFavorites(folderId: customId)).length, 1);

      await repo.deleteCustomFolder(customId);
      final defaultAyahFolder = await repo.defaultFolderForType(FavoriteItemTypes.ayah);
      final restored = await repo.allFavorites(folderId: defaultAyahFolder!.id);
      expect(restored.length, 1);
    });
  });

  group('Azkar hadith grade classification', () {
    test('classifies Sahih, Hasan, and Weak accurately from sources', () {
      const sahih = Dhikr(
        order: 10,
        content: 'اللهم أنت ربي',
        count: 1,
        source: 'أخرجه البخاري، 7/ 150، برقم 6306.',
        rawType: 0,
      );
      const hasan = Dhikr(
        order: 11,
        content: 'اللهم إني أصبحت أشهدك',
        count: 4,
        source: 'أبو داود وحسّن ابن باز إسناده',
        rawType: 1,
      );
      const weak = Dhikr(
        order: 30,
        content: 'اللهم ما أصبح بي من نعمة',
        count: 1,
        source: 'أخرجه ابن السني وضعفه المحدثون إسناداً',
        rawType: 0,
      );

      expect(gradeForMorningEveningDhikr(sahih), DhikrHadithGrade.sahih);
      expect(gradeForMorningEveningDhikr(hasan), DhikrHadithGrade.hasan);
      expect(gradeForMorningEveningDhikr(weak), DhikrHadithGrade.weak);
    });
  });

  group('WordAudioMeaningService parsing and matching', () {
    test('parses real words_meanings ﴿word﴾: meaning format cleanly', () {
      const sample = '''
﴿ٱلۡقَيُّومُ﴾: القائمُ على كلِّ شيءٍ.

﴿سِنَةࣱ﴾: نُعاسٌ.

﴿وَلَا يَـُٔودُهُۥ﴾: ولا يُثْقِلُه.
''';
      final entries = WordAudioMeaningService.parseWordsMeaningsEntries(sample);
      expect(entries.length, 3);
      expect(entries[1].meaning, 'نُعاسٌ.');

      final matchQayyum =
          WordAudioMeaningService.findMatchingWordMeaning('الْقَيُّومُ', entries);
      expect(matchQayyum?.meaning, 'القائمُ على كلِّ شيءٍ.');

      final matchSinah =
          WordAudioMeaningService.findMatchingWordMeaning('سِنَةٌ', entries);
      expect(matchSinah?.meaning, 'نُعاسٌ.');

      final matchYaood =
          WordAudioMeaningService.findMatchingWordMeaning('يَئُودُهُ', entries);
      expect(matchYaood?.meaning, 'ولا يُثْقِلُه.');
    });

    test('filters standalone waqf marks when indexing Quran words', () {
      final words = WordAudioMeaningService.extractQuranWords(
        'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ ۚ الْحَيُّ الْقَيُّومُ',
      );
      expect(words.length, 7);
      expect(words[5], 'الْحَيُّ');
      expect(words[6], 'الْقَيُّومُ');
    });
  });
}

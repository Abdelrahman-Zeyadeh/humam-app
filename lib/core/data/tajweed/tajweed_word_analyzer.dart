import 'package:flutter/material.dart';

import 'tajweed_color_legends.dart';

/// حكم تجويدي مرتبط بكلمة واحدة من نص المصحف — يُعرض عند الضغط المطوّل
/// على الكلمة في معاينة V4. اللون مأخوذ من [kTajweedColorLegends] نفسها
/// كلما كان الحكم من الأحكام الملوَّنة في طبعة V4.
class TajweedWordInsight {
  const TajweedWordInsight({
    required this.word,
    required this.title,
    required this.category,
    required this.explanation,
    required this.color,
    required this.example,
    this.isV4Color = true,
  });

  final String word;
  final String title;
  final String category;
  final String explanation;
  final Color color;
  final String example;

  /// هل لهذا الحكم لون مستقل في طبعة V4؟ الإظهار مثلاً قاعدة صحيحة لكن
  /// لا لون خاصاً لها في هذه الطبعة.
  final bool isV4Color;
}

/// محلّل أحكام كلمة واحدة اعتماداً على نص `ayahs.text_uthmani` العادي —
/// لا على glyphs V4 (كل glyph كلمة كاملة، لا يحمل حكماً منفصلاً). هذا
/// المحلّل تقريبي ومقصود: يعرض الحكم الظاهر في الكلمة مع شرحه، ولا يدّعي
/// تغطية كل أحكام التجويد الفرعية.
class TajweedWordAnalyzer {
  TajweedWordAnalyzer._();

  static const _shadda = '\u0651';
  static const _sukun = '\u0652';
  static const _fatha = '\u064E';
  static const _damma = '\u064F';
  static const _kasra = '\u0650';
  static const _tanweenFath = '\u064B';
  static const _tanweenDamm = '\u064C';
  static const _tanweenKasr = '\u064D';

  static const _qalqalahLetters = ['ق', 'ط', 'ب', 'ج', 'د'];
  static const _idghamGhunnahLetters = ['ي', 'ن', 'م', 'و'];
  static const _idghamNoGhunnahLetters = ['ل', 'ر'];
  static const _izharLetters = ['ء', 'ه', 'ع', 'ح', 'غ', 'خ'];
  static const _ikhfaLetters = [
    'ص', 'ذ', 'ث', 'ك', 'ج', 'ش', 'ق', 'س', 'د', 'ط', 'ز', 'ف', 'ت', 'ض', 'ظ',
  ];

  /// يحلّل [word] ويعيد كل الأحكام الظاهرة فيه. [nextWord] لازم لأحكام
  /// النون الساكنة/التنوين والمد المنفصل، و[isEndOfAyah] لتمييز القلقلة
  /// الكبرى عند الوقف.
  static List<TajweedWordInsight> analyze({
    required String word,
    String nextWord = '',
    bool isEndOfAyah = false,
  }) {
    final cleaned = _clean(word);
    if (cleaned.isEmpty) return const [];
    final next = _clean(nextWord);
    final insights = <TajweedWordInsight>[];

    void add({
      required String title,
      required String category,
      required String explanation,
      required Color color,
      required String example,
      bool isV4Color = true,
    }) {
      if (insights.any((i) => i.title == title)) return;
      insights.add(
        TajweedWordInsight(
          word: cleaned,
          title: title,
          category: category,
          explanation: explanation,
          color: color,
          example: example,
          isV4Color: isV4Color,
        ),
      );
    }

    final madd = _detectMadd(cleaned, next);
    if (madd != null) {
      final legend = _legend(madd.legendLabel);
      add(
        title: madd.title,
        category: 'المدود',
        explanation: madd.explanation,
        color: legend.color,
        example: legend.example,
      );
    }

    if (_containsShadda(cleaned, 'ن') || _containsShadda(cleaned, 'م')) {
      final isMeem = _containsShadda(cleaned, 'م');
      final legend = _legend('غنة');
      add(
        title: isMeem ? 'غنة الميم المشددة' : 'غنة النون المشددة',
        category: 'الغنة والتشديد',
        explanation:
            'في ${isMeem ? 'الميم' : 'النون'} المشددة غنة أكمل ما تكون، '
            'تخرج من الخيشوم بمقدار حركتين.',
        color: legend.color,
        example: legend.example,
      );
    }

    final qalqalah = _detectQalqalah(cleaned, isEndOfAyah: isEndOfAyah);
    if (qalqalah != null) {
      final legend = _legend('قلقلة');
      add(
        title: qalqalah.isKubra ? 'قلقلة كبرى عند الوقف' : 'قلقلة صغرى',
        category: 'القلقلة',
        explanation:
            'حرف "${qalqalah.letter}" من حروف قطب جد، '
            '${qalqalah.isKubra ? 'وُقف عليه بالسكون فتظهر قلقلة قوية' : 'جاء ساكناً في أثناء الكلمة فتُقلقل قلقلة خفيفة'}.',
        color: legend.color,
        example: legend.example,
      );
    }

    final noon = _detectNoon(cleaned, next);
    if (noon != null) {
      add(
        title: noon.title,
        category: 'أحكام النون الساكنة والتنوين',
        explanation: noon.explanation,
        color: noon.color,
        example: noon.example,
        isV4Color: noon.isV4Color,
      );
    }

    if (_hasSilentLetter(cleaned)) {
      final legend = _legend('ساقط');
      add(
        title: 'حرف لا يُنطق وصلاً',
        category: 'الحروف الساقطة',
        explanation:
            'في هذه الكلمة حرف مكتوب لا يُلفظ عند وصلها بما بعدها، '
            'كألف الوصل أو اللام الشمسية. يُنطق فقط عند الابتداء بها.',
        color: legend.color,
        example: legend.example,
      );
    }

    return insights;
  }

  static String _clean(String text) => text
      .replaceAll(RegExp(r'[\u06DD\u06DE\u06E9\u06E8\u06E7\u06E6\u06E5]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static TajweedColorLegend _legend(String shortLabel) =>
      kTajweedColorLegends.firstWhere((l) => l.shortLabel == shortLabel);

  static bool _isMark(int code) =>
      (code >= 0x064B && code <= 0x065F) ||
      code == 0x0670 ||
      (code >= 0x06D6 && code <= 0x06ED) ||
      (code >= 0x08D3 && code <= 0x08FF);

  static List<_Letter> _letters(String word) {
    final result = <_Letter>[];
    for (var i = 0; i < word.length; i++) {
      final code = word.codeUnitAt(i);
      if (_isMark(code)) continue;
      if (word[i] == '\u0640') continue; // تطويل
      result.add(_Letter(word[i], i));
    }
    return result;
  }

  static int _nextBaseIndex(String word, int from) {
    for (var i = from; i < word.length; i++) {
      if (!_isMark(word.codeUnitAt(i))) return i;
    }
    return word.length;
  }

  static String _marks(String word, int from, int to) {
    if (to <= from) return '';
    return word.substring(from.clamp(0, word.length), to.clamp(0, word.length));
  }

  static _Letter? _previousLetter(String word, int index) {
    final letters = _letters(word).where((l) => l.start < index).toList();
    return letters.isEmpty ? null : letters.last;
  }

  static _Letter? _nextLetter(String word, _Letter letter) {
    final letters = _letters(word);
    final i = letters.indexWhere((l) => l.start == letter.start);
    return i >= 0 && i + 1 < letters.length ? letters[i + 1] : null;
  }

  static String _marksAfter(String word, _Letter letter) =>
      _marks(word, letter.end, _nextBaseIndex(word, letter.end));

  static bool _containsShadda(String word, String letter) {
    for (final l in _letters(word)) {
      if (l.char == letter && _marksAfter(word, l).contains(_shadda)) {
        return true;
      }
    }
    return false;
  }

  static bool _isHamza(String char) =>
      const ['ء', 'أ', 'إ', 'ؤ', 'ئ'].contains(char);

  static _Letter? _firstLetter(String word) {
    final letters = _letters(word);
    return letters.isEmpty ? null : letters.first;
  }

  static bool _isAlifWasl(String word, _Letter letter) {
    if (letter.char != 'ا' || letter.start != 0) return false;
    final next = _nextLetter(word, letter);
    if (next == null) return false;
    return next.char == 'ل' ||
        _marksAfter(word, next).contains(_sukun) ||
        _marksAfter(word, next).contains(_shadda);
  }

  static bool _isMaddLetter(String word, _Letter letter) {
    final c = letter.char;
    if (c == 'ٱ') return false;
    final prev = _previousLetter(word, letter.start);
    final prevMarks = prev == null ? '' : _marks(word, prev.end, letter.start);
    final ownMarks = _marksAfter(word, letter);

    if (c == 'ا' || c == 'ى') {
      if (c == 'ا' && _isAlifWasl(word, letter)) return false;
      // ألف الوقاية بعد واو الجماعة (قَالُوا) لا تُمدّ.
      if (c == 'ا' && prev?.char == 'و' && letter.start == word.length - 1) {
        return false;
      }
      return prevMarks.contains(_fatha) ||
          prevMarks.contains(_damma) ||
          prevMarks.contains(_kasra) ||
          prevMarks.contains(_sukun);
    }

    if (c == 'و' || c == 'ي') {
      if (ownMarks.contains(_sukun) || ownMarks.contains(_shadda)) return false;
      if (ownMarks.contains(_fatha) ||
          ownMarks.contains(_damma) ||
          ownMarks.contains(_kasra)) {
        return false;
      }
      return c == 'و'
          ? prevMarks.contains(_damma)
          : prevMarks.contains(_kasra);
    }

    return false;
  }

  static _MaddHit? _detectMadd(String word, String nextWord) {
    final letters = _letters(word);
    for (final letter in letters) {
      if (!_isMaddLetter(word, letter)) continue;
      final next = _nextLetter(word, letter);
      if (next != null && _marksAfter(word, next).contains(_shadda)) {
        return const _MaddHit(
          legendLabel: 'لازم',
          title: 'مد لازم (٦ حركات)',
          explanation:
              'حرف مد أتى بعده حرف مشدد في نفس الكلمة، فيُمد ست حركات وجوباً.',
        );
      }
      if (next != null && _isHamza(next.char)) {
        return const _MaddHit(
          legendLabel: 'متصل',
          title: 'مد متصل واجب (٤-٥ حركات)',
          explanation:
              'حرف مد أتى بعده همز في نفس الكلمة، فيُمد أربع أو خمس حركات وجوباً.',
        );
      }
      if (next == null) {
        final firstNext = _firstLetter(nextWord);
        if (firstNext != null && _isHamza(firstNext.char)) {
          return const _MaddHit(
            legendLabel: 'متصل',
            title: 'مد منفصل جائز (٤-٥ حركات)',
            explanation:
                'حرف مد في آخر الكلمة أتى بعده همز في أول الكلمة التالية، '
                'فيُمد أربع أو خمس حركات جوازاً.',
          );
        }
      }
    }

    for (final letter in letters) {
      if (_isMaddLetter(word, letter)) {
        return const _MaddHit(
          legendLabel: 'طبيعي',
          title: 'مد طبيعي (حركتان)',
          explanation:
              'حرف مد لم يأت بعده همز ولا سكون لازم، فيُمد حركتين فقط.',
        );
      }
    }
    return null;
  }

  static _QalqalahHit? _detectQalqalah(
    String word, {
    required bool isEndOfAyah,
  }) {
    for (final letter in _letters(word)) {
      if (!_qalqalahLetters.contains(letter.char)) continue;
      if (_marksAfter(word, letter).contains(_sukun)) {
        return _QalqalahHit(letter: letter.char, isKubra: false);
      }
    }
    if (isEndOfAyah) {
      final letters = _letters(word);
      if (letters.isNotEmpty &&
          _qalqalahLetters.contains(letters.last.char)) {
        return _QalqalahHit(letter: letters.last.char, isKubra: true);
      }
    }
    return null;
  }

  static _NoonHit? _detectNoon(String word, String nextWord) {
    final letters = _letters(word);
    for (var i = 0; i < letters.length; i++) {
      final letter = letters[i];
      final marks = _marksAfter(word, letter);
      final isNoonSakinah = letter.char == 'ن' && marks.contains(_sukun);
      final hasTanween = marks.contains(_tanweenFath) ||
          marks.contains(_tanweenDamm) ||
          marks.contains(_tanweenKasr);
      if (!isNoonSakinah && !hasTanween) continue;

      final next = i + 1 < letters.length
          ? letters[i + 1]
          : _firstLetter(nextWord);
      if (next == null) continue;

      if (next.char == 'ب') {
        final legend = _legend('إقلاب');
        return _NoonHit(
          title: 'إقلاب',
          explanation:
              'النون الساكنة أو التنوين قبل حرف الباء تُقلب ميماً مخفاة '
              'مع بقاء الغنة بمقدار حركتين.',
          color: legend.color,
          example: legend.example,
        );
      }
      if (_idghamGhunnahLetters.contains(next.char)) {
        final legend = _legend('غنة');
        return _NoonHit(
          title: 'إدغام بغنة',
          explanation:
              'النون الساكنة أو التنوين تُدغم في حرف "${next.char}" '
              'مع إثبات الغنة بمقدار حركتين.',
          color: legend.color,
          example: legend.example,
        );
      }
      if (_idghamNoGhunnahLetters.contains(next.char)) {
        final legend = _legend('ساقط');
        return _NoonHit(
          title: 'إدغام بغير غنة',
          explanation:
              'النون الساكنة أو التنوين تُدغم إدغاماً كاملاً في حرف '
              '"${next.char}" من غير غنة.',
          color: legend.color,
          example: legend.example,
        );
      }
      if (_izharLetters.contains(next.char)) {
        return const _NoonHit(
          title: 'إظهار حلقي',
          explanation:
              'النون الساكنة أو التنوين تُظهر واضحة عند حرف الحلق، '
              'من غير غنة زائدة.',
          color: Color(0xFFD97706),
          example: 'أَنْعَمْتَ',
          isV4Color: false,
        );
      }
      if (_ikhfaLetters.contains(next.char)) {
        final legend = _legend('غنة');
        return _NoonHit(
          title: 'إخفاء حقيقي',
          explanation:
              'النون الساكنة أو التنوين تُخفى عند حرف "${next.char}" '
              'مع بقاء الغنة بمقدار حركتين.',
          color: legend.color,
          example: legend.example,
        );
      }
    }
    return null;
  }

  static bool _hasSilentLetter(String word) {
    if (word.contains('ٱ')) return true;
    final letters = _letters(word);
    if (letters.isEmpty) return false;
    if (_isAlifWasl(word, letters.first)) return true;
    if (letters.length >= 3 &&
        letters[0].char == 'ا' &&
        letters[1].char == 'ل' &&
        _marksAfter(word, letters[2]).contains(_shadda)) {
      return true;
    }
    return false;
  }
}

class _Letter {
  const _Letter(this.char, this.start);
  final String char;
  final int start;
  int get end => start + char.length;
}

class _MaddHit {
  const _MaddHit({
    required this.legendLabel,
    required this.title,
    required this.explanation,
  });
  final String legendLabel;
  final String title;
  final String explanation;
}

class _QalqalahHit {
  const _QalqalahHit({required this.letter, required this.isKubra});
  final String letter;
  final bool isKubra;
}

class _NoonHit {
  const _NoonHit({
    required this.title,
    required this.explanation,
    required this.color,
    required this.example,
    this.isV4Color = true,
  });
  final String title;
  final String explanation;
  final Color color;
  final String example;
  final bool isV4Color;
}

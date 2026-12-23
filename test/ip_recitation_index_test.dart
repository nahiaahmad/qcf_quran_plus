// The Indo-Pak words on the QCF page's units (d5 2026-12-22: «The
// recitation index follows [the alignment]; give that its own test»).
//
// The recitation, the red-word hold and the phrase rows count a verse's
// words as QCF glyph units. Madinah word k is QCF unit k in every verse but
// four, where the page draws one word in two glyphs (15:7, 27:20, 36:22) or
// «۞» apart from the word the Madinah text joins it to (39:8); the sajda
// sign «۩» is one more unit at the end. These tests rebuild that unit count
// from the Madinah text and hold every Indo-Pak word to it.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qcf_quran_plus/qcf_quran_plus.dart';
import 'package:qcf_quran_plus/src/data/dk_data.dart';
import 'package:qcf_quran_plus/src/data/ip_data.dart';

/// Every verse as (surah, ayah), in Muṣḥaf order.
List<(int, int)> _verses() => [
      for (var s = 1; s <= 114; s++)
        for (var a = 1; a <= getVerseCount(s); a++) (s, a),
    ];

/// The QCF units of verse [index], verse sign left out, from the Madinah
/// text: its words (verse number left out), plus one for each of the four
/// verses above and one for «۩».
int _qcfUnits(int index, int surah, int ayah) {
  final dk = dkAyahText[index];
  final words = dk
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !w.startsWith('\u06DD'))
      .length;
  const twoGlyphs = {15007, 27020, 36022, 39008};
  return words +
      (twoGlyphs.contains(surah * 1000 + ayah) ? 1 : 0) +
      (dk.contains('\u06E9') ? 1 : 0);
}

QcfWordLook? _l(QcfReciteState s) => QcfWordLook(s);

void main() {
  final verses = _verses();

  test('there are 6,236 verses in both texts', () {
    expect(verses.length, 6236);
    expect(ipAyahText.length, 6236);
  });

  test('every verse lays its words on exactly the QCF units, in order', () {
    final bad = <String>[];
    for (var i = 0; i < verses.length; i++) {
      final (s, a) = verses[i];
      final units = IpQuran.unitWords(s, a);
      final words = IpQuran.verseWords(s, a);
      if (units.length != _qcfUnits(i, s, a) ||
          !listEquals(units.where((u) => u.isNotEmpty).toList(), words)) {
        bad.add('$s:$a');
      }
    }
    expect(bad, isEmpty);
  });

  test('word → unit → word is the same word, for every word', () {
    final bad = <String>[];
    for (final (s, a) in verses) {
      final n = IpQuran.verseWords(s, a).length;
      for (var w = 0; w < n; w++) {
        final u = IpQuran.unitsOfWord(s, a, w);
        for (var k = 0; k < u.count; k++) {
          if (IpQuran.wordOfUnit(s, a, u.first + k) != w) bad.add('$s:$a:$w');
        }
      }
    }
    expect(bad, isEmpty);
  });

  test('«۞» opens 199 Madinah verses: unit 0 is no word, word w is unit w+1',
      () {
    var n = 0;
    for (var i = 0; i < verses.length; i++) {
      if (!dkAyahText[i].startsWith('\u06DE')) continue;
      n++;
      final (s, a) = verses[i];
      expect(IpQuran.wordOfUnit(s, a, 0), isNull, reason: '$s:$a');
      expect(IpQuran.unitWords(s, a).first, '', reason: '$s:$a');
      expect(IpQuran.unitOfWord(s, a, 0), 1, reason: '$s:$a');
    }
    expect(n, 199);
    // 39:8: the Madinah text joins «۞» to the first word; the page does not.
    expect(IpQuran.unitOfWord(39, 8, 0), 1);
    expect(IpQuran.wordOfUnit(39, 8, 0), isNull);
  });

  test('a word the page draws in two glyphs is two Indo-Pak words: one for one',
      () {
    for (final (s, a) in [(15, 7), (27, 20), (36, 22)]) {
      final n = IpQuran.verseWords(s, a).length;
      for (var w = 0; w < n; w++) {
        expect(IpQuran.unitOfWord(s, a, w), w, reason: '$s:$a:$w');
      }
    }
  });

  test('37:130: its last word, «اِلْ يَاسِيْنَ», covers units 2 and 3', () {
    final words = IpQuran.verseWords(37, 130);
    expect(words.length, 3);
    expect(IpQuran.unitsOfWord(37, 130, 1), (first: 1, count: 1));
    expect(IpQuran.unitsOfWord(37, 130, 2), (first: 2, count: 2));
    expect(IpQuran.wordOfUnit(37, 130, 2), 2);
    expect(IpQuran.wordOfUnit(37, 130, 3), 2);
    expect(IpQuran.wordOfUnit(37, 130, 4), isNull);
    expect(IpQuran.unitWords(37, 130), [...words, '']);
  });

  test('an ordinary verse is one for one', () {
    final n = IpQuran.verseWords(2, 255).length;
    for (var w = 0; w < n; w++) {
      expect(IpQuran.unitOfWord(2, 255, w), w);
    }
  });

  test('the sajda sign is one more unit, no word', () {
    final units = IpQuran.unitWords(7, 206);
    expect(units.last, '');
    expect(IpQuran.wordOfUnit(7, 206, units.length - 1), isNull);
  });

  group('the look of the word on two units (37:130)', () {
    QcfWordLook? lookWith(Map<int, QcfReciteState> m) =>
        IpQuran.wordLook((s, a, u) => m[u] == null ? null : _l(m[u]!),
            37, 130, 2);

    test('a slip on either unit shows', () {
      expect(lookWith({2: QcfReciteState.read, 3: QcfReciteState.wrong})
          ?.state, QcfReciteState.wrong);
      expect(lookWith({2: QcfReciteState.wrong, 3: QcfReciteState.read})
          ?.state, QcfReciteState.wrong);
    });

    test('half read is still to come; being read wins over both', () {
      expect(lookWith({2: QcfReciteState.read, 3: QcfReciteState.pending})
          ?.state, QcfReciteState.pending);
      expect(lookWith({2: QcfReciteState.read, 3: QcfReciteState.current})
          ?.state, QcfReciteState.current);
      expect(lookWith({2: QcfReciteState.read, 3: QcfReciteState.read})
          ?.state, QcfReciteState.read);
    });

    test('no recitation, no look', () {
      expect(IpQuran.wordLook(null, 37, 130, 2), isNull);
      expect(lookWith({}), isNull);
    });

    test('the unit look gives the word its merged look at its first unit',
        () {
      QcfWordLook? f(int s, int a, int u) =>
          u == 3 ? _l(QcfReciteState.wrong) : _l(QcfReciteState.read);
      expect(IpQuran.unitLook(f, 37, 130, 2)?.state, QcfReciteState.wrong);
      expect(IpQuran.unitLook(f, 37, 130, 4)?.state, QcfReciteState.read);
    });
  });
}

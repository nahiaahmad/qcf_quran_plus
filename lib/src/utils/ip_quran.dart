import 'package:flutter/painting.dart';

import '../data/ip_data.dart';
import '../data/dk_data.dart';
import '../models/quran_page.dart';
import 'dk_quran.dart';
import 'qcf_recite.dart';

/// The Indo-Pak Muṣḥaf (ShiaNur b32, owner 2026-12-22): the King Fahd
/// Complex's QPC Nastaleeq text drawn in its own font, KFGQPC Nastaleeq.
///
/// The text ([ipAyahText]) is QUL «QPC Nastaleeq script – word by word»,
/// unchanged, one space between words, its line breaks (\n) on exactly the
/// same words as [dkAyahText]. Every page therefore keeps the same 15 lines
/// and the same verses, and each word sits on the QCF page's unit for it
/// ([unitsOfWord]), so the recitation check matches the spoken word by the
/// same position in either script.
///
/// Each verse ends with its number as its own word, often with its stop
/// sign («٢ﶫ»); the font draws both. A stop sign inside a verse is part of
/// its word («عَلَيْهِمْﵿ»), as the source writes it. Nothing here changes a
/// letter: words are only cut at spaces and line breaks.
class IpQuran {
  IpQuran._();

  /// Font family declared in this package's pubspec.
  static const String fontFamily = 'KFGQPCNastaleeq';

  /// Package that ships [fontFamily]; pass it to [TextStyle.package].
  static const String fontPackage = 'qcf_quran_plus';

  /// Base style for Indo-Pak text. Callers merge size, height and colour.
  ///
  /// Letter spacing is always 0: Flutter turns a font's ligatures off on
  /// any text with letter spacing, and this font draws its verse medallions
  /// (and words such as «اللّٰه») with ligatures. The app's own text styles
  /// carry letter spacing (Material's body text has 0.25), so it is set here
  /// and never inherited.
  static TextStyle style({double? fontSize, double? height, Color? color}) =>
      TextStyle(
        fontFamily: fontFamily,
        package: fontPackage,
        fontSize: fontSize,
        height: height,
        color: color,
        letterSpacing: 0,
        wordSpacing: 0,
      );

  /// Index into [ipAyahText] for [surah]:[ayah] (both 1-based): the same
  /// Muṣḥaf order as the Madinah text.
  static int indexOf(int surah, int ayah) => DkQuran.indexOf(surah, ayah);

  static final Map<int, List<List<String>>> _parts = {};

  /// Verse [index] as its line pieces, each a list of words in reading
  /// order; the verse number (with its stop sign) is the last word of the
  /// last piece.
  ///
  /// A word position the print writes in two pieces (e.g. «مَّا نِعَتُهُمْ»
  /// 59:2) carries its inner space as a no-break space in [ipAyahText], so
  /// it is never taken for a word break; here it becomes the font's own
  /// space again (KFGQPC Nastaleeq has no no-break space, and a mark after
  /// it must stay in the same font run).
  static List<List<String>> _piecesOf(int index) =>
      _parts.putIfAbsent(index, () {
        final out = <List<String>>[];
        for (final line in ipAyahText[index].split('\n')) {
          final words = [
            for (final w in line.split(' '))
              if (w.isNotEmpty) w.replaceAll('\u00A0', ' '),
          ];
          if (words.isNotEmpty) out.add(words);
        }
        return out;
      });

  /// Whether [word] is a verse number: its first character is a digit (the
  /// number may carry the verse's stop sign after it).
  static bool isVerseNumber(String word) {
    if (word.isEmpty) return false;
    final c = word.codeUnitAt(0);
    return (c >= 0x0660 && c <= 0x0669) || (c >= 0x06F0 && c <= 0x06F9);
  }

  /// The words of verse [surah]:[ayah] in reading order, its number left
  /// out (the same count the recitation check uses).
  static List<String> verseWords(int surah, int ayah) {
    final all = [for (final p in _piecesOf(indexOf(surah, ayah))) ...p];
    if (all.isNotEmpty && isVerseNumber(all.last)) all.removeLast();
    return all;
  }

  /// The number of verse [surah]:[ayah] with its stop sign, as the font
  /// draws it (null if the source had none).
  static String? verseSign(int surah, int ayah) {
    final pieces = _piecesOf(indexOf(surah, ayah));
    if (pieces.isEmpty) return null;
    final last = pieces.last.last;
    return isVerseNumber(last) ? last : null;
  }

  /// The whole verse on one line, words joined by single spaces.
  /// [withNumber] keeps the verse number and its stop sign.
  static String verseText(int surah, int ayah, {bool withNumber = true}) {
    final words = verseWords(surah, ayah);
    final sign = withNumber ? verseSign(surah, ayah) : null;
    return [...words, ?sign].join(' ');
  }

  /// Line piece [part] (see `Ayah.linePart`) of verse [index]: its words,
  /// the verse number if the verse ends on it, and the index of its first
  /// word among the verse's words. An unknown piece is empty.
  static ({List<String> words, String? sign, int firstWord}) piece(
      int index, int part) {
    final pieces = _piecesOf(index);
    if (part < 0 || part >= pieces.length) {
      return (words: const <String>[], sign: null, firstWord: 0);
    }
    var first = 0;
    for (var p = 0; p < part; p++) {
      first += pieces[p].length;
    }
    final words = List<String>.of(pieces[part]);
    String? sign;
    if (part == pieces.length - 1 &&
        words.isNotEmpty &&
        isVerseNumber(words.last)) {
      sign = words.removeLast();
    }
    return (words: words, sign: sign, firstWord: first);
  }

  // ── Word index ↔ the QCF page's units ──────────────────────────────
  //
  // Everything outside this class (the recitation's looks, the red-word
  // hold, the phrase rows) counts a verse's words as the QCF page's glyph
  // units, verse sign left out. Madinah word k is QCF unit k in 6,232
  // verses (proven over all 6,236 against the page fonts' advances,
  // 2026-12-22), and the sajda sign «۩», a unit of its own after the last
  // word, moves none. The Indo-Pak words sit on those units as
  // tool/gen_ip_data.py aligns the two texts (its closed list, d5
  // 2026-12-22):
  //  • «۞» opens 199 Madinah verses (alone, or joined to the first word in
  //    39:8) and is QCF unit 0. The Indo-Pak text has no «۞», so there
  //    word w is unit w + 1;
  //  • 15:7, 27:20, 36:22: the QCF page draws «لَّوۡمَا», «مَالِيَ»,
  //    «وَمَالِيَ» in two glyphs, and the Indo-Pak text writes two words:
  //    one for one;
  //  • 37:130: «إِلۡ يَاسِينَ» is two units and one Indo-Pak word: word 2,
  //    the verse's last, covers units 2 and 3.
  static const int _wideWordVerse = 37130, _wideWord = 2;

  static final Map<int, bool> _quarter = {};

  /// Whether the Madinah text opens verse [index] with «۞» (QCF unit 0).
  static bool _opensWithQuarter(int index) => _quarter.putIfAbsent(
      index, () => dkAyahText[index].startsWith('\u06DE'));

  /// The QCF units word [word] of verse [surah]:[ayah] covers: the first,
  /// and how many (2 only for 37:130's «اِلْ يَاسِيْنَ»).
  static ({int first, int count}) unitsOfWord(int surah, int ayah, int word) {
    if (surah * 1000 + ayah == _wideWordVerse && word >= _wideWord) {
      return word == _wideWord
          ? (first: word, count: 2)
          : (first: word + 1, count: 1);
    }
    final shift = _opensWithQuarter(indexOf(surah, ayah)) ? 1 : 0;
    return (first: word + shift, count: 1);
  }

  /// The first QCF unit of word [word] of verse [surah]:[ayah].
  static int unitOfWord(int surah, int ayah, int word) =>
      unitsOfWord(surah, ayah, word).first;

  /// The word of verse [surah]:[ayah] that QCF unit [unit] is part of, or
  /// null for a unit that is no Indo-Pak word: the «۞» and the sajda sign.
  static int? wordOfUnit(int surah, int ayah, int unit) {
    final int w;
    if (surah * 1000 + ayah == _wideWordVerse && unit >= _wideWord) {
      w = unit <= _wideWord + 1 ? _wideWord : unit - 1;
    } else {
      w = unit - (_opensWithQuarter(indexOf(surah, ayah)) ? 1 : 0);
    }
    return w >= 0 && w < verseWords(surah, ayah).length ? w : null;
  }

  /// The verse's words laid on the QCF page's units (verse sign left out):
  /// entry k is the word that starts at unit k, or '' for a unit that
  /// starts none here (the «۞», 37:130's second unit, the sajda sign). A
  /// list in unit order lets the phrase rows and the recitation keep
  /// counting units in either script.
  static List<String> unitWords(int surah, int ayah) {
    final words = verseWords(surah, ayah);
    if (words.isEmpty) return const [];
    final sajda = dkAyahText[indexOf(surah, ayah)].contains('\u06E9');
    final last = unitsOfWord(surah, ayah, words.length - 1);
    final out =
        List<String>.filled(last.first + last.count + (sajda ? 1 : 0), '');
    for (var w = 0; w < words.length; w++) {
      out[unitOfWord(surah, ayah, w)] = words[w];
    }
    return out;
  }

  /// The recitation look of Indo-Pak word [word] of verse [surah]:[ayah]:
  /// its unit's; for the word on two units (37:130) the one that tells the
  /// reader more (a slip, then a skipped word, the word being read, a word
  /// still to come, a word read).
  static QcfWordLook? wordLook(
      QcfWordLookFn? lookOf, int surah, int ayah, int word) {
    if (lookOf == null) return null;
    final u = unitsOfWord(surah, ayah, word);
    var look = lookOf(surah, ayah, u.first);
    for (var k = 1; k < u.count; k++) {
      final next = lookOf(surah, ayah, u.first + k);
      if (_rank(next) > _rank(look)) look = next;
    }
    return look;
  }

  /// The look to draw at QCF unit [unit]: [wordLook] of the word that
  /// starts there, else the unit's own.
  static QcfWordLook? unitLook(
      QcfWordLookFn? lookOf, int surah, int ayah, int unit) {
    if (lookOf == null) return null;
    final w = wordOfUnit(surah, ayah, unit);
    return w != null && unitOfWord(surah, ayah, w) == unit
        ? wordLook(lookOf, surah, ayah, w)
        : lookOf(surah, ayah, unit);
  }

  static int _rank(QcfWordLook? look) => switch (look?.state) {
        null => -1,
        QcfReciteState.read => 0,
        QcfReciteState.pending => 1,
        QcfReciteState.hidden => 2,
        QcfReciteState.current => 3,
        QcfReciteState.skipped => 4,
        QcfReciteState.wrong => 5,
      };

  // ── Running text ──────────────────────────────────────────────────

  /// The font's own space, in letter sizes (400 of 2048 units).
  static const double spaceEm = 400 / 2048;

  /// [style] for verses set as running text (the Basmala, a tafsīr verse,
  /// a share picture, a sūra list): the gap between words is the page's
  /// centred gap ([centredGapEm]), the font's space and the rest added as
  /// word spacing. Word spacing leaves the ligatures on; only letter
  /// spacing turns them off.
  static TextStyle textStyle({
    required double fontSize,
    double height = pageLineHeightEm,
    Color? color,
  }) =>
      style(fontSize: fontSize, height: height, color: color)
          .copyWith(wordSpacing: (centredGapEm - spaceEm) * fontSize);

  /// Verse [surah]:[ayah] as one span: its words in [ink], then (with
  /// [withNumber]) its number and stop sign in [markerColor] (or [ink]).
  static TextSpan span(
    int surah,
    int ayah, {
    required Color ink,
    Color? markerColor,
    bool withNumber = true,
  }) {
    final sign = withNumber ? verseSign(surah, ayah) : null;
    return TextSpan(
      style: TextStyle(color: ink),
      children: [
        TextSpan(text: verseWords(surah, ayah).join(' ')),
        if (sign != null)
          TextSpan(text: ' $sign', style: TextStyle(color: markerColor ?? ink)),
      ],
    );
  }

  // ── Measuring ────────────────────────────────────────────────────────

  static final Map<String, double> _unitW = {};

  /// Natural width of one word (or verse number) at [fontSize], measured
  /// once.
  static double unitWidth(String word, double fontSize) {
    final key = '$word|${fontSize.toStringAsFixed(3)}';
    final hit = _unitW[key];
    if (hit != null) return hit;
    final tp = TextPainter(
      text: TextSpan(text: word, style: style(fontSize: fontSize)),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    if (_unitW.length > 20000) _unitW.clear();
    return _unitW[key] = w;
  }

  // ── The page ─────────────────────────────────────────────────────────

  /// Height of a Muṣḥaf line slot that the letters may fill, in em of the
  /// page size: Nastaleeq's marks reach high and its tails low, so the
  /// letter size is never taller than a slot allows.
  static const double pageLineHeightEm = 1.9;

  /// The smallest gap between two words of a justified line, and the gap
  /// on a centred line, in em of the page size.
  static const double minGapEm = 0.22;
  static const double centredGapEm = 0.30;

  /// The page size aimed for, as a share of the line width; a page goes
  /// smaller only as far as its longest justified line needs.
  static const double pageSizePerWidth = 0.062;

  static final Map<String, double> _pageSizeCache = {};

  /// The ONE letter size of [page]: every justified line fits [lineWidth]
  /// with at least [minGapEm] between its words, and no line is taller than
  /// a slot of [lineHeight] (0: no height limit). Shorter lines share their
  /// spare width out as wider gaps; a word is never squashed or stretched.
  static double pageFontSize(
    QuranPage page, {
    required double lineWidth,
    required double lineHeight,
  }) {
    final key =
        '${page.pageNumber}|${lineWidth.round()}|${lineHeight.round()}';
    final cached = _pageSizeCache[key];
    if (cached != null) return cached;
    var size = lineWidth * pageSizePerWidth;
    if (lineHeight > 0) {
      final byHeight = lineHeight / pageLineHeightEm;
      if (byHeight < size) size = byHeight;
    }
    const probe = 20.0;
    for (final line in page.lines) {
      if (line.ayahs.isEmpty || line.ayahs.last.centered) continue;
      final fit = lineFitSize(line, lineWidth, probe: probe);
      if (fit != null && fit < size) size = fit;
    }
    return _pageSizeCache[key] = size;
  }

  /// The largest size at which [line] fits [lineWidth] with [minGapEm]
  /// between its units (null for an empty line).
  static double? lineFitSize(Line line, double lineWidth,
      {double probe = 20.0}) {
    var inked = 0.0;
    var units = 0;
    for (final a in line.ayahs) {
      final p = piece(a.id - 1, a.linePart);
      for (final w in p.words) {
        inked += unitWidth(w, probe);
        units++;
      }
      if (p.sign != null) {
        inked += unitWidth(p.sign!, probe);
        units++;
      }
    }
    if (units == 0 || inked <= 0) return null;
    final perEm = inked / probe + (units - 1) * minGapEm;
    return lineWidth / perEm;
  }
}

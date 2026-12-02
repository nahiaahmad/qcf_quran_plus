import '../../qcf_quran_plus.dart' show getPageNumber, getPageData;
import '../data/qcf_layout.dart';
import '../models/ayah.dart';
import '../models/quran_page.dart';

/// The QCF4 page fonts' own line layout (see data/qcf_layout.dart): the lines
/// the King Fahd page fonts were drawn for, with every justified line one full
/// width. The QCF Muṣḥaf draws these; DigitalKhatt keeps [QuranPage.lines].
class QcfLayout {
  QcfLayout._();

  static final Map<int, List<Line>> _cache = {};

  /// Verse [surah]:[ayah] in its page's QCF glyphs (words, pause marks and
  /// the verse sign, line breaks removed), with its page number; null when
  /// the verse is unknown. Word Details draws the verse with it.
  static ({int page, String glyphs})? verseGlyphs(int surah, int ayah) {
    final int page;
    try {
      page = getPageNumber(surah, ayah);
    } catch (_) {
      return null;
    }
    // The page's verses in order: the k-th verse is the k-th distinct id.
    final verses = <(int, int)>[
      for (final e in getPageData(page))
        for (var a = e['start'] as int; a <= (e['end'] as int); a++)
          (e['surah'] as int, a),
    ];
    final k = verses.indexOf((surah, ayah));
    if (k < 0) return null;
    final ids = <int>[];
    final glyphs = <int, String>{};
    for (final row in qcfLayout[page - 1]) {
      for (final p in row.skip(1)) {
        final l = p as List<Object>;
        final id = l[0] as int;
        if (!glyphs.containsKey(id)) ids.add(id);
        glyphs[id] = (glyphs[id] ?? '') + (l[1] as String);
      }
    }
    if (k >= ids.length) return null;
    return (page: page, glyphs: glyphs[ids[k]]!);
  }

  /// The lines of [page] for the QCF page fonts, verse pieces in reading order.
  static List<Line> linesFor(QuranPage page) =>
      _cache.putIfAbsent(page.pageNumber, () {
        final byId = {for (final a in page.ayahs) a.id: a};
        final part = <int, int>{};
        final out = <Line>[];
        for (final row in qcfLayout[page.pageNumber - 1]) {
          final centred = row[0] as bool;
          final pieces = <Ayah>[];
          for (final p in row.skip(1)) {
            final l = p as List<Object>;
            final a = byId[l[0] as int]!;
            final k = part[a.id] = (part[a.id] ?? -1) + 1;
            pieces.add(Ayah.fromAya(
              ayah: a,
              aya: a.ayah,
              othmanicAyah: a.othmanicAyah,
              qcfData: l[1] as String,
              ayaText: a.ayahText,
              centered: centred,
              linePart: k,
            ));
          }
          out.add(Line(pieces, centered: centred));
        }
        return out;
      });
}

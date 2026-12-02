import '../data/qcf_layout.dart';
import '../models/ayah.dart';
import '../models/quran_page.dart';

/// The QCF4 page fonts' own line layout (see data/qcf_layout.dart): the lines
/// the King Fahd page fonts were drawn for, with every justified line one full
/// width. The QCF Muṣḥaf draws these; DigitalKhatt keeps [QuranPage.lines].
class QcfLayout {
  QcfLayout._();

  static final Map<int, List<Line>> _cache = {};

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

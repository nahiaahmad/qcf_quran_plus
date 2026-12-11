import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show ColorFilter;

import '../models/quran_page.dart';
import 'font_loader_service.dart';
import 'quran_text_styles.dart';

/// The QCF page glyph fonts drawn at ONE true size per page.
///
/// Each QCF page font is drawn for its own page: every justified line of a
/// page is almost exactly as wide as the others. So one font size, set by the
/// widest justified line, fills the line width on the whole page. The letters
/// are never stretched or squashed in either direction; the last few points a
/// shorter line lacks are shared out as equal gaps between its words
/// ([gapFor]).
class QcfPage {
  QcfPage._();

  static const double _ref = 100;

  /// Space between a QCF line and each side of the screen (the page view's
  /// width): close to the edge but not stuck to it, about the reference's
  /// margin (owner 2026-12-02: 4 was «too close … not to what it used to be»,
  /// which was 20).
  static const double sideInset = 10;

  /// The letters' size as a share of the size that would fill the line
  /// width with no room between words. Below 1 the line keeps that share of
  /// its width as gaps between its words (owner 2026-12-02: «more space
  /// between the words … ours feel compacted»).
  static double glyphScale = 0.93;

  /// Gap between the words of a centred line, in em of the page size.
  static const double centredGapEm = 0.18;

  static final Map<String, bool> _zeroAdvance = {};
  static final Map<String, double> _unitW = {};

  /// Width of one unit (a word with its marks, or a verse sign) at
  /// [fontSize], measured once.
  static double unitWidth(String glyphs, int page, double fontSize) {
    final key = '$page|$glyphs|${fontSize.toStringAsFixed(3)}';
    final hit = _unitW[key];
    if (hit != null) return hit;
    final v = naturalWidth(glyphs, page, fontSize);
    // Only a measure in the page's own font is kept.
    if (QcfFontLoader.isFontLoaded(page)) _unitW[key] = v;
    return v;
  }

  /// Whether [glyph] draws over the glyph before it (a QCF pause mark has no
  /// width of its own, or almost none: across the 604 fonts the marks' advance
  /// is at most 0.8% of the em, e.g. «صلى» on page 7 is 20/2500, while the
  /// narrowest word is over 20%; 2% splits them cleanly).
  static bool isZeroAdvance(String glyph, int page) {
    final key = '$page|$glyph';
    final hit = _zeroAdvance[key];
    if (hit != null) return hit;
    final v = naturalWidth(glyph, page, _ref) < 0.02 * _ref;
    // Only a measure in the page's own font is kept.
    if (QcfFontLoader.isFontLoaded(page)) _zeroAdvance[key] = v;
    return v;
  }

  /// The words of [body] (one QCF glyph each, any zero-width marks after it
  /// kept with it), in reading order. Spaces are dropped.
  static List<String> words(String body, int page) {
    final out = <String>[];
    for (final r in body.runes) {
      if (r == 0x20 || r == 0x0A) continue;
      final g = String.fromCharCode(r);
      if (out.isNotEmpty && isZeroAdvance(g, page)) {
        out[out.length - 1] += g;
      } else {
        out.add(g);
      }
    }
    return out;
  }

  /// One-colour text that keeps a QCF glyph's light layers light: dark and
  /// mid layers (letters, marks, tajwīd colours) become [ink]; the pale
  /// layers (brightness above about 0.8, like the ground under a pause
  /// mark) become [paper]. A linear map; the channels clamp it.
  static ColorFilter inkPaperFilter(Color ink, Color paper) {
    const pivot = 200.0, width = 15.0;
    List<double> row(double i, double p) {
      final d = (p - i) / width;
      return [d * 0.299, d * 0.587, d * 0.114, 0, i - d * pivot];
    }

    return ColorFilter.matrix([
      ...row(ink.r * 255, paper.r * 255),
      ...row(ink.g * 255, paper.g * 255),
      ...row(ink.b * 255, paper.b * 255),
      0, 0, 0, 1, 0,
    ]);
  }

  /// Dark mode for coloured QCF text: light and dark change places and every
  /// hue stays itself (owner 2026-12-11; plain inversion turned green into
  /// pink). The page draws from its own night palette ([QcfNightPalette]);
  /// this stands in until that copy of the font is registered.
  static const ColorFilter invertFilter = ColorFilter.matrix([
    0.402, -1.174, -0.228, 0, 255, //
    -0.598, -0.174, -0.228, 0, 255, //
    -0.598, -1.174, 0.772, 0, 255, //
    0, 0, 0, 1, 0,
  ]);

  /// The QCF glyph text of [line] (one glyph per word, the verse sign
  /// included), the same pieces [QuranLine] draws.
  static String lineText(Line line) =>
      line.ayahs.map((a) => a.qcfData.trimRight()).join();

  /// Whether [line] fills the width (the print centres a few short lines).
  static bool isJustified(Line line) =>
      !(line.ayahs.isNotEmpty && line.ayahs.last.centered);

  /// Natural width of [text] in page [page]'s font at [fontSize].
  static double naturalWidth(String text, int page, double fontSize) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: QuranTextStyles.qcfStyle(pageNumber: page, fontSize: fontSize),
      ),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }

  /// A full justified line of the QCF4 page fonts, in em (the median over
  /// all 604 pages; each page font is within about 1.5% of it).
  static const double fullLineEm = 16.086;

  /// The ONE letter size of the Muṣḥaf at [lineWidth] (owner 2026-12-02:
  /// «text is not identical in many pages … Al-Sajda turned with tiny
  /// font»): a full line fills [lineWidth] times [glyphScale], the same on
  /// every page, as printed. Null until [page]'s font is loaded (the words
  /// are measured in it).
  static double? pageFontSize(QuranPage page, double lineWidth) {
    if (lineWidth <= 0 || !QcfFontLoader.isFontLoaded(page.pageNumber)) {
      return null;
    }
    return lineWidth / fullLineEm * glyphScale;
  }

  /// The gap added after every glyph of a justified [line] so it ends exactly
  /// at [lineWidth] (0 for a centred line, or one already full).
  static double gapFor(Line line, int page, double fontSize, double lineWidth) {
    if (!isJustified(line)) return 0;
    final text = lineText(line);
    // Flutter adds letter spacing after every character, spaces too.
    final glyphs = text.runes.length;
    if (glyphs == 0) return 0;
    final spare = lineWidth - naturalWidth(text, page, fontSize);
    return spare > 0 ? spare / glyphs : 0;
  }
}

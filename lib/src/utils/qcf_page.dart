import 'dart:math' as math;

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
  /// width of its own).
  static bool isZeroAdvance(String glyph, int page) {
    final key = '$page|$glyph';
    final hit = _zeroAdvance[key];
    if (hit != null) return hit;
    final v = naturalWidth(glyph, page, _ref) < 0.5;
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

  /// Dark mode for coloured QCF text: colours inverted.
  static const ColorFilter invertFilter = ColorFilter.matrix([
    -1, 0, 0, 0, 255, //
    0, -1, 0, 0, 255, //
    0, 0, -1, 0, 255, //
    0, 0, 0, 1, 0,
  ]);
  static final Map<String, double> _sizes = {};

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

  /// The font size at which the widest justified line of [page] is exactly
  /// [lineWidth] wide. Null until the page's font is loaded (a measure taken
  /// with the fallback font would be wrong).
  static double? pageFontSize(QuranPage page, double lineWidth) {
    if (lineWidth <= 0 || !QcfFontLoader.isFontLoaded(page.pageNumber)) {
      return null;
    }
    final key = '${page.pageNumber}|${lineWidth.toStringAsFixed(1)}|$glyphScale';
    final hit = _sizes[key];
    if (hit != null) return hit;
    double widest = 0;
    for (final l in page.lines) {
      if (l.ayahs.isEmpty || !isJustified(l)) continue;
      widest = math.max(
          widest, naturalWidth(lineText(l), page.pageNumber, _ref));
    }
    if (widest == 0) {
      for (final l in page.lines) {
        if (l.ayahs.isEmpty) continue;
        widest = math.max(
            widest, naturalWidth(lineText(l), page.pageNumber, _ref));
      }
    }
    if (widest == 0) return null;
    return _sizes[key] = lineWidth / widest * _ref * glyphScale;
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

import 'dart:math' as math;

import 'package:flutter/painting.dart';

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

  /// Space between a QCF line and each side of its page box: the lines reach
  /// almost to the edge (owner 2026-12-02).
  static const double sideInset = 4;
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
    final key = '${page.pageNumber}|${lineWidth.toStringAsFixed(1)}';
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
    return _sizes[key] = lineWidth / widest * _ref;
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

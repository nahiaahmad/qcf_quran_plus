import 'package:flutter/widgets.dart';

import '../../qcf_quran_plus.dart' show getaya_noQCF;
import '../utils/qcf_layout.dart';
import '../utils/qcf_page.dart';
import '../utils/qcf_recite.dart';
import '../utils/qcf_unit_style.dart';

/// One verse in its page's QCF glyphs, reflowed into lines of any width at
/// any size (the focus view, owner 2026-12-02: «big lines» that auto-scroll
/// while the audio plays). The same words, pause marks and verse sign as
/// the page, drawn exactly as the page draws them (see [QcfUnitStyles]);
/// only the line breaks are the screen's. Words wrap right to left and
/// never break inside.
class QcfReflowVerse extends StatelessWidget {
  const QcfReflowVerse({
    super.key,
    required this.surah,
    required this.ayah,
    required this.fontSize,
    this.isTajweed = true,
    this.isDark = false,
    this.inkColor,
    this.paperColor,
    this.signFilter,
    this.tint,
    this.wordLook,
  });

  final int surah;
  final int ayah;
  final double fontSize;
  final bool isTajweed;
  final bool isDark;
  final Color? inkColor;
  final Color? paperColor;
  final ColorFilter? signFilter;

  /// Glass over the whole verse (the verse playing or recited), or null.
  final Color? tint;

  /// Each word's recitation look (see [QuranLine.wordLook]).
  final QcfWordLookFn? wordLook;

  @override
  Widget build(BuildContext context) {
    final v = QcfLayout.verseGlyphs(surah, ayah);
    if (v == null) return const SizedBox.shrink();
    final styles = QcfUnitStyles(
      page: v.page,
      fontSize: fontSize,
      tajweed: isTajweed,
      dark: isDark,
      ink: inkColor,
      paper: paperColor,
      signFilter: signFilter,
    );
    final sign = getaya_noQCF(surah, ayah);
    final hasSign = v.glyphs.endsWith(sign);
    final body =
        hasSign ? v.glyphs.substring(0, v.glyphs.length - sign.length) : v.glyphs;
    final words = QcfPage.words(body, v.page);
    final lineH = fontSize * 1.75;
    final children = <Widget>[
      for (var k = 0; k < words.length; k++)
        if (hasSign && k == words.length - 1)
          // The verse sign never wraps onto a line of its own: it stays
          // with the verse's last word.
          Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.rtl,
            children: [
              _unit(styles, words[k], wordLook?.call(surah, ayah, k), lineH),
              SizedBox(width: fontSize * 0.35),
              _unit(styles, sign, null, lineH, isSign: true),
            ],
          )
        else
          _unit(styles, words[k], wordLook?.call(surah, ayah, k), lineH),
      if (hasSign && words.isEmpty) _unit(styles, sign, null, lineH, isSign: true),
    ];
    final wrap = Wrap(
      textDirection: TextDirection.rtl,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      // A clear space between words (owner 2026-12-04: «in vertical layout
      // the words are stuck to each other»): half the letter size, as a
      // printed word space reads, not the Muṣḥaf line's tight justification.
      // Round 7 (owner 2026-12-04: «words are too close to each other …
      // this issue is everywhere»): a clear word space, three quarters of
      // the letter size, on every screen that reflows a verse.
      spacing: fontSize * 0.75,
      runSpacing: fontSize * 0.10,
      children: children,
    );
    final t = tint;
    if (t == null) {
      return Padding(
          padding: EdgeInsets.symmetric(vertical: fontSize * 0.2), child: wrap);
    }
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: fontSize * 0.35, vertical: fontSize * 0.2),
      decoration: QcfUnitStyles.glass(t, lineH, dark: isDark),
      child: wrap,
    );
  }

  Widget _unit(QcfUnitStyles styles, String glyphs, QcfWordLook? look,
      double lineH,
      {bool isSign = false}) {
    final style = isSign ? styles.sign : styles.forLook(look);
    final box = SizedBox(
      width: QcfPage.unitWidth(glyphs, styles.page, styles.fontSize),
      height: lineH,
      child: OverflowBox(
        minWidth: 0,
        maxWidth: double.infinity,
        minHeight: 0,
        maxHeight: double.infinity,
        child: styles.unit(glyphs, style, look),
      ),
    );
    if (look?.lens != true) return box;
    // The magnifier over the word being recited.
    return DecoratedBox(
      decoration: QcfUnitStyles.lens(lineH * 0.9, dark: isDark),
      child: Padding(
        // Room for the word magnified by 1.18 (owner: «does not fully
        // cover a long word»).
        padding: EdgeInsets.symmetric(horizontal: fontSize * 0.32),
        child: box,
      ),
    );
  }
}

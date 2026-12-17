import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../../qcf_quran_plus.dart' show getaya_noQCF;
import '../utils/font_loader_service.dart';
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
class QcfReflowVerse extends StatefulWidget {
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
    this.onWrongWordLongPress,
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

  /// A long press on a word drawn wrong (see
  /// [QuranLine.onWrongWordLongPress]); elsewhere the verse's own detector.
  final QcfWrongWordLongPressFn? onWrongWordLongPress;

  @override
  State<QcfReflowVerse> createState() => _QcfReflowVerseState();
}

class _QcfReflowVerseState extends State<QcfReflowVerse> {
  // The verse as last built, and what it was built from (heat, round 9:
  // a verse whose words look the same keeps what it built).
  Widget? _built;
  List<Object?>? _builtFrom;

  @override
  Widget build(BuildContext context) {
    final v = QcfLayout.verseGlyphs(widget.surah, widget.ayah);
    if (v == null) return const SizedBox.shrink();
    if (!widget.isDark || !widget.isTajweed) return _buildOnce(context, v);
    QcfFontLoader.wantNightFont(v.page);
    return ListenableBuilder(
      listenable: QcfFontLoader.lateNightFonts,
      builder: (context, _) => _buildOnce(context, v),
    );
  }

  Widget _buildOnce(BuildContext context, ({String glyphs, int page}) v) {
    final w = widget;
    final lookOf = w.wordLook;
    final from = <Object?>[
      w.surah, w.ayah, w.fontSize, w.isTajweed, w.isDark, w.inkColor,
      w.paperColor, w.signFilter, w.tint, lookOf, w.onWrongWordLongPress,
      QcfFontLoader.reciteFontsLoaded(v.page, w.isDark),
      w.isDark && w.isTajweed && QcfFontLoader.nightFontLoaded(v.page),
      if (lookOf != null)
        for (var k = 0; k < _wordCount(v); k++) lookOf(w.surah, w.ayah, k),
    ];
    final built = _built;
    if (built != null && listEquals(from, _builtFrom)) return built;
    _builtFrom = from;
    // Its own layer: a word growing or filling with colour repaints this
    // verse only.
    return _built = RepaintBoundary(child: _build(context, v));
  }

  int? _count;
  int _wordCount(({String glyphs, int page}) v) => _count ??= () {
        final sign = getaya_noQCF(widget.surah, widget.ayah);
        final body = v.glyphs.endsWith(sign)
            ? v.glyphs.substring(0, v.glyphs.length - sign.length)
            : v.glyphs;
        return QcfPage.words(body, v.page).length;
      }();

  @override
  void didUpdateWidget(covariant QcfReflowVerse old) {
    super.didUpdateWidget(old);
    if (old.surah != widget.surah || old.ayah != widget.ayah) _count = null;
  }

  Widget _build(BuildContext context, ({String glyphs, int page}) v) {
    final surah = widget.surah, ayah = widget.ayah;
    final fontSize = widget.fontSize, isTajweed = widget.isTajweed;
    final isDark = widget.isDark, inkColor = widget.inkColor;
    final paperColor = widget.paperColor, signFilter = widget.signFilter;
    final tint = widget.tint, wordLook = widget.wordLook;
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
              _unit(styles, words[k], wordLook?.call(surah, ayah, k), lineH, word: k),
              SizedBox(width: fontSize * 0.35),
              _unit(styles, sign, null, lineH, isSign: true),
            ],
          )
        else
          _unit(styles, words[k], wordLook?.call(surah, ayah, k), lineH, word: k),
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
    // One shape with or without the band (hand test 3): a band coming or
    // going never builds the words anew, so a growing word keeps easing.
    return DecoratedBox(
      decoration: t == null
          ? const BoxDecoration()
          : QcfUnitStyles.glass(t, lineH, dark: isDark),
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: t == null ? 0 : fontSize * 0.35,
            vertical: fontSize * 0.2),
        child: wrap,
      ),
    );
  }

  Widget _unit(QcfUnitStyles styles, String glyphs, QcfWordLook? look,
      double lineH,
      {bool isSign = false, int? word}) {
    final style = isSign ? styles.sign : styles.forLook(look);
    final box = SizedBox(
      width: QcfPage.unitWidth(glyphs, styles.page, styles.fontSize),
      height: lineH,
      child: OverflowBox(
        minWidth: 0,
        maxWidth: double.infinity,
        minHeight: 0,
        maxHeight: double.infinity,
        child: styles.unit(glyphs, style, look,
            reciting: widget.wordLook != null),
      ),
    );
    // The magnifier is the page-wide QcfLensOverlay (round 8).
    final onWrong = widget.onWrongWordLongPress;
    if (onWrong == null || word == null || look?.state != QcfReciteState.wrong) {
      return box;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (d) => onWrong(widget.surah, widget.ayah, word, d),
      child: box,
    );
  }
}

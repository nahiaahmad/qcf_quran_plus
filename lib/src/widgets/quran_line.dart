import 'dart:ui' as ui;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import '../../qcf_quran_plus.dart';

/// Renders a single line of Quran text using QCF fonts with highlight support.
///
/// **Performance optimizations applied:**
/// - All heavy text processing (trim, substring, glyph lookup) is moved
///   to `initState` and `didUpdateWidget`.
/// - Processing happens **once** per line instead of 60 times a second during UI rendering.
/// - Removed `Isolate` because package functions (like getaya_noQCF) may contain
///   unsendable objects (like Completers). Synchronous caching is fast enough to prevent jank.
class QuranLine extends StatefulWidget {
  const QuranLine(
    this.line,
    this.bookmarks, {
    super.key,
    this.boxFit = BoxFit.fill,
    this.onLongPress,
    this.ayahStyle,
    this.isTajweed = true,
    this.isDark = false,
    this.ayahNumberFilter,
    this.useDigitalKhatt = false,
    this.inkColor,
    this.markerColor,
    this.dkFontSize,
    this.qcfFontSize,
    this.paperColor,
    this.wordLook,
    this.wordLookListenable,
  });

  final Line line;
  final List<HighlightVerse> bookmarks;
  final BoxFit boxFit;
  final void Function(
    int surahNumber,
    int verseNumber,
    LongPressStartDetails details,
  )?
  onLongPress;
  final TextStyle? ayahStyle;
  final bool isTajweed;
  final bool isDark;

  /// Optional [ColorFilter] applied to the end-of-verse number glyph.
  ///
  /// When non-null, this filter overrides the default light/dark behavior
  /// for the ayah-number glyph only. Pass any [ColorFilter] — for example
  /// [ColorFilter.mode] for a flat color, or [ColorFilter.matrix] for a
  /// hue rotation that preserves the glyph's internal shading.
  ///
  /// Defaults to `null` (preserves the original light/dark behavior).
  final ColorFilter? ayahNumberFilter;

  /// Draw the line in DigitalKhatt (see [DkQuran]) instead of the QCF page
  /// glyph fonts. Letters keep their true proportions; a justified line is
  /// filled by widening the space between words.
  final bool useDigitalKhatt;

  /// DigitalKhatt only: colour of uncoloured text. Defaults to a soft
  /// near-black (white in dark mode).
  final Color? inkColor;

  /// DigitalKhatt only: colour of the end-of-verse sign and number.
  final Color? markerColor;

  /// DigitalKhatt only: the page's font size (see [DkQuran.pageFontSize]) so
  /// every line of a page has the same letter size. Defaults to one that fills
  /// the line height.
  final double? dkFontSize;

  /// QCF only: the page's one true font size (see [QcfPage.pageFontSize]).
  /// When set, the line is drawn at that size and never stretched: a
  /// justified line ends at the line width by equal gaps after its glyphs,
  /// and uncoloured text takes [inkColor]. When null, the old FittedBox
  /// behaviour stays (each line stretched to fill its box).
  final double? qcfFontSize;

  /// QCF true size only: the page colour. The light layers of a QCF glyph
  /// (the pale ground under a pause mark) take it, so they never show as a
  /// dark box when the text is drawn in one ink.
  final Color? paperColor;

  /// QCF true size only: each word's look while the reader recites (see
  /// [QcfWordLook]); null draws the page as it is.
  final QcfWordLookFn? wordLook;

  /// Rebuilds the line when the recitation looks change.
  final Listenable? wordLookListenable;

  @override
  State<QuranLine> createState() => _QuranLineState();
}

class _QuranLineState extends State<QuranLine> {
  /// The magnifier has arrived on this line (it glides in on the first frame).
  bool _lensIn = false;

  void _arriveLens() {
    if (mounted && !_lensIn) setState(() => _lensIn = true);
  }

  /// Pre-processed data (text, glyph, etc.) stored in memory
  late final List<_AyahDisplayData> _displayData;

  @override
  void initState() {
    super.initState();
    _displayData = _processData();
  }

  List<_AyahDisplayData> _processData() {
    return widget.line.ayahs.reversed.map((ayah) {
      final currentQcfText = ayah.qcfData.trimRight();
      final glyph = getaya_noQCF(ayah.surahNumber, ayah.ayahNumber);
      final hasGlyph = currentQcfText.endsWith(glyph);

      final textWithoutGlyph = hasGlyph
          ? currentQcfText.substring(0, currentQcfText.length - glyph.length)
          : currentQcfText;

      return _AyahDisplayData(
        textWithoutGlyph: textWithoutGlyph,
        glyph: glyph,
        hasGlyph: hasGlyph,
        surahNumber: ayah.surahNumber,
        ayahNumber: ayah.ayahNumber,
      );
    }).toList();
  }

  @override
  void didUpdateWidget(covariant QuranLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Re-process only if the actual line data has changed
    if (oldWidget.line != widget.line) {
      _processData();
    }
  }

  /// Processes text strings ONCE synchronously.
  /// This eliminates scroll jank without the need for Isolates.

  @override
  Widget build(BuildContext context) {
    // If empty (safety check), return invisible box
    if (_displayData.isEmpty) {
      return const SizedBox.shrink();
    }
    if (widget.useDigitalKhatt) return _buildDigitalKhatt(context);
    if (widget.qcfFontSize != null) {
      final looks = widget.wordLookListenable;
      if (looks != null) {
        return ListenableBuilder(
          listenable: looks,
          builder: (context, _) => LayoutBuilder(
              builder: (context, box) => _buildQcf(context, box)),
        );
      }
      return LayoutBuilder(builder: (context, box) => _buildQcf(context, box));
    }
    return _buildQcf(context, null);
  }

  Widget _buildQcf(BuildContext context, BoxConstraints? box) {
    final page = widget.line.ayahs.first.page;
    final trueSize = box != null && box.maxWidth.isFinite;
    if (trueSize) return _buildQcfWords(context, box);
    final fs = trueSize ? widget.qcfFontSize! : 23.55;
    final gap = trueSize
        ? QcfPage.gapFor(widget.line, page, fs, box.maxWidth)
        : 0.0;
    final defaultStyle = QuranTextStyles.qcfStyle(
      fontSize: fs,
      height: 1.45,
      pageNumber: page,
    );

    var finalStyle = widget.ayahStyle != null
        ? defaultStyle.merge(widget.ayahStyle!)
        : defaultStyle;
    if (trueSize) {
      finalStyle = finalStyle.copyWith(fontSize: fs, letterSpacing: gap);
    }

    ColorFilter? textFilter;
    if (widget.isDark && widget.isTajweed) {
      textFilter = const ColorFilter.matrix([
        -1,
        0,
        0,
        0,
        255,
        0,
        -1,
        0,
        0,
        255,
        0,
        0,
        -1,
        0,
        255,
        0,
        0,
        0,
        1,
        0,
      ]);
    } else if (widget.isDark && !widget.isTajweed) {
      textFilter = ColorFilter.mode(
          trueSize ? (widget.inkColor ?? Colors.white) : Colors.white,
          BlendMode.srcIn);
    } else if (!widget.isDark && !widget.isTajweed) {
      textFilter = ColorFilter.mode(
          trueSize ? (widget.inkColor ?? Colors.black) : Colors.black,
          BlendMode.srcIn);
    }
    final highlightMap = {
      for (var h in widget.bookmarks) '${h.surah}_${h.verseNumber}': h,
    };
    final textWidget = RichText(
      // The pieces are stored last-first (see _processData) for a
      // left-to-right run; inside each piece the glyphs read right to left.
      // Say so on EVERY QCF line (pages 1-2 too), or an RTL ambience flips
      // the pieces' order (owner 2026-12-02: al-Baqara page 2 out of order).
      textDirection: TextDirection.ltr,
      text: TextSpan(
        // Build is now ultra-light and fast!
        children: _displayData.map((data) {
          final highlight =
              highlightMap['${data.surahNumber}_${data.ayahNumber}'];

          final isHighlighted = highlight?.color != Colors.transparent;

          TextStyle mainTextStyle = finalStyle.copyWith(height: null);
          if (textFilter != null) {
            mainTextStyle = mainTextStyle
                .copyWith(color: null)
                .merge(
                  TextStyle(foreground: Paint()..colorFilter = textFilter),
                );
          }

          TextStyle numberTextStyle = finalStyle.copyWith(height: null);
          if (widget.ayahNumberFilter != null) {
            // Custom ayah-number filter overrides every other behavior so
            // host apps can recolor the glyph (e.g. via hue rotation) to
            // match their palette.
            numberTextStyle = numberTextStyle
                .copyWith(color: null)
                .merge(
                  TextStyle(
                    foreground: Paint()
                      ..colorFilter = widget.ayahNumberFilter!,
                  ),
                );
          } else if (widget.isDark) {
            numberTextStyle = numberTextStyle
                .copyWith(color: null)
                .merge(
                  TextStyle(
                    foreground: Paint()
                      ..colorFilter = const ColorFilter.matrix([
                        -1,
                        0,
                        0,
                        0,
                        255,
                        0,
                        -1,
                        0,
                        0,
                        255,
                        0,
                        0,
                        -1,
                        0,
                        255,
                        0,
                        0,
                        0,
                        1,
                        0,
                      ]),
                  ),
                );
          }

          final ayahTextWidget = Text.rich(
            TextSpan(
              children: [
                TextSpan(text: data.textWithoutGlyph, style: mainTextStyle),
                if (data.hasGlyph)
                  TextSpan(text: data.glyph, style: numberTextStyle),
              ],
            ),
          );

          return WidgetSpan(
            child: GestureDetector(
              onLongPressStart: (details) => widget.onLongPress?.call(
                data.surahNumber,
                data.ayahNumber,
                details,
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4.0),
                  color: isHighlighted
                      ? highlight?.color.withOpacity(0.4)
                      : null,
                ),
                child: ayahTextWidget,
              ),
            ),
          );
        }).toList(),
        style: finalStyle,
      ),
    );

    if (trueSize) {
      // One true size: the line keeps its letters as drawn; the glyphs' own
      // box is taller than the slot, so it is centred on the slot and may
      // reach into its neighbours' space (nothing is clipped).
      return SizedBox(
        width: box.maxWidth,
        height: box.maxHeight.isFinite ? box.maxHeight : null,
        child: OverflowBox(
          minWidth: 0,
          maxWidth: double.infinity,
          minHeight: 0,
          maxHeight: double.infinity,
          child: textWidget,
        ),
      );
    }
    return FittedBox(fit: widget.boxFit, child: textWidget);
  }
}

extension _DigitalKhattLine on _QuranLineState {
  Widget _buildDigitalKhatt(BuildContext context) {
    final ink =
        widget.inkColor ??
        (widget.isDark ? const Color(0xFFF2EEE6) : const Color(0xFF191718));
    final marker = widget.markerColor ?? ink.withValues(alpha: 0.5);
    final justify = widget.boxFit == BoxFit.fill;
    final highlightMap = {
      for (var h in widget.bookmarks) '${h.surah}_${h.verseNumber}': h,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;
        final boxH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 44.0;
        final fontSize =
            widget.dkFontSize ??
            widget.ayahStyle?.fontSize ??
            boxH / DkQuran.pageLineHeightEm;
        final base = DkQuran.style(
          fontSize: fontSize,
          height: DkQuran.pageLineHeightEm,
        ).copyWith(leadingDistribution: TextLeadingDistribution.even);

        // Pieces in reading order (the line's ayahs are stored in order).
        var pieces = [
          for (final a in widget.line.ayahs)
            DkQuran.piece(
              index: a.id - 1,
              part: a.linePart,
              tajweed: widget.isTajweed,
              ink: ink,
              markerColor: marker,
            ),
        ];

        // A justified line is fitted like the print (DkQuran.fitLine):
        // stretched letters or wider gaps when it has room, tighter gaps and
        // narrow letter forms when it is long. The gap before a verse sign
        // counts as a word gap too. A centred line keeps its natural form.
        List<FontFeature> features = const [];
        double wordSpacing = DkQuran.comfortableGapEm * fontSize;
        if (justify) {
          final fit = DkQuran.fitLine(
            pieces,
            fontSize,
            maxW,
            key: '${[
              for (final a in widget.line.ayahs) '${a.id}.${a.linePart}'
            ].join(',')}|${maxW.round()}|${fontSize.toStringAsFixed(2)}',
          );
          features = fit.features;
          wordSpacing = fit.wordSpacing;
          pieces = DkQuran.stretchWords(pieces, fit.stretch);
        }
        final space = DkQuran.measureLine(const [], fontSize).space;
        final style =
            base.copyWith(wordSpacing: wordSpacing, fontFeatures: features);
        final markerGap = space + wordSpacing;

        // A Row lays the pieces out right-to-left in reading order. Gaps are
        // explicit boxes of exactly one justified word gap: DigitalKhatt would
        // pull a plain space next to a verse sign to zero width.
        final children = <Widget>[];
        for (int i = 0; i < pieces.length; i++) {
          final a = widget.line.ayahs[i];
          final highlight = highlightMap['${a.surahNumber}_${a.ayahNumber}'];
          final isHighlighted =
              highlight != null && highlight.color != Colors.transparent;
          if (i > 0) children.add(SizedBox(width: markerGap));
          children.add(
            GestureDetector(
              onLongPressStart: (details) => widget.onLongPress?.call(
                a.surahNumber,
                a.ayahNumber,
                details,
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4.0),
                  color: isHighlighted
                      ? highlight.color.withValues(alpha: 0.4)
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection: TextDirection.rtl,
                  children: [
                    if (pieces[i].body.isNotEmpty)
                      _withSajdaLine(
                        pieces[i].body,
                        style,
                        ink,
                        DkText(pieces[i].body, style: style, softWrap: false),
                      ),
                    if (pieces[i].marker != null) ...[
                      if (pieces[i].body.isNotEmpty)
                        SizedBox(width: markerGap),
                      DkText(
                        [
                          TextSpan(
                            text: pieces[i].marker,
                            style: TextStyle(color: pieces[i].markerColor),
                          ),
                        ],
                        style: style,
                        softWrap: false,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }

        return SizedBox(
          width: maxW,
          height: boxH,
          child: FittedBox(
            // Never stretch letters; only shrink a line that is too long.
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.rtl,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: children,
            ),
          ),
        );
      },
    );
  }
}

/// Lightweight immutable data class.
/// Contains everything needed to build the spans instantly.
class _AyahDisplayData {
  final String textWithoutGlyph;
  final String glyph;
  final bool hasGlyph;
  final int surahNumber;
  final int ayahNumber;

  const _AyahDisplayData({
    required this.textWithoutGlyph,
    required this.glyph,
    required this.hasGlyph,
    required this.surahNumber,
    required this.ayahNumber,
  });
}

/// [text] with the sajda line over its sajda words, if it has any: the
/// Madinah print's line over the words of each of the fifteen sajdas
/// ([DkQuran.sajdaRange]). Drawn over the text, never changing it.
Widget _withSajdaLine(
    List<InlineSpan> spans, TextStyle style, Color color, Widget text) {
  final plain = spans.map((s) => (s as TextSpan).text ?? '').join();
  final range = DkQuran.sajdaRange(plain);
  if (range == null) return text;
  return Builder(
    builder: (context) => CustomPaint(
      foregroundPainter: _SajdaLinePainter(
        spans: spans,
        style: style,
        range: range,
        color: color,
        scaler: MediaQuery.textScalerOf(context),
      ),
      child: text,
    ),
  );
}

class _SajdaLinePainter extends CustomPainter {
  _SajdaLinePainter({
    required this.spans,
    required this.style,
    required this.range,
    required this.color,
    required this.scaler,
  });

  final List<InlineSpan> spans;
  final TextStyle style;
  final ({int start, int end}) range;
  final Color color;
  final TextScaler scaler;

  /// The stroke, as a share of the font size.
  static const double strokeEm = 0.04;

  /// Where the line sits, as a share of the font size above the baseline:
  /// just over the words' marks, as in the print. (The font's own ascent
  /// reserves far more room above the letters than their ink takes.)
  static const double aboveBaselineEm = 1.15;

  @override
  void paint(Canvas canvas, Size size) {
    // The same layout DkText gives: one unwrapped right-to-left line, left
    // aligned in its own box.
    final tp = TextPainter(
      text: TextSpan(children: spans, style: style),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.left,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final boxes = tp.getBoxesForSelection(
      TextSelection(baseOffset: range.start, extentOffset: range.end),
      boxHeightStyle: ui.BoxHeightStyle.tight,
    );
    if (boxes.isEmpty) {
      tp.dispose();
      return;
    }
    var left = boxes.first.left, right = boxes.first.right;
    for (final b in boxes) {
      if (b.left < left) left = b.left;
      if (b.right > right) right = b.right;
    }
    final metrics = tp.computeLineMetrics();
    final fs = scaler.scale(style.fontSize ?? 14);
    final baseline = metrics.isEmpty ? boxes.first.bottom : metrics.first.baseline;
    final y = baseline - aboveBaselineEm * fs;
    tp.dispose();
    canvas.drawLine(
      Offset(left, y),
      Offset(right, y),
      Paint()
        ..color = color
        ..strokeWidth = strokeEm * fs
        ..strokeCap = StrokeCap.butt,
    );
  }

  @override
  bool shouldRepaint(_SajdaLinePainter old) =>
      old.range != range ||
      old.color != color ||
      old.style != style ||
      old.scaler != scaler ||
      !identical(old.spans, spans);
}


/// QCF at one true size, word by word (owner 2026-12-02): each word is one
/// unit (its glyph plus the zero-width pause marks drawn over it), the verse
/// sign another; a justified line shares its spare width out between the
/// units, never inside a word, so a pause mark stays on its word. Units are
/// laid out right to left in reading order.
extension _QcfWordsLine on _QuranLineState {
  Widget _buildQcfWords(BuildContext context, BoxConstraints box) {
    final page = widget.line.ayahs.first.page;
    final fs = widget.qcfFontSize!;
    final maxW = box.maxWidth;
    final boxH = box.maxHeight.isFinite ? box.maxHeight : null;
    // Spread to the line width only when the page asks for it (BoxFit.fill);
    // the print's centred lines (and the opening pages) stay centred.
    final justify =
        widget.boxFit == BoxFit.fill && QcfPage.isJustified(widget.line);
    final styles = QcfUnitStyles(
      page: page,
      fontSize: fs,
      tajweed: widget.isTajweed,
      dark: widget.isDark,
      ink: widget.inkColor,
      paper: widget.paperColor,
      signFilter: widget.ayahNumberFilter,
    );
    final signStyle = styles.sign;

    final highlightMap = {
      for (var h in widget.bookmarks) '${h.surah}_${h.verseNumber}': h,
    };

    // The line's units in reading order, grouped by verse piece.
    final groups = <({Ayah ayah, List<_QcfUnit> units})>[];
    for (final ayah in widget.line.ayahs) {
      final units = <_QcfUnit>[];
      final lookOf = widget.wordLook;
      final first = lookOf == null ? 0 : QcfWordIndex.firstWord(ayah);
      final text = ayah.qcfData.trimRight();
      final sign = getaya_noQCF(ayah.surahNumber, ayah.ayahNumber);
      final hasSign = text.endsWith(sign);
      final body = hasSign ? text.substring(0, text.length - sign.length) : text;
      var k = first;
      for (final w in QcfPage.words(body, page)) {
        final look = lookOf?.call(ayah.surahNumber, ayah.ayahNumber, k++);
        units.add((
          glyphs: w,
          style: styles.forLook(look),
          w: QcfPage.unitWidth(w, page, fs),
          look: look,
        ));
      }
      if (hasSign) {
        units.add((
          glyphs: sign,
          style: signStyle,
          w: QcfPage.unitWidth(sign, page, fs),
          look: null,
        ));
      }
      if (units.isNotEmpty) groups.add((ayah: ayah, units: units));
    }
    final count = groups.fold<int>(0, (n, g) => n + g.units.length);
    final inked = groups.fold<double>(
        0, (n, g) => n + g.units.fold<double>(0, (m, u) => m + u.w));
    // A justified line shares its spare width out between all its units; a
    // centred line keeps a natural gap.
    final gap = justify && count > 1
        ? ((maxW - inked) / (count - 1)).clamp(0.0, double.infinity)
        : fs * QcfPage.centredGapEm;
    final bandH = boxH ?? fs * 1.6;

    Widget group(({Ayah ayah, List<_QcfUnit> units}) g) {
      final ayah = g.ayah;
      final highlight = highlightMap['${ayah.surahNumber}_${ayah.ayahNumber}'];
      final tint = highlight != null && highlight.color != Colors.transparent
          ? highlight.color
          : null;
      final width = g.units.fold<double>(0, (n, u) => n + u.w) +
          gap * (g.units.length - 1);
      return GestureDetector(
        onLongPressStart: (d) =>
            widget.onLongPress?.call(ayah.surahNumber, ayah.ayahNumber, d),
        child: SizedBox(
          width: width,
          height: bandH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // One band per verse piece across its words and their gaps,
              // nearly the whole line slot (never cut to the letters).
              if (tint != null)
                Positioned(
                  left: -3,
                  right: -3,
                  top: bandH * 0.05,
                  bottom: bandH * 0.05,
                  child: DecoratedBox(
                      decoration: QcfUnitStyles.glass(tint, bandH,
                          dark: widget.isDark)),
                ),
              Positioned.fill(
                child: OverflowBox(
                  minWidth: width,
                  maxWidth: width,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Row(
                    textDirection: TextDirection.rtl,
                    mainAxisSize: MainAxisSize.max,
                    children: [
                      for (var i = 0; i < g.units.length; i++) ...[
                        if (i > 0) SizedBox(width: gap),
                        SizedBox(
                          width: g.units[i].w,
                          child: styles.unit(g.units[i].glyphs,
                              g.units[i].style, g.units[i].look),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Owner 2026-12-03 (the reference reel): a small glass magnifier passes
    // over the word being recited. Its place on the line: the units run
    // right to left from the line's right edge (justified) or from the
    // centred block's.
    double? lensLeft, lensW;
    {
      final total = inked + gap * (count - 1);
      var x = justify ? maxW : maxW - (maxW - total) / 2;
      outer:
      for (final g in groups) {
        for (final u in g.units) {
          if (u.look?.lens == true) {
            lensLeft = x - u.w;
            lensW = u.w;
            break outer;
          }
          x -= u.w + gap;
        }
      }
    }
    // Round 7 (owner: the magnifier «does not fully cover a long word»):
    // the word under it is drawn 1.18× larger, so the glass covers that,
    // and a little more.
    final lensPad = fs * 0.24 + (lensW ?? 0) * 0.1;
    if (lensLeft == null) {
      _lensIn = false;
    } else if (!_lensIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _arriveLens());
    }
    return SizedBox(
      width: maxW,
      height: boxH,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (lensLeft != null)
            // Glides like a bottom-bar bubble (owner 2026-12-04: «smoother
            // movement like the ones used for the WhatsApp bottom nav»):
            // on a new line it slides in from where reading enters the line
            // (its right edge), then follows the words, widening and
            // narrowing to each one.
            // Round 7 (owner 2026-12-04, «it should look like the bubble
            // used in WhatsApp»): the edge ahead runs, the edge behind
            // follows and settles with a little give, so the bubble
            // stretches toward the next word and closes on it.
            _StretchLens(
              left: _lensIn
                  ? lensLeft - lensPad
                  : maxW - lensW! - lensPad,
              width: lensW! + lensPad * 2,
              top: bandH * 0.04,
              bottom: bandH * 0.04,
              decoration: QcfUnitStyles.lens(bandH, dark: widget.isDark),
            ),
          Positioned.fill(
            child: OverflowBox(
              minWidth: maxW,
              maxWidth: maxW,
              minHeight: 0,
              maxHeight: double.infinity,
              child: Row(
                textDirection: TextDirection.rtl,
                mainAxisAlignment: justify
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.max,
                children: [
                  for (var i = 0; i < groups.length; i++) ...[
                    if (i > 0) SizedBox(width: gap),
                    group(groups[i]),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One unit of a QCF line: a word (its glyph and the pause marks on it) or a
/// verse sign, with its width and, while reciting, its look.
typedef _QcfUnit = ({String glyphs, TextStyle style, double w, QcfWordLook? look});


/// The magnifier's bubble: its two edges move on their own clocks. Reading
/// runs right to left, so the left edge leads (fast) and the right edge
/// trails (slower, with a slight overshoot): it stretches toward the next
/// word and closes on it, like a bottom-bar bubble.
class _StretchLens extends StatelessWidget {
  const _StretchLens({
    required this.left,
    required this.width,
    required this.top,
    required this.bottom,
    required this.decoration,
  });

  final double left, width, top, bottom;
  final Decoration decoration;

  static const _settle = Cubic(0.34, 1.26, 0.64, 1);

  @override
  Widget build(BuildContext context) {
    final right = left + width;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: left),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, l, _) => TweenAnimationBuilder<double>(
        tween: Tween<double>(end: right),
        duration: const Duration(milliseconds: 420),
        curve: _settle,
        builder: (context, r, _) {
          // Never thinner than most of the word it is on.
          final w = (r - l).clamp(width * 0.7, double.infinity);
          return Positioned(
            left: l,
            width: w,
            top: top,
            bottom: bottom,
            child: DecoratedBox(decoration: decoration),
          );
        },
      ),
    );
  }
}

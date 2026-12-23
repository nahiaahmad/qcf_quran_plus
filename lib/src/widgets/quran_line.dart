import 'dart:ui' as ui;
import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart' show listEquals;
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
    this.useIndoPak = false,
    this.ipFontSize,
    this.inkColor,
    this.markerColor,
    this.dkFontSize,
    this.qcfFontSize,
    this.paperColor,
    this.wordLook,
    this.wordLookListenable,
    this.onWrongWordLongPress,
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

  /// Draw the line in the Indo-Pak script ([IpQuran], ShiaNur b32): the
  /// QPC Nastaleeq words of the same verse pieces, word by word like the
  /// QCF page, in one ink (no tajwīd colours), the verse number as the font
  /// draws it in [markerColor].
  final bool useIndoPak;

  /// Indo-Pak only: the page's one letter size ([IpQuran.pageFontSize]).
  final double? ipFontSize;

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

  /// QCF true size only: a long press on a word drawn wrong (red). Null: the
  /// whole verse piece answers [onLongPress], as before.
  final QcfWrongWordLongPressFn? onWrongWordLongPress;

  @override
  State<QuranLine> createState() => _QuranLineState();
}

class _QuranLineState extends State<QuranLine> {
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
      _wordCounts = null;
      _built = null;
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
    if (widget.useIndoPak) {
      final looks = widget.wordLookListenable;
      if (looks != null) {
        return ListenableBuilder(
          listenable: looks,
          builder: (context, _) => LayoutBuilder(
              builder: (context, box) => _buildIndoPakOnce(context, box)),
        );
      }
      return LayoutBuilder(
          builder: (context, box) => _buildIndoPakOnce(context, box));
    }
    if (widget.useDigitalKhatt) return _buildDigitalKhatt(context);
    if (widget.qcfFontSize != null) {
      final looks = widget.wordLookListenable;
      final night = widget.isDark && widget.isTajweed;
      if (night) QcfFontLoader.wantNightFont(widget.line.ayahs.first.page);
      if (looks != null || night) {
        return ListenableBuilder(
          listenable: night
              ? Listenable.merge([looks, QcfFontLoader.lateNightFonts])
              : looks!,
          builder: (context, _) => LayoutBuilder(
              builder: (context, box) => _buildQcf(context, box)),
        );
      }
      return LayoutBuilder(builder: (context, box) => _buildQcf(context, box));
    }
    return _buildQcf(context, null);
  }

  // The line as last built, and what it was built from (heat, round 9:
  // while the reader recites, every update rebuilt the page's fifteen
  // lines; a line whose words look the same keeps what it built, so
  // Flutter skips it whole).
  Widget? _built;
  List<Object?>? _builtFrom;
  List<int>? _wordCounts;

  List<Object?> _inputs(BoxConstraints box) {
    final w = widget;
    final page = w.line.ayahs.first.page;
    final lookOf = w.wordLook;
    final counts = _wordCounts ??= [
      for (final ayah in w.line.ayahs)
        () {
          final text = ayah.qcfData.trimRight();
          final sign = getaya_noQCF(ayah.surahNumber, ayah.ayahNumber);
          final body = text.endsWith(sign)
              ? text.substring(0, text.length - sign.length)
              : text;
          return QcfPage.words(body, page).length;
        }(),
    ];
    return [
      box.maxWidth, box.maxHeight, w.line, w.boxFit, w.isTajweed, w.isDark,
      w.inkColor, w.paperColor, w.markerColor, w.ayahNumberFilter,
      w.qcfFontSize, w.ayahStyle, lookOf,
      QcfFontLoader.reciteFontsLoaded(page, w.isDark),
      w.isDark && w.isTajweed && QcfFontLoader.nightFontLoaded(page),
      for (final h in w.bookmarks) ...[h.surah, h.verseNumber, h.color],
      if (lookOf != null)
        for (var i = 0; i < w.line.ayahs.length; i++)
          for (var k = 0, f = QcfWordIndex.firstWord(w.line.ayahs[i]);
              k < counts[i];
              k++)
            lookOf(w.line.ayahs[i].surahNumber, w.line.ayahs[i].ayahNumber,
                f + k),
    ];
  }

  Widget _buildQcfWordsOnce(BuildContext context, BoxConstraints box) {
    final from = _inputs(box);
    final built = _built;
    if (built != null && listEquals(from, _builtFrom)) return built;
    _builtFrom = from;
    // Its own layer: a word growing or filling with colour repaints this
    // line only, not the page.
    return _built = RepaintBoundary(child: _buildQcfWords(context, box));
  }

  Widget _buildQcf(BuildContext context, BoxConstraints? box) {
    final page = widget.line.ayahs.first.page;
    final trueSize = box != null && box.maxWidth.isFinite;
    if (trueSize) return _buildQcfWordsOnce(context, box);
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
      textFilter = QcfPage.invertFilter;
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
                      ..colorFilter = QcfPage.invertFilter,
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
      final onWrong = widget.onWrongWordLongPress;
      final firstWord = QcfWordIndex.firstWord(ayah);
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
              // Keyed: a band coming or going never builds the words anew,
              // so a growing word keeps easing (hand test 3).
              if (tint != null)
                Positioned(
                  key: const ValueKey('band'),
                  left: -3,
                  right: -3,
                  top: bandH * 0.05,
                  bottom: bandH * 0.05,
                  child: DecoratedBox(
                      decoration: QcfUnitStyles.glass(tint, bandH,
                          dark: widget.isDark)),
                ),
              Positioned.fill(
                key: const ValueKey('words'),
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
                        _wrongWordHold(
                          onWrong,
                          g.units[i].look,
                          ayah.surahNumber,
                          ayah.ayahNumber,
                          firstWord + i,
                          SizedBox(
                            width: g.units[i].w,
                            child: styles.unit(g.units[i].glyphs,
                                g.units[i].style, g.units[i].look,
                                reciting: widget.wordLook != null),
                          ),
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

    // The magnifier is one glass over the whole page (QcfLensOverlay, round
    // 8): the word under it reports where it is (QcfLensTarget).
    return SizedBox(
      width: maxW,
      height: boxH,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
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

/// [child], answering a long press of its own when it is a word drawn wrong
/// and [onWrong] is set: that press never reaches the verse piece's
/// [QuranLine.onLongPress] (the inner detector wins the gesture).
Widget _wrongWordHold(QcfWrongWordLongPressFn? onWrong, QcfWordLook? look,
    int surah, int ayah, int word, Widget child) {
  if (onWrong == null || look?.state != QcfReciteState.wrong) return child;
  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onLongPressStart: (d) => onWrong(surah, ayah, word, d),
    child: child,
  );
}


/// The Indo-Pak line (ShiaNur b32, owner 2026-12-22): the same verse pieces
/// as the page's print lines, in the QPC Nastaleeq words ([IpQuran]), each
/// word one unit as on the QCF page, so a recitation colours them word by
/// word, the glass and the red-word hold work alike, and a justified line
/// shares its spare width between the units, never inside a word.
extension _IndoPakLine on _QuranLineState {
  Widget _buildIndoPakOnce(BuildContext context, BoxConstraints box) {
    final w = widget;
    final lookOf = w.wordLook;
    final from = <Object?>[
      'ip', box.maxWidth, box.maxHeight, w.line, w.boxFit, w.isDark,
      w.inkColor, w.paperColor, w.markerColor, w.ipFontSize, lookOf,
      w.onWrongWordLongPress,
      for (final h in w.bookmarks) ...[h.surah, h.verseNumber, h.color],
      if (lookOf != null)
        for (final a in w.line.ayahs)
          () {
            final p = IpQuran.piece(a.id - 1, a.linePart);
            return [
              for (var k = 0; k < p.words.length; k++)
                IpQuran.wordLook(
                    lookOf, a.surahNumber, a.ayahNumber, p.firstWord + k),
            ];
          }(),
    ];
    final built = _built;
    if (built != null && _sameInputs(from, _builtFrom)) return built;
    _builtFrom = from;
    return _built = RepaintBoundary(child: _buildIndoPak(context, box));
  }

  static bool _sameInputs(List<Object?> a, List<Object?>? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x is List && y is List) {
        if (!listEquals(x, y)) return false;
      } else if (x != y) {
        return false;
      }
    }
    return true;
  }

  Widget _buildIndoPak(BuildContext context, BoxConstraints box) {
    final maxW = box.maxWidth.isFinite
        ? box.maxWidth
        : MediaQuery.of(context).size.width;
    final boxH = box.maxHeight.isFinite ? box.maxHeight : null;
    final fs = widget.ipFontSize ??
        (boxH != null ? boxH / IpQuran.pageLineHeightEm : 24.0);
    final justify =
        widget.boxFit == BoxFit.fill && QcfPage.isJustified(widget.line);
    final styles = QcfUnitStyles.indoPak(
      fontSize: fs,
      dark: widget.isDark,
      ink: widget.inkColor,
      paper: widget.paperColor,
      marker: widget.markerColor,
    );
    final highlightMap = {
      for (var h in widget.bookmarks) '${h.surah}_${h.verseNumber}': h,
    };

    // The line's units in reading order, grouped by verse piece.
    // [at]: each word's QCF unit, the index the recitation's looks and the
    // red-word hold use ([IpQuran.unitsOfWord]); -1 for the verse sign.
    final groups = <({Ayah ayah, List<_QcfUnit> units, List<int> at})>[];
    for (final ayah in widget.line.ayahs) {
      final p = IpQuran.piece(ayah.id - 1, ayah.linePart);
      final lookOf = widget.wordLook;
      final units = <_QcfUnit>[];
      final at = <int>[];
      for (var k = 0; k < p.words.length; k++) {
        final word = p.firstWord + k;
        final look = IpQuran.wordLook(
            lookOf, ayah.surahNumber, ayah.ayahNumber, word);
        at.add(IpQuran.unitOfWord(ayah.surahNumber, ayah.ayahNumber, word));
        units.add((
          glyphs: p.words[k],
          style: styles.forLook(look),
          w: styles.widthOf(p.words[k]),
          look: look,
        ));
      }
      if (p.sign != null) {
        units.add((
          glyphs: p.sign!,
          style: styles.sign,
          w: styles.widthOf(p.sign!),
          look: null,
        ));
        at.add(-1);
      }
      if (units.isNotEmpty) {
        groups.add((ayah: ayah, units: units, at: at));
      }
    }
    final count = groups.fold<int>(0, (n, g) => n + g.units.length);
    final inked = groups.fold<double>(
        0, (n, g) => n + g.units.fold<double>(0, (m, u) => m + u.w));
    final gap = justify && count > 1
        ? ((maxW - inked) / (count - 1)).clamp(0.0, double.infinity)
        : fs * IpQuran.centredGapEm;
    final bandH = boxH ?? fs * IpQuran.pageLineHeightEm;

    Widget group(({Ayah ayah, List<_QcfUnit> units, List<int> at}) g) {
      final ayah = g.ayah;
      final highlight = highlightMap['${ayah.surahNumber}_${ayah.ayahNumber}'];
      final tint = highlight != null && highlight.color != Colors.transparent
          ? highlight.color
          : null;
      final width = g.units.fold<double>(0, (n, u) => n + u.w) +
          gap * (g.units.length - 1);
      final onWrong = widget.onWrongWordLongPress;
      return GestureDetector(
        onLongPressStart: (d) =>
            widget.onLongPress?.call(ayah.surahNumber, ayah.ayahNumber, d),
        child: SizedBox(
          width: width,
          height: bandH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (tint != null)
                Positioned(
                  key: const ValueKey('band'),
                  left: -3,
                  right: -3,
                  top: bandH * 0.05,
                  bottom: bandH * 0.05,
                  child: DecoratedBox(
                      decoration: QcfUnitStyles.glass(tint, bandH,
                          dark: widget.isDark)),
                ),
              Positioned.fill(
                key: const ValueKey('words'),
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
                        _wrongWordHold(
                          onWrong,
                          g.units[i].look,
                          ayah.surahNumber,
                          ayah.ayahNumber,
                          g.at[i],
                          SizedBox(
                            width: g.units[i].w,
                            child: styles.unit(g.units[i].glyphs,
                                g.units[i].style, g.units[i].look,
                                reciting: widget.wordLook != null),
                          ),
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

    return SizedBox(
      width: maxW,
      height: boxH,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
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


import 'package:flutter/widgets.dart';

import 'font_loader_service.dart';
import 'ip_quran.dart';
import 'qcf_page.dart';
import 'qcf_recite.dart';
import '../widgets/qcf_lens.dart';
import 'quran_text_styles.dart';

/// How the QCF page draws its words and verse signs at one true size, shared
/// by the page lines ([QuranLine]) and the focus view's reflowed verses
/// ([QcfReflowVerse]) so both look exactly alike: tajwīd colours or one
/// ink, night inversion, the reader's verse-sign colours, and each word's
/// recitation look.
class QcfUnitStyles {
  factory QcfUnitStyles({
    required int page,
    required double fontSize,
    required bool tajweed,
    required bool dark,
    Color? ink,
    Color? paper,
    ColorFilter? signFilter,
  }) {
    // Plain page: the font copy without King Fahd's pause frames.
    final base = QuranTextStyles.qcfStyle(fontSize: fontSize, pageNumber: page)
        .copyWith(fontFamily: tajweed ? null : QcfFontLoader.plainFamily(page));
    final i = ink ?? (dark ? const Color(0xFFF2EEE6) : const Color(0xFF191718));
    final p =
        paper ?? (dark ? const Color(0xFF121212) : const Color(0xFFFFFFFF));
    TextStyle painted(ColorFilter? f) =>
        f == null ? base : base.copyWith(foreground: Paint()..colorFilter = f);
    // The dark tajwīd page draws from its own palette copy of the font; until
    // that is registered, the font's colours with light and dark exchanged.
    final night = tajweed && dark && QcfFontLoader.nightFontLoaded(page);
    final ColorFilter? textFilter = tajweed
        ? (dark && !night ? QcfPage.invertFilter : null)
        : QcfPage.inkPaperFilter(i, p);
    final ColorFilter? sign =
        signFilter ?? (dark ? QcfPage.invertFilter : null);
    return QcfUnitStyles._(page, fontSize, tajweed, dark, i, p, base,
        night
            ? base.copyWith(fontFamily: QcfFontLoader.nightFamily(page))
            : painted(textFilter),
        painted(sign));
  }

  QcfUnitStyles._(this.page, this.fontSize, this.tajweed, this.dark, this.ink,
      this.paper, this.base, this.word, this.sign, {this.indoPak = false});

  /// The Indo-Pak Muṣḥaf's words and verse numbers ([IpQuran], ShiaNur b32):
  /// one ink, the verse number in [marker], and each recitation look as a
  /// colour of the same text (the font has no palette copies). Tajwīd
  /// colours exist only for the Madinah text.
  factory QcfUnitStyles.indoPak({
    required double fontSize,
    required bool dark,
    Color? ink,
    Color? paper,
    Color? marker,
  }) {
    final i = ink ?? (dark ? const Color(0xFFF2EEE6) : const Color(0xFF191718));
    final p =
        paper ?? (dark ? const Color(0xFF121212) : const Color(0xFFFFFFFF));
    final base = IpQuran.style(fontSize: fontSize);
    return QcfUnitStyles._(0, fontSize, false, dark, i, p, base,
        base.copyWith(color: i), base.copyWith(color: marker ?? i),
        indoPak: true);
  }

  /// Whether these are the Indo-Pak Muṣḥaf's styles ([QcfUnitStyles.indoPak]).
  final bool indoPak;

  /// Width of one unit (a word with its marks, or a verse sign) as these
  /// styles draw it.
  double widthOf(String glyphs) => indoPak
      ? IpQuran.unitWidth(glyphs, fontSize)
      : QcfPage.unitWidth(glyphs, page, fontSize);

  final int page;
  final double fontSize;
  final bool tajweed;
  final bool dark;
  final Color ink;
  final Color paper;

  /// The page font at [fontSize], no colour set.
  final TextStyle base;

  /// A word as the page draws it.
  final TextStyle word;

  /// A verse sign as the page draws it.
  final TextStyle sign;

  /// A word's style for its recitation [look] (null: the page's own): the
  /// look's palette copy of the page font, or, until that copy is
  /// registered, the plain font in one colour.
  TextStyle forLook(QcfWordLook? look) {
    if (look == null || look.state == QcfReciteState.current) return word;
    if (indoPak) {
      // Entry 0 of the palette is the page's ink: the colour of a plain
      // word in that look.
      final c = QcfRecitePalette.colour(
              look.state, false, dark, 0, const Color(0xFF000000)) ??
          ink;
      return base.copyWith(color: c);
    }
    if (QcfFontLoader.reciteFontsLoaded(page, dark)) {
      return base.copyWith(
          fontFamily:
              QcfFontLoader.reciteFamily(page, look.state, tajweed, dark));
    }
    final c = QcfRecitePalette.colour(
            look.state, false, dark, 0, const Color(0xFF000000)) ??
        ink;
    return base.copyWith(
      fontFamily: QcfFontLoader.plainFamily(page),
      foreground: Paint()..colorFilter = QcfPage.inkPaperFilter(c, paper),
    );
  }

  /// One unit's glyphs; a recited word may be magnified or underlined.
  /// [reciting]: the page shows a recitation, so a word with no look of its
  /// own (the page's ink) keeps the same shape as the others.
  Widget unit(String glyphs, TextStyle style, QcfWordLook? look,
      {bool reciting = false}) {
    Widget t = Text(
      glyphs,
      style: style,
      textDirection: TextDirection.rtl,
      softWrap: false,
      maxLines: 1,
      overflow: TextOverflow.visible,
    );
    if (look == null) {
      if (!reciting) return t;
      // Hand test 3 (owner 2026-12-07: «growing differently in Khatma»):
      // every word of a recited page is the same shape, so the word that
      // grows or shrinks keeps its animation instead of being built anew.
      return AnimatedScale(
        scale: 1.0,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeInOutCubic,
        child: t,
      );
    }
    // Round 8 (owner 2026-12-04: «color the word not all at the same time
    // but from the first letter to the last, like a color takeover»): a
    // word that turns read / red fills with its colour from its first
    // letter (the right) to its last, over the colour it had.
    if (look.state == QcfReciteState.read ||
        look.state == QcfReciteState.wrong ||
        look.state == QcfReciteState.skipped) {
      t = _ColourSweep(
        before: Text(
          glyphs,
          style: forLook(const QcfWordLook(QcfReciteState.pending)),
          textDirection: TextDirection.rtl,
          softWrap: false,
          maxLines: 1,
          overflow: TextOverflow.visible,
        ),
        after: t,
      );
    }
    final line = QcfRecitePalette.underline(look.state, tajweed);
    if (line != null) {
      t = Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          t,
          Positioned(
            left: 0,
            right: 0,
            bottom: -fontSize * 0.02,
            child: Container(height: fontSize * 0.07, color: line),
          ),
        ],
      );
    }
    // Who the word is for the glass and for a zoomed reader sits inside the
    // growing, so the growing itself is never built anew (hand test 3).
    if (look.lens) {
      t = QcfLensTarget(dark: dark, fontSize: fontSize, child: t);
    }
    if (look.state == QcfReciteState.current) {
      // Where the word you are on is, for a zoomed reader (round 11).
      t = QcfCurrentTarget(child: t);
    }
    // The word under the glass grows (owner 2026-12-04: «focus on
    // magnifying»), easing in and out rather than jumping.
    // Round 8 (owner: «can the zoom in and zoom out be smoother and
    // seamless?»): a longer, symmetric ease.
    t = AnimatedScale(
      scale: look.magnify ? look.scale : 1.0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeInOutCubic,
      child: t,
    );
    if (look.state == QcfReciteState.hidden) {
      // From memory: the word is not drawn; a soft cloud the size of the
      // word keeps the page's shape. A shadow, not an image filter, so it
      // looks the same on every phone (owner 2026-12-04: on the iPhone the
      // blurred words still read clearly).
      // Soft grey clouds the size of each word (Nahia 2026-12-04, m4),
      // sized to the line the word sits in, so they read the same on the
      // Muṣḥaf page and in the verse cards.
      final hidden = t;
      t = LayoutBuilder(builder: (context, box) {
        final h = box.maxHeight.isFinite ? box.maxHeight : fontSize * 1.6;
        return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: fontSize * 0.16, vertical: h * 0.30),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(fontSize),
                      color: ink.withValues(alpha: dark ? 0.10 : 0.07),
                      boxShadow: [
                        BoxShadow(
                          color: ink.withValues(alpha: dark ? 0.20 : 0.14),
                          blurRadius: fontSize * 0.45,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Opacity(opacity: 0, child: hidden),
            ]);
      });
    }
    return t;
  }

  /// The small glass magnifier over the word being recited (owner
  /// 2026-12-03, the reference reel): clear glass, a bright rim and a soft
  /// lift; the word inside is drawn a little larger.
  static BoxDecoration lens(double h, {required bool dark, bool over = false}) =>
      BoxDecoration(
        borderRadius: BorderRadius.circular(h),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          // Clear glass, not a light (owner 2026-12-04: «less bright and
          // focus on magnifying»). Over the word (the page-wide magnifier,
          // round 8) it is clearer still, so the word reads through it.
          colors: over
              ? (dark
                  ? const [Color(0x14FFFFFF), Color(0x05FFFFFF)]
                  : const [Color(0x2EFFFFFF), Color(0x0DFFFFFF)])
              : (dark
                  ? const [Color(0x1FFFFFFF), Color(0x0AFFFFFF)]
                  : const [Color(0x59FFFFFF), Color(0x26FFFFFF)]),
        ),
        border: Border.all(
            color: dark ? const Color(0x47FFFFFF) : const Color(0xB3FFFFFF),
            width: 1.2),
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x66000000) : const Color(0x2E3E2723),
            blurRadius: h * 0.22,
            offset: Offset(0, h * 0.06),
          ),
        ],
      );

  /// Owner 2026-12-02: the verse being recited sits under glass tinted with
  /// the reader's chosen colour (start, recitation, end). Drawn, not
  /// blurred: a frosted gradient, a light edge and a soft shadow, so it
  /// costs nothing on the weakest phone.
  static BoxDecoration glass(Color tint, double h, {required bool dark}) {
    // A shade darker than first built (owner 2026-12-03: «the glass color
    // needs a shade darker»): more of the tint, less white over it.
    final lift = dark ? const Color(0x26FFFFFF) : const Color(0x80FFFFFF);
    final low = dark ? const Color(0x0FFFFFFF) : const Color(0x40FFFFFF);
    return BoxDecoration(
      borderRadius: BorderRadius.circular(h * 0.24),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.alphaBlend(tint.withValues(alpha: 0.32), lift),
          Color.alphaBlend(tint.withValues(alpha: 0.46), low),
        ],
      ),
      border: Border.all(
          color: dark ? const Color(0x40FFFFFF) : const Color(0xCCFFFFFF),
          width: 1),
      boxShadow: [
        BoxShadow(
          color: (dark ? const Color(0xFF000000) : tint)
              .withValues(alpha: dark ? 0.35 : 0.18),
          blurRadius: h * 0.18,
          offset: Offset(0, h * 0.05),
        ),
      ],
    );
  }
}


/// The new colour flows across the word from its first letter (the right,
/// in Arabic) to its last, once, when the word takes it.
class _ColourSweep extends StatefulWidget {
  const _ColourSweep({required this.before, required this.after});
  final Widget before;
  final Widget after;

  @override
  State<_ColourSweep> createState() => _ColourSweepState();
}

class _ColourSweepState extends State<_ColourSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeInOutCubic.transform(_c.value);
          if (t >= 1) return widget.after;
          return Stack(
            alignment: Alignment.centerRight,
            clipBehavior: Clip.none,
            children: [
              widget.before,
              ClipRect(
                child: Align(
                  alignment: Alignment.centerRight,
                  widthFactor: t,
                  child: widget.after,
                ),
              ),
            ],
          );
        },
      );
}

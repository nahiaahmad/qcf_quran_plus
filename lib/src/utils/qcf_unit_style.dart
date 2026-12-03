import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import 'font_loader_service.dart';
import 'qcf_page.dart';
import 'qcf_recite.dart';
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
    final ColorFilter? textFilter = tajweed
        ? (dark ? QcfPage.invertFilter : null)
        : QcfPage.inkPaperFilter(i, p);
    final ColorFilter? sign =
        signFilter ?? (dark ? QcfPage.invertFilter : null);
    return QcfUnitStyles._(page, fontSize, tajweed, dark, i, p, base,
        painted(textFilter), painted(sign));
  }

  QcfUnitStyles._(this.page, this.fontSize, this.tajweed, this.dark, this.ink,
      this.paper, this.base, this.word, this.sign);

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
  Widget unit(String glyphs, TextStyle style, QcfWordLook? look) {
    Widget t = Text(
      glyphs,
      style: style,
      textDirection: TextDirection.rtl,
      softWrap: false,
      maxLines: 1,
      overflow: TextOverflow.visible,
    );
    if (look == null) return t;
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
    // «slightly grows the word recited» (owner 2026-12-03).
    if (look.magnify) t = Transform.scale(scale: 1.08, child: t);
    if (look.state == QcfReciteState.hidden) {
      // From memory: the word is there, but blurred past reading.
      t = ImageFiltered(
        imageFilter: ImageFilter.blur(
            sigmaX: fontSize * 0.16, sigmaY: fontSize * 0.16),
        child: t,
      );
    }
    return t;
  }

  /// The small glass magnifier over the word being recited (owner
  /// 2026-12-03, the reference reel): clear glass, a bright rim and a soft
  /// lift; the word inside is drawn a little larger.
  static BoxDecoration lens(double h, {required bool dark}) => BoxDecoration(
        borderRadius: BorderRadius.circular(h),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0x33FFFFFF), Color(0x14FFFFFF)]
              : const [Color(0xE6FFFFFF), Color(0x99FFFFFF)],
        ),
        border: Border.all(
            color: dark ? const Color(0x59FFFFFF) : const Color(0xFFFFFFFF),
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

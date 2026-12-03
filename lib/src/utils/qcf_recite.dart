import 'dart:ui' show Color;

import '../models/ayah.dart';
import 'font_loader_service.dart';
import 'qcf_layout.dart';
import 'qcf_page.dart';

/// How a word was recited (owner 2026-12-02, voice-follow recitation).
enum QcfReciteState {
  /// Not reached yet: faint.
  pending,

  /// The word the reader is on: the page's own ink, magnified.
  current,

  /// Read right: emerald.
  read,

  /// Misread: red (and underlined on the tajwīd page).
  wrong,

  /// Left out when the reader jumped ahead: a lighter red.
  skipped,

  /// Ḥifẓ, from memory (owner 2026-12-03): a word still to be said is
  /// blurred and shows only once said.
  hidden,
}

/// One word's look while reciting.
class QcfWordLook {
  const QcfWordLook(this.state,
      {this.magnify = false, this.lens = false, this.scale = 1.18});

  final QcfReciteState state;

  /// Draw the word a little larger (the word under the glass the reader is
  /// on, owner 2026-12-02: «slightly magnifying the word»).
  final bool magnify;

  /// The small glass magnifier over the word (owner 2026-12-03; a reader
  /// may turn it off in Quran Settings).
  final bool lens;

  /// How much a magnified word grows: 1.18 under the glass; a little more
  /// with no glass («Glow», round 8: «the word grows smoothly»).
  final double scale;

  @override
  bool operator ==(Object other) =>
      other is QcfWordLook &&
      other.state == state &&
      other.magnify == magnify &&
      other.lens == lens &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(state, magnify, lens, scale);
}

/// The look of word [word] (its index among the verse's glyph units, verse
/// sign left out) of verse [surah]:[ayah], or null for the page's own look.
typedef QcfWordLookFn = QcfWordLook? Function(int surah, int ayah, int word);

/// The recitation colours, as the owner approved them in mockup v3 (app
/// colours: ink #191718, emerald #4E8882, error #EF5350, gold #B8860B,
/// info #42A5F5; night: ink #F2EEE6, Cool Breeze #95CCC6, sand gold).
class QcfRecitePalette {
  QcfRecitePalette._();

  static const _inkLight = Color(0xFF191718);
  static const _inkDark = Color(0xFFF2EEE6);
  // Stronger after recitation (owner 2026-12-04: «colors of text after
  // recitation need to be stronger, whether the teal or the red»), from the
  // app's palette: dark teal / frost teal, blood red / the Quran error red.
  static const _emerald = Color(0xFF00897B);
  static const _emeraldNight = Color(0xFF80CBC4);
  static const _red = Color(0xFFD32F2F);
  // Round 7 (owner: «Red is not reading well» on the dark cards): the
  // app's bright alert red.
  static const _redNight = Color(0xFFFF6B6B);
  static const _gold = Color(0xFFB8860B);
  static const _goldNight = Color(0xFFD4A574);
  static const _madd2 = Color(0xFF00695C); // the emerald, deeper
  static const _maddNight = Color(0xFFB9CECE); // Frost Dew

  /// The words ahead: soft grey. Stronger in round 7 (owner 2026-12-04,
  /// «the text color should be stronger there»): ink at about 72%.
  static const double _pendingAlpha = 0.72;
  static const _markGrey = Color(0xFF3F4343);
  static const _clear = Color(0x00000000);

  // The QCF4 tajwīd palette (see the tajwīd key): 0 and 13 black ink,
  // 1/2/15 grey (silent, idghām), 3/4/5/9 madd, 6 ghunna, 14 King Fahd's
  // pause frames (shown with the tajwīd colours only), 10–12 the verse
  // marker's own colours.
  static bool _black(int e) => e == 0 || e == 13;
  static bool _grey(int e) => e == 1 || e == 2 || e == 15;
  static bool _madd(int e) => e == 3 || e == 4 || e == 5 || e == 9;
  static bool _marker(int e) => e == 10 || e == 11 || e == 12;
  static const int _frames = 14;

  /// The colour of palette entry [e] (font colour [native]) for a word in
  /// [state]; null keeps the font's own.
  static Color? colour(
      QcfReciteState state, bool tajweed, bool dark, int e, Color native) {
    final ink = dark ? _inkDark : _inkLight;
    final emerald = dark ? _emeraldNight : _emerald;
    if (_marker(e)) {
      if (e == 12) return _clear;
      return state == QcfReciteState.pending
          ? (dark ? _inkDark : _markGrey).withValues(alpha: _pendingAlpha)
          : (dark ? _inkDark : _markGrey);
    }
    if (e == _frames && !tajweed) return _clear;
    switch (state) {
      case QcfReciteState.current:
        return null;
      // Owner 2026-12-03, from the reference recording: the words ahead
      // turn a soft grey (not faded away), the word being read is black and
      // a little larger, the words read take one colour, teal, with gold
      // on the ghunna letters and a deeper teal on the madd.
      case QcfReciteState.pending:
      case QcfReciteState.hidden:
        if (!tajweed || _black(e) || e == _frames) {
          return ink.withValues(alpha: _pendingAlpha);
        }
        return native.withValues(alpha: native.a * _pendingAlpha);
      case QcfReciteState.read:
        if (tajweed) return _black(e) || e == _frames ? emerald : null;
        if (e == 6) return dark ? _goldNight : _gold;
        if (_madd(e)) return dark ? _maddNight : _madd2;
        if (_grey(e)) return emerald.withValues(alpha: 0.75);
        return emerald;
      case QcfReciteState.wrong:
        return dark ? _redNight : _red;
      case QcfReciteState.skipped:
        return (dark ? _redNight : _red).withValues(alpha: 0.85);
    }
  }

  /// The underline under a slip on the tajwīd page (so a slip never blends
  /// with tajwīd red), or null.
  static Color? underline(QcfReciteState state, bool tajweed) {
    if (!tajweed) return null;
    if (state == QcfReciteState.wrong) return _red;
    if (state == QcfReciteState.skipped) return _red.withValues(alpha: 0.85);
    return null;
  }
}

/// Where a verse piece's words start among its verse's words.
class QcfWordIndex {
  QcfWordIndex._();

  static final Map<String, int> _offset = {};

  /// Index, among the words (glyph units, verse sign left out) of its verse,
  /// of the first word of the line piece [piece].
  static int firstWord(Ayah piece) {
    if (piece.linePart == 0) return 0;
    final key = '${piece.page}|${piece.surahNumber}|${piece.ayahNumber}|'
        '${piece.linePart}';
    final hit = _offset[key];
    if (hit != null) return hit;
    final verse = QcfLayout.verseGlyphs(piece.surahNumber, piece.ayahNumber);
    final body = piece.qcfData.replaceAll(RegExp(r'[ \n]'), '');
    var v = 0;
    if (verse != null && body.isNotEmpty) {
      final at = verse.glyphs.indexOf(body);
      if (at > 0) {
        v = QcfPage.words(verse.glyphs.substring(0, at), verse.page).length;
      }
    }
    // Only a count made in the page's own font is kept.
    if (QcfFontLoader.isFontLoaded(piece.page)) _offset[key] = v;
    return v;
  }

  /// The words of verse [surah]:[ayah] (glyph units, verse sign left out).
  static List<String> verseWords(int surah, int ayah) {
    final verse = QcfLayout.verseGlyphs(surah, ayah);
    if (verse == null) return const [];
    final all = QcfPage.words(verse.glyphs, verse.page);
    return all.isEmpty ? all : all.sublist(0, all.length - 1);
  }
}

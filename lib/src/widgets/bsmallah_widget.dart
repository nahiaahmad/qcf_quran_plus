import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import '../utils/dk_quran.dart';
import '../utils/ip_quran.dart';
import '../utils/quran_text_styles.dart';

/// A widget that renders the Basmallah (Bismillah) with specific calligraphic styles.
class BasmallahWidget extends StatelessWidget {
  const BasmallahWidget(
    this.surahNumber, {
    super.key,
    this.useDigitalKhatt = false,
    this.useIndoPak = false,
    this.isTajweed = false,
    this.inkColor,
    this.fontSize,
    this.stretched = false,
  });

  /// The index of the Surah used to determine the correct Basmallah glyph.
  final int surahNumber;

  /// Draw the basmala in DigitalKhatt (the text of 1:1 without its number).
  final bool useDigitalKhatt;

  /// Draw the basmala in the Indo-Pak script (the words of 1:1 without its
  /// number, [IpQuran]); wins over [useDigitalKhatt].
  final bool useIndoPak;
  final bool isTajweed;
  final Color? inkColor;

  /// DigitalKhatt only: letter size (21 by default); a Mushaf page passes
  /// its own page size so the basmala matches the text.
  final double? fontSize;

  /// DigitalKhatt only: the long, stretched basmala of the printed Mushaf
  /// (the font's `basm` form) instead of the plain one.
  final bool stretched;

  @override
  Widget build(BuildContext context) {
    if (useIndoPak) {
      final ink =
          inkColor ??
          Theme.of(context).textTheme.bodyLarge?.color ??
          const Color(0xFF191718);
      final fs = fontSize ?? 21;
      return Center(
        child: Text(
          IpQuran.verseText(1, 1, withNumber: false),
          style: IpQuran.textStyle(fontSize: fs, color: ink),
          textDirection: TextDirection.rtl,
          softWrap: false,
          maxLines: 1,
          overflow: TextOverflow.visible,
        ),
      );
    }
    if (useDigitalKhatt) {
      final ink =
          inkColor ??
          Theme.of(context).textTheme.bodyLarge?.color ??
          const Color(0xFF191718);
      return Center(
        child: Padding(
          padding: const EdgeInsets.only(top: 5.0),
          child: DkText(
            DkQuran.spans(
              index: 0,
              tajweed: isTajweed,
              ink: ink,
              withNumber: false,
            ),
            style: DkQuran.style(fontSize: fontSize ?? 21, height: 1.75)
                .copyWith(
                  fontFeatures:
                      stretched ? const [FontFeature('basm')] : null,
                ),
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 5.0),
        child: Text(
          // Some Surahs (like 97 and 95) require a specific glyph variant
          // depending on the font's character mapping for optimal layout.
          surahNumber == 97 || surahNumber == 95 ? "齃𧻓𥳐龎" : '齃𧻓𥳐𥉉',
          // Utilizing the helper class for consistent Quranic typography
          style: QuranTextStyles.basmallahStyle(
            fontSize: 20,
            color: Theme.of(context).textTheme.bodyLarge?.color,
          ),
        ),
      ),
    );
  }
}

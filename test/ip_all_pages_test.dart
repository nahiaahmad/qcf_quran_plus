// The Indo-Pak Muṣḥaf (build 32): its text keeps the Madinah page's lines,
// and all 604 pages draw without an error on a phone upright and sideways
// and on a small phone.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qcf_quran_plus/qcf_quran_plus.dart';
import 'package:qcf_quran_plus/src/data/dk_data.dart';
import 'package:qcf_quran_plus/src/data/ip_data.dart';

void main() {
  setUpAll(() async {
    final bytes = File(
            'assets/fonts/kfgqpc_nastaleeq/KFGQPCNastaleeq-Regular.ttf')
        .readAsBytesSync();
    final loader = FontLoader('packages/qcf_quran_plus/KFGQPCNastaleeq')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  });

  group('the Indo-Pak text', () {
    test('has every verse, in the same line pieces as the Madinah text', () {
      expect(ipAyahText.length, 6236);
      for (var i = 0; i < 6236; i++) {
        expect('\n'.allMatches(ipAyahText[i]).length,
            '\n'.allMatches(dkAyahText[i]).length,
            reason: 'verse index $i');
      }
    });

    test('ends every verse with its own number', () {
      const digits = '٠١٢٣٤٥٦٧٨٩';
      for (var s = 1; s <= 114; s++) {
        for (var a = 1; a <= getVerseCount(s); a++) {
          final sign = IpQuran.verseSign(s, a);
          expect(sign, isNotNull, reason: '$s:$a');
          final n = [
            for (final c in sign!.split(''))
              if (digits.contains(c)) digits.indexOf(c),
          ].fold(0, (v, d) => v * 10 + d);
          expect(n, a, reason: '$s:$a');
          expect(IpQuran.verseWords(s, a), isNotEmpty, reason: '$s:$a');
        }
      }
    });

    test('keeps a print space inside a word as a space, never a word break',
        () {
      // 59:2 word 19: «مَّا نِعَتُهُمْ», one word position in two pieces.
      final w = IpQuran.verseWords(59, 2)[18];
      expect(w.contains(' '), isTrue);
      expect(w.contains('\u00A0'), isFalse);
    });
  });

  for (final (name, size) in [
    ('a phone upright', const Size(393, 852)),
    ('a small phone', const Size(360, 740)),
    ('a phone sideways', const Size(852, 393)),
  ]) {
    testWidgets('all 604 pages draw on $name', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final pages = QuranPageView(
        pageController: PageController(),
        highlights: const [],
        isDarkMode: false,
      ).pages;
      expect(pages.length, 604);
      for (var p = 1; p <= 604; p++) {
        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: MediaQuery(
                data: MediaQueryData(size: size),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 60, 4, 40),
                    child: QuranSinglePageWidget(
                      page: pages[p - 1],
                      pageIndex: p,
                      highlights: const [],
                      pageController: PageController(),
                      isDark: false,
                      useIndoPak: true,
                      surahHeaderBuilder: (c, s) =>
                          const SizedBox(height: 40),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final error = tester.takeException();
        if (error != null) fail('page $p on $name: $error');
      }
    });
  }
}

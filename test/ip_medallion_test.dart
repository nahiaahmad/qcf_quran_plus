import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qcf_quran_plus/qcf_quran_plus.dart';

// KFGQPC Nastaleeq draws a verse number as one medallion (its 'liga'
// feature). Flutter turns ligatures off whenever letterSpacing is not 0, and
// Material's default text style carries 0.25: inside an app the digits came
// out bare, and «اللّٰهِ» lost its form. IpQuran.style must always set 0.
void main() {
  setUpAll(() async {
    final bytes = File(
            'assets/fonts/kfgqpc_nastaleeq/KFGQPCNastaleeq-Regular.ttf')
        .readAsBytesSync();
    final loader = FontLoader('packages/qcf_quran_plus/KFGQPCNastaleeq')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  });

  Future<double> widthIn(WidgetTester tester, String text, TextStyle style) async {
    const key = ValueKey('t');
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: Center(
          child: Text(text,
              key: key, textDirection: TextDirection.rtl, style: style),
        ),
      ),
    ));
    return tester.getSize(find.byKey(key)).width;
  }

  testWidgets('a verse number is one medallion inside a Material app',
      (tester) async {
    final style = IpQuran.style(fontSize: 100);
    final one = await widthIn(tester, '١', style);
    final three = await widthIn(tester, '٢٨٦', style);
    // One medallion, whatever the digits: the same width for 1 and 286.
    expect(three, closeTo(one, 0.5));
    expect(one, inInclusiveRange(70, 85));
  });

  testWidgets('the running-text style keeps the medallion', (tester) async {
    final page = await widthIn(tester, '٢٨٦', IpQuran.style(fontSize: 100));
    final text =
        await widthIn(tester, '٢٨٦', IpQuran.textStyle(fontSize: 100));
    expect(text, closeTo(page, 0.5));
  });

  testWidgets('letter spacing would break it (the reason for the rule)',
      (tester) async {
    final kept = await widthIn(tester, '٢٨٦', IpQuran.style(fontSize: 100));
    final spaced = await widthIn(tester, '٢٨٦',
        IpQuran.style(fontSize: 100).copyWith(letterSpacing: 0.25));
    expect((spaced - kept).abs(), greaterThan(5));
  });

  test('the style always sets letter and word spacing', () {
    final s = IpQuran.style(fontSize: 20);
    expect(s.letterSpacing, 0);
    expect(s.wordSpacing, 0);
    expect(IpQuran.textStyle(fontSize: 20).letterSpacing, 0);
  });
}

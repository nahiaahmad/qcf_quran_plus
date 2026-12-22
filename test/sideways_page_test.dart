// Sideways Muṣḥaf pages (ShiaNur b32, owner 2026-12-22).
// - A sūra banner and basmala stay on their line after the page is scrolled
//   to its end and back (the list builds that line a second time).
// - Pages 1-2 take the grid of every other sideways page: a slot is a
//   fifteenth of the screen's width, and the page scrolls.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qcf_quran_plus/qcf_quran_plus.dart';
import 'package:qcf_quran_plus/src/services/get_page.dart';
import 'package:qcf_quran_plus/src/widgets/quran_line.dart';

void main() {
  final pages = (GetPage()..getQuran(604)).staticPages;

  Widget host(int pageNumber, Size screen, {double boxHeight = 331}) =>
      MediaQuery(
        data: MediaQueryData(size: screen),
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: boxHeight,
                child: QuranSinglePageWidget(
                  page: pages[pageNumber - 1],
                  pageIndex: pageNumber,
                  highlights: const [],
                  pageController: PageController(),
                  isDark: false,
                  surahHeaderBuilder: (_, s) =>
                      SizedBox(key: ValueKey('banner_$s'), height: 20),
                  basmallahBuilder: (_, s) =>
                      SizedBox(key: ValueKey('basmala_$s'), height: 20),
                ),
              ),
            ),
          ),
        ),
      );

  const sideways = Size(932, 430);
  const upright = Size(430, 932);

  for (final (page, surah) in const [(128, 6), (585, 80), (440, 36)]) {
    testWidgets('sideways p$page: banner and basmala survive scrolling back',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = sideways;
      addTearDown(t.view.reset);
      await t.pumpWidget(host(page, sideways));
      await t.pump();
      expect(find.byKey(ValueKey('banner_$surah')), findsOneWidget);
      final hasBasmala = surah != 9;
      if (hasBasmala) {
        expect(find.byKey(ValueKey('basmala_$surah')), findsOneWidget);
      }
      final pos = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      expect(pos.maxScrollExtent, greaterThan(0), reason: 'sideways scrolls');
      pos.jumpTo(pos.maxScrollExtent);
      await t.pump();
      pos.jumpTo(0);
      await t.pump();
      expect(find.byKey(ValueKey('banner_$surah')), findsOneWidget,
          reason: 'the banner is still there after the end and back');
      if (hasBasmala) {
        expect(find.byKey(ValueKey('basmala_$surah')), findsOneWidget);
      }
    });
  }

  for (final page in const [1, 2]) {
    testWidgets('sideways p$page: same grid as the other pages, and scrolls',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = sideways;
      addTearDown(t.view.reset);
      await t.pumpWidget(host(page, sideways));
      await t.pump();
      final slot = sideways.width / 15;
      final lines = find.byType(QuranLine);
      expect(lines, findsWidgets);
      for (final e in lines.evaluate()) {
        expect((e.renderObject! as RenderBox).size.height,
            moreOrLessEquals(slot, epsilon: 0.01));
      }
      final pos = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      expect(pos.maxScrollExtent, greaterThan(0));
    });

    testWidgets('upright p$page: unchanged, fifteen slots in the box',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = upright;
      addTearDown(t.view.reset);
      await t.pumpWidget(host(page, upright, boxHeight: 700));
      await t.pump();
      for (final e in find.byType(QuranLine).evaluate()) {
        expect((e.renderObject! as RenderBox).size.height,
            moreOrLessEquals(700 / 15, epsilon: 0.01));
      }
      expect(find.byType(Scrollable), findsNothing);
    });
  }
}

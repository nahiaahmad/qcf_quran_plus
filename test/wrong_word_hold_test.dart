// A long press on a red word (owner 2026-12-16, «long press on the red wrong
// word, a bottom sheet will show»): the word reports itself; a long press
// anywhere else on the verse reaches the verse's own detector, as before.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qcf_quran_plus/qcf_quran_plus.dart';

void main() {
  testWidgets('a red word answers its long press; the rest go to the verse',
      (t) async {
    final held = <(int, int, int)>[];
    var verse = 0;
    Widget app(QcfWrongWordLongPressFn? onWrong) => MaterialApp(
          home: Scaffold(
            body: Center(
              child: GestureDetector(
                onLongPress: () => verse++,
                child: QcfReflowVerse(
                  surah: 1,
                  ayah: 2,
                  fontSize: 28,
                  wordLook: (s, a, w) => w == 1
                      ? const QcfWordLook(QcfReciteState.wrong)
                      : const QcfWordLook(QcfReciteState.read),
                  onWrongWordLongPress: onWrong,
                ),
              ),
            ),
          ),
        );
    await t.pumpWidget(app((s, a, w, d) => held.add((s, a, w))));
    final red = find.descendant(
        of: find.byType(QcfReflowVerse),
        matching: find.byType(GestureDetector));
    expect(red, findsOneWidget, reason: 'only the red word holds');
    await t.longPress(red);
    expect(held, [(1, 2, 1)]);
    expect(verse, 0);

    // The rightmost word (word 0 of a right-to-left verse) is not red.
    final box = t.getRect(find.byType(QcfReflowVerse));
    final r = t.getRect(red);
    await t.longPressAt(Offset(box.right - 4, r.center.dy));
    expect(verse, 1);
    expect(held, hasLength(1));

    // Without the callback, nothing changes: the verse answers everywhere.
    await t.pumpWidget(app(null));
    expect(
        find.descendant(
            of: find.byType(QcfReflowVerse),
            matching: find.byType(GestureDetector)),
        findsNothing);
  });
}

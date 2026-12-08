import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../utils/qcf_unit_style.dart';

/// Which word the magnifier is on (owner 2026-12-04, round 8: «it is not
/// accurate and not smooth … it does not fully align with the word»).
///
/// The word itself says where it is: the unit marked `lens` wraps itself in
/// a [QcfLensTarget], which claims the one tracker. A [QcfLensOverlay] above
/// the page (or the verse list) reads that word's real box on screen every
/// frame and springs the glass to it, so it covers the word exactly — as it
/// is drawn, magnified — glides from line to line, and follows a scrolling
/// list.
class QcfLensTracker extends ChangeNotifier {
  QcfLensTracker._();
  static final QcfLensTracker instance = QcfLensTracker._();

  GlobalKey? _key;
  bool _dark = false;
  double _fontSize = 24;

  GlobalKey? get key => _key;
  bool get dark => _dark;
  double get fontSize => _fontSize;

  /// The word under the glass (re)built: the glass looks where it is now
  /// (a new word, or the same word laid out anew: a pinch, a new line).
  void claim(GlobalKey key, {required bool dark, required double fontSize}) {
    _key = key;
    _dark = dark;
    _fontSize = fontSize;
    notifyListeners();
  }

  /// The word may have moved on screen (its list or page scrolled).
  void nudge() {
    if (_key != null) notifyListeners();
  }

  void release(GlobalKey key) {
    if (!identical(_key, key)) return;
    _key = null;
    notifyListeners();
  }
}

/// The word under the magnifier: it tells the tracker where it is.
class QcfLensTarget extends StatefulWidget {
  const QcfLensTarget({
    super.key,
    required this.child,
    required this.dark,
    required this.fontSize,
  });

  final Widget child;
  final bool dark;
  final double fontSize;

  @override
  State<QcfLensTarget> createState() => _QcfLensTargetState();
}

class _QcfLensTargetState extends State<QcfLensTarget> {
  final GlobalKey _key = GlobalKey();
  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The glass rests while the word rests (heat, round 9); a scroll moves
    // the word, so it wakes the glass.
    final p = Scrollable.maybeOf(context)?.position;
    if (!identical(p, _scroll)) {
      _scroll?.removeListener(QcfLensTracker.instance.nudge);
      _scroll = p?..addListener(QcfLensTracker.instance.nudge);
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        QcfLensTracker.instance
            .claim(_key, dark: widget.dark, fontSize: widget.fontSize);
      }
    });
    return KeyedSubtree(key: _key, child: widget.child);
  }

  @override
  void dispose() {
    _scroll?.removeListener(QcfLensTracker.instance.nudge);
    QcfLensTracker.instance.release(_key);
    super.dispose();
  }
}

/// The word you are on, with or without the glass (owner 2026-12-07,
/// hand test 2: «in zoom mode the word needs to fit in»): a reader zoomed
/// into the page reads where it is and keeps it in view.
class QcfCurrentWord extends ChangeNotifier {
  QcfCurrentWord._();
  static final QcfCurrentWord instance = QcfCurrentWord._();

  GlobalKey? _key;
  GlobalKey? get key => _key;

  /// Its box on screen, or null when it is not laid out.
  Rect? get rect {
    final box = _key?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    // As drawn: the word grows inside its own box.
    return MatrixUtils.transformRect(
        box.getTransformTo(null), Offset.zero & box.size);
  }

  void _claim(GlobalKey key) {
    if (identical(_key, key)) return;
    _key = key;
    notifyListeners();
  }

  void _release(GlobalKey key) {
    if (!identical(_key, key)) return;
    _key = null;
  }
}

/// The word you are on: it tells [QcfCurrentWord] where it is.
class QcfCurrentTarget extends StatefulWidget {
  const QcfCurrentTarget({super.key, required this.child});
  final Widget child;

  @override
  State<QcfCurrentTarget> createState() => _QcfCurrentTargetState();
}

class _QcfCurrentTargetState extends State<QcfCurrentTarget> {
  final GlobalKey _key = GlobalKey();

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) QcfCurrentWord.instance._claim(_key);
    });
    return KeyedSubtree(key: _key, child: widget.child);
  }

  @override
  void dispose() {
    QcfCurrentWord.instance._release(_key);
    super.dispose();
  }
}

/// The one magnifier glass, over a page or a verse list. Place it in a
/// [Stack] above the text ([Positioned.fill]); it never takes a touch.
///
/// Each edge rides its own spring: the edge ahead (reading runs right to
/// left) is the quicker, the edge behind follows a little later and
/// settles, so the glass stretches toward the next word and closes on it,
/// like a bottom-bar bubble. It covers the word drawn 1.18× larger.
class QcfLensOverlay extends StatefulWidget {
  const QcfLensOverlay({super.key});

  @override
  State<QcfLensOverlay> createState() => _QcfLensOverlayState();
}

class _Edge {
  double x = double.nan, v = 0;
  void step(double target, double k, double dt) {
    if (x.isNaN) {
      x = target;
      v = 0;
      return;
    }
    // A slightly under-damped spring: a little give as it settles.
    final c = 2 * math.sqrt(k) * 0.82;
    final a = k * (target - x) - c * v;
    v += a * dt;
    x += v * dt;
  }

  bool settled(double target) => (target - x).abs() < 0.3 && v.abs() < 2;
}

class _QcfLensOverlayState extends State<QcfLensOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _l = _Edge(), _r = _Edge(), _t = _Edge(), _b = _Edge();
  Duration _last = Duration.zero;
  double _opacity = 0;
  Rect? _target;
  Rect? _painted;
  double _paintedOpacity = -1;

  @override
  void initState() {
    super.initState();
    QcfLensTracker.instance.addListener(_onTracker);
    _onTracker();
  }

  @override
  void dispose() {
    QcfLensTracker.instance.removeListener(_onTracker);
    _ticker.dispose();
    super.dispose();
  }

  void _onTracker() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  /// Where the glass should be, in this overlay's box, or null.
  Rect? _measure() {
    final tr = QcfLensTracker.instance;
    final ctx = tr.key?.currentContext;
    final me = context.findRenderObject();
    if (ctx == null || me is! RenderBox || !me.hasSize) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    // Its centre as drawn (it grows around it), at its own size.
    final centre = MatrixUtils.transformRect(
            box.getTransformTo(me), Offset.zero & box.size)
        .center;
    final word = Rect.fromCenter(
        center: centre, width: box.size.width, height: box.size.height);
    final fs = tr.fontSize;
    // The word is drawn 1.18× its box, around its centre; the glass covers
    // that and a margin.
    final w = word.width * 1.2 + fs * 0.42;
    final h = fs * 1.5;
    return Rect.fromCenter(center: word.center, width: w, height: h);
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : ((now - _last).inMicroseconds / 1e6).clamp(1 / 240, 1 / 20);
    _last = now;
    final target = _measure();
    if (target != null) {
      final first = _target == null || _l.x.isNaN;
      _target = target;
      if (first) {
        _l.x = _r.x = _t.x = _b.x = double.nan;
      }
      // Reading runs right to left: the left edge leads when moving left.
      final movingLeft = !_l.x.isNaN && target.left < _l.x;
      final lead = 520.0, trail = 260.0;
      _l.step(target.left, movingLeft ? lead : trail, dt);
      _r.step(target.right, movingLeft ? trail : lead, dt);
      _t.step(target.top, lead, dt);
      _b.step(target.bottom, lead, dt);
      _opacity = math.min(1, _opacity + dt / 0.16);
    } else {
      _opacity = math.max(0, _opacity - dt / 0.18);
      if (_opacity == 0) _target = null;
    }
    final t = _target;
    final calm = t == null
        ? _opacity == 0
        : _opacity == 1 &&
            _l.settled(t.left) &&
            _r.settled(t.right) &&
            _t.settled(t.top) &&
            _b.settled(t.bottom);
    // Paint only when the glass moved (no frame-by-frame repaints while it
    // rests on a word: the phone stays cool).
    final shown = t == null
        ? null
        : Rect.fromLTRB(_l.x, _t.x, _r.x, _b.x);
    final moved = shown == null ||
        _painted == null ||
        (shown.left - _painted!.left).abs() > 0.2 ||
        (shown.right - _painted!.right).abs() > 0.2 ||
        (shown.top - _painted!.top).abs() > 0.2 ||
        (shown.bottom - _painted!.bottom).abs() > 0.2 ||
        _opacity != _paintedOpacity;
    if (moved && mounted) {
      setState(() {
        _painted = shown;
        _paintedOpacity = _opacity;
      });
    }
    // Still while the word and the glass rest (heat, round 9: it ticked at
    // the screen's rate for the whole recitation, drawing frames that
    // changed nothing). A new word, a word laid out anew or a scroll wakes
    // it through the tracker.
    if (calm) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final t = _target;
    if (t == null || _l.x.isNaN || _opacity == 0) {
      return const IgnorePointer(child: SizedBox.expand());
    }
    final left = _l.x, right = math.max(_r.x, _l.x + 4);
    final top = _t.x, bottom = math.max(_b.x, _t.x + 4);
    final tr = QcfLensTracker.instance;
    // Its own layer: the gliding glass never repaints the page under it.
    return IgnorePointer(
      child: RepaintBoundary(child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: left,
          top: top,
          width: right - left,
          height: bottom - top,
          child: Opacity(
            opacity: _opacity,
            child: DecoratedBox(
                decoration: QcfUnitStyles.lens(bottom - top,
                    dark: tr.dark, over: true)),
          ),
        ),
      ])),
    );
  }
}

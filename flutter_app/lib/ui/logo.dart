import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';
import 'logo_paths.dart';
import 'theme.dart';

// The customer app's logo. Swap this file and logo_paths.dart together when
// coordination/user-app.md announces the client's new logo.

const _box = Rect.fromLTWH(292, 58, 1632, 636);
const _gapX = 40.0, _r = 134.0, _hub = Offset(1514 + _gapX, 202);
final _letters = [for (var i = 0; i < logoPaths.length; i++) (parseSvgPathData(logoPaths[i])..fillType = PathFillType.evenOdd).shift(Offset(i > 3 ? _gapX : 0, 0))];

/// The dot of the i is a tyre.
final _dot = () {
  final p = Path()..fillType = PathFillType.evenOdd;
  const n = 26, s = math.pi * 2 / n;
  Offset at(double a, double r) => Offset(math.cos(a) * r, math.sin(a) * r);
  for (var i = 0; i < n; i++) {
    final a = i * s, q = at(a, _r);
    i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    for (final e in [at(a + s * .35, _r + .6), at(a + s * .7, _r), at(a + s * .78, _r - 11), at(a + s * .92, _r - 11)]) {
      p.lineTo(e.dx, e.dy);
    }
  }
  return p
    ..close()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: 62));
}();

class _LogoPainter extends CustomPainter {
  final Color ink, tyre;
  final Animation<double> turn;
  _LogoPainter(this.ink, this.tyre, this.turn) : super(repaint: turn);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.height / _box.height);
    c.translate(-_box.left, -_box.top);
    for (final l in _letters) {
      c.drawPath(l, Paint()..color = ink);
    }
    c.translate(_hub.dx, _hub.dy);
    c.rotate(turn.value * math.pi * 2);
    c.drawPath(_dot, Paint()..color = tyre);
    c.drawCircle(Offset.zero, 98, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = const Color(0x6BFFFFFF));
  }

  @override
  bool shouldRepaint(_LogoPainter o) => o.ink != ink || o.tyre != tyre;
}

/// Tyre It. The tyre on the i never stands still.
class Logo extends StatefulWidget {
  final double h;
  final Color ink, tyre;

  /// Widget tests stop it so they can settle.
  static bool still = false;
  const Logo({super.key, this.h = 30, this.ink = C.maroon, this.tyre = C.red});
  @override
  State<Logo> createState() => _LogoState();
}

class _LogoState extends State<Logo> with SingleTickerProviderStateMixin {
  late final spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 3700));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Logo.still || MediaQuery.disableAnimationsOf(context) ? spin.stop() : spin.repeat();
  }

  @override
  void dispose() {
    spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(label: 'Tyre It', image: true, child: RepaintBoundary(child: CustomPaint(size: Size(widget.h * _box.width / _box.height, widget.h), painter: _LogoPainter(widget.ink, widget.tyre, spin))));
}

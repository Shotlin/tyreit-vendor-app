import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_drawing/path_drawing.dart';
import 'logo_paths.dart';
import 'theme.dart';

// The customer app's logo: its letters (logo_paths.dart) and its turning 3D tyre
// (assets/img/logo-tyre.webp). Placement numbers are in coordination/user-app.md.

const _box = Rect.fromLTWH(292, 58, 1632, 636);
const _gapX = 40.0, _hub = Offset(1554, 160), _side = 352.0;
final _letters = [for (var i = 0; i < logoPaths.length; i++) (parseSvgPathData(logoPaths[i])..fillType = PathFillType.evenOdd).shift(Offset(i > 3 ? _gapX : 0, 0))];

/// 6 by 2 pictures of 256 px that cover one tread block of turning, so the loop has no seam.
const _frames = 12, _cols = 6, _cell = 256.0, _pitch = 2 * math.pi / 15;

ui.Image? _tyre;
Future<ui.Image>? _loading;
Future<ui.Image> _load() => _loading ??= () async {
      final bytes = await rootBundle.load('assets/img/logo-tyre.webp');
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      return _tyre = (await codec.getNextFrame()).image;
    }();

class _LogoPainter extends CustomPainter {
  final Color ink;
  final Animation<double> turn;
  final ui.Image? tyre;
  _LogoPainter(this.ink, this.turn, this.tyre) : super(repaint: turn);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.height / _box.height);
    c.translate(-_box.left, -_box.top);
    for (final l in _letters) {
      c.drawPath(l, Paint()..color = ink);
    }
    final im = tyre;
    if (im == null) return;
    final f = ((turn.value * math.pi * 2 % _pitch) / _pitch * _frames).floor() % _frames;
    // The frame stands a little above the box, so nothing here may clip.
    c.drawImageRect(im, Rect.fromLTWH((f % _cols) * _cell, (f ~/ _cols) * _cell, _cell, _cell), Rect.fromCenter(center: _hub, width: _side, height: _side), Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_LogoPainter o) => o.ink != ink || o.tyre != tyre;
}

/// Tyre It. The tyre on the i never stands still.
class Logo extends StatefulWidget {
  final double h;
  final Color ink;

  /// Widget tests stop it so they can settle.
  static bool still = false;
  const Logo({super.key, this.h = 30, this.ink = C.maroon});
  @override
  State<Logo> createState() => _LogoState();
}

class _LogoState extends State<Logo> with SingleTickerProviderStateMixin {
  late final spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 3700));
  @override
  void initState() {
    super.initState();
    if (_tyre == null) {
      _load().then((_) {
        if (mounted) setState(() {});
      }).ignore();
    }
  }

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
  Widget build(BuildContext context) =>
      Semantics(label: 'Tyre It', image: true, child: RepaintBoundary(child: CustomPaint(size: Size(widget.h * _box.width / _box.height, widget.h), painter: _LogoPainter(widget.ink, spin, _tyre))));
}

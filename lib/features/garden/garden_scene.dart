import 'package:flutter/material.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/garden/blossom.dart';
import 'package:embelia/features/garden/garden.dart';
import 'package:embelia/features/health/streak.dart';

/// Today's flower, or its bud, in front of the latest ones. A guest flies in
/// when there is one.
class GardenScene extends StatelessWidget {
  const GardenScene({super.key, required this.garden, required this.now});
  final Garden garden;
  final DateTime now;

  static const _height = 270.0;
  static const _flower = 150.0;

  @override
  Widget build(BuildContext context) {
    final today = dayKey(now);
    final open = garden.bloomed(now);
    final still = reduceMotion(context);
    final past = garden.days.where((d) => d != today).toList().reversed;
    return Semantics(
      label: open ? "Today's flower" : 'A bud',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(36),
        child: SizedBox(
          height: _height,
          width: double.infinity,
          child: Stack(alignment: Alignment.topCenter, children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                    painter: _Meadow([
                  for (final day in past.take(8))
                    (garden.kindOn(day), int.parse(day.substring(8)))
                ], bud: !open)),
              ),
            ),
            if (open)
              Positioned(
                top: 14,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey((today, garden.kindOn(today))),
                  tween: Tween(begin: still ? 1 : 0.12, end: 1),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutBack,
                  builder: (_, v, child) => Transform.rotate(
                      angle: v - 1,
                      child: Transform.scale(scale: v, child: child)),
                  child: Blossom(garden.kindOn(today),
                      size: _flower, variant: int.parse(today.substring(8))),
                ),
              ),
            if (garden.guestIsHere(now))
              Positioned(
                top: 10,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: still ? 0 : 1, end: 0),
                  duration: const Duration(milliseconds: 1400),
                  curve: Curves.easeInOutCubic,
                  builder: (_, v, child) => Transform.translate(
                      offset: Offset(64 + 220 * v, -110 * v), child: child),
                  child: Image.asset(garden.guestOn(today).picture,
                      width: 92, height: 92),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Meadow extends CustomPainter {
  const _Meadow(this.past, {required this.bud});

  /// Kind and variant of the flowers in the back, newest first.
  final List<(int, int)> past;
  final bool bud;

  // Where they stand, as a share of the width, and their height in points.
  static const _places = [
    (0.10, 212.0),
    (0.87, 206.0),
    (0.24, 236.0),
    (0.74, 238.0),
    (0.35, 210.0),
    (0.65, 212.0),
    (0.08, 248.0),
    (0.93, 246.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    void hill(double edge, double top, Color color) => canvas.drawPath(
        Path()
          ..moveTo(0, edge)
          ..quadraticBezierTo(w / 2, top, w, edge)
          ..lineTo(w, h)
          ..lineTo(0, h),
        Paint()..color = color);
    canvas.drawColor(Bloom.mist, BlendMode.src);
    hill(h - 74, h - 122, const Color(0xFFDDF5E6));
    hill(h - 42, h - 78, Bloom.mint);

    final stem = Paint()
      ..color = leaf
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    for (final (i, (kind, variant)) in past.indexed) {
      final (x, y) = _places[i];
      canvas
        ..drawLine(Offset(x * w, y), Offset(x * w, y + 24), stem)
        ..save()
        ..translate(x * w, y)
        ..scale(0.12);
      paintBlossom(canvas, kind, variant: variant);
      canvas.restore();
    }

    canvas
      ..save()
      ..translate(w / 2, h - 32);
    final leaves = Path()
      ..moveTo(0, -30)
      ..cubicTo(-24, -28, -38, -44, -40, -58)
      ..cubicTo(-18, -58, -2, -48, 0, -30)
      ..moveTo(0, -46)
      ..cubicTo(24, -46, 36, -60, 38, -74)
      ..cubicTo(16, -72, 2, -62, 0, -46);
    canvas
      ..drawPath(
          Path()
            ..moveTo(0, 0)
            ..cubicTo(-5, -36, 3, -70, 0, bud ? -112 : -140),
          stem..strokeWidth = 7)
      ..drawPath(leaves, Paint()..color = leaf);
    if (bud) {
      canvas
        ..translate(0, -128)
        ..scale(0.62)
        ..drawPath(
            Path()
              ..moveTo(0, -52)
              ..cubicTo(34, -24, 36, 26, 0, 48)
              ..cubicTo(-36, 26, -34, -24, 0, -52),
            Paint()..color = Bloom.coral)
        ..drawPath(
            Path()
              ..moveTo(-31, 8)
              ..cubicTo(-20, 58, 20, 58, 31, 8)
              ..cubicTo(18, 24, 8, 26, 0, 14)
              ..cubicTo(-8, 26, -18, 24, -31, 8),
            Paint()..color = leaf);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Meadow old) =>
      old.bud != bud || old.past.join() != past.join();
}

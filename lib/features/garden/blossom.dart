import 'dart:math';

import 'package:flutter/material.dart';

import 'package:embelia/core/bloom.dart';

const _violet = Color(0xFFA98BEB);
const _periwinkle = Color(0xFF6C86F5);
const _pink = Color(0xFFF58FB4);
const _marigold = Color(0xFFFFC94D);
const leaf = Color(0xFF5FA87C);

/// The five kinds of flower. All the same size and equally bright, whichever
/// mood they stand for.
const _kinds = [
  (_violet, 8, _round),
  (_periwinkle, 10, _oval),
  (_pink, 5, _heart),
  (Bloom.coral, 10, _oval),
  (_marigold, 9, _tip),
];

const blossomNames = ['Violet', 'Blue', 'Pink', 'Coral', 'Yellow'];

Path _oval() => Path()..addOval(const Rect.fromLTRB(-27, -142, 27, -34));
Path _round() => Path()..addOval(const Rect.fromLTRB(-38, -130, 38, -38));
Path _tip() => Path()
  ..moveTo(0, -146)
  ..cubicTo(34, -108, 30, -62, 0, -34)
  ..cubicTo(-30, -62, -34, -108, 0, -146);
Path _heart() => Path()
  ..moveTo(0, -122)
  ..cubicTo(10, -148, 46, -146, 42, -112)
  ..cubicTo(38, -82, 14, -58, 0, -34)
  ..cubicTo(-14, -58, -38, -82, -42, -112)
  ..cubicTo(-46, -146, -10, -148, 0, -122);

/// Paints a flower 300 units wide around the origin.
void paintBlossom(Canvas canvas, int kind, {int variant = 0}) {
  final (color, count, petal) = _kinds[kind];
  final petals = count + variant % 2;
  final path = petal();
  final paint = Paint()..color = color;
  canvas
    ..save()
    ..rotate(variant % 7 / 7);
  for (var i = 0; i < petals; i++) {
    canvas
      ..drawPath(path, paint)
      ..rotate(2 * pi / petals);
  }
  canvas
    ..restore()
    ..drawCircle(Offset.zero, 44,
        Paint()..color = color == _marigold ? Bloom.coral : Bloom.butter);
}

/// One flower. [variant] makes those of the same kind differ a little.
class Blossom extends StatelessWidget {
  const Blossom(this.kind, {super.key, required this.size, this.variant = 0});
  final int kind;
  final int variant;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _BlossomPainter(kind, variant));
}

class _BlossomPainter extends CustomPainter {
  const _BlossomPainter(this.kind, this.variant);
  final int kind, variant;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.shortestSide / 300);
    paintBlossom(canvas, kind, variant: variant);
  }

  @override
  bool shouldRepaint(_BlossomPainter old) =>
      old.kind != kind || old.variant != variant;
}

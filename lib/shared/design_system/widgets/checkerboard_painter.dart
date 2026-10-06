import 'package:flutter/material.dart';

/// Lightweight custom painter rendering an alpha transparency checkerboard pattern.
class CheckerboardPainter extends CustomPainter {
  final double step;
  final Color lightColor;
  final Color darkColor;

  const CheckerboardPainter({
    this.step = 6.0,
    this.lightColor = const Color(0xFFFFFFFF),
    this.darkColor = const Color(0xFFD0D0D0),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Paint p1 = Paint()..color = darkColor;
    final Paint p2 = Paint()..color = lightColor;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        final isEven = ((x / step).floor() + (y / step).floor()) % 2 == 0;
        canvas.drawRect(Rect.fromLTWH(x, y, step, step), isEven ? p1 : p2);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CheckerboardPainter oldDelegate) =>
      oldDelegate.step != step ||
      oldDelegate.lightColor != lightColor ||
      oldDelegate.darkColor != darkColor;
}

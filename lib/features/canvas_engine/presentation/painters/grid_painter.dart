import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';

/// Renders a dynamic infinite grid with adaptive level-of-detail (LOD) and coordinate axes.
class GridPainter extends CustomPainter {
  final CanvasViewport viewport;
  final Color gridColor;
  final Color axisColor;
  final double baseStep;

  const GridPainter({
    required this.viewport,
    this.gridColor = const Color(0x1F808080),
    this.axisColor = const Color(0x59808080),
    this.baseStep = 40.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Calculate visible world boundaries
    final Offset topLeftWorld = viewport.screenToWorld(Offset.zero);
    final Offset bottomRightWorld =
        viewport.screenToWorld(Offset(size.width, size.height));

    final double minX = topLeftWorld.dx;
    final double maxX = bottomRightWorld.dx;
    final double minY = topLeftWorld.dy;
    final double maxY = bottomRightWorld.dy;

    // Adaptive Level of Detail (LOD) for grid spacing
    double step = baseStep;
    while (step * viewport.zoomScale < 20.0) {
      step *= 2.0;
    }
    while (step * viewport.zoomScale > 100.0) {
      step /= 2.0;
    }

    final double startX = (minX / step).floor() * step;
    final double endX = (maxX / step).ceil() * step;
    final double startY = (minY / step).floor() * step;
    final double endY = (maxY / step).ceil() * step;

    final Paint gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0 / viewport.zoomScale
      ..style = PaintingStyle.stroke;

    final Paint axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1.5 / viewport.zoomScale
      ..style = PaintingStyle.stroke;

    canvas.save();
    canvas.translate(viewport.position.dx, viewport.position.dy);
    canvas.scale(viewport.zoomScale);

    // Draw vertical grid lines
    for (double x = startX; x <= endX; x += step) {
      if (x.abs() > 0.001) {
        canvas.drawLine(Offset(x, minY), Offset(x, maxY), gridPaint);
      }
    }

    // Draw horizontal grid lines
    for (double y = startY; y <= endY; y += step) {
      if (y.abs() > 0.001) {
        canvas.drawLine(Offset(minX, y), Offset(maxX, y), gridPaint);
      }
    }

    // Draw major coordinate axes (X = 0 and Y = 0)
    if (minX <= 0 && maxX >= 0) {
      canvas.drawLine(Offset(0, minY), Offset(0, maxY), axisPaint);
    }
    if (minY <= 0 && maxY >= 0) {
      canvas.drawLine(Offset(minX, 0), Offset(maxX, 0), axisPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(GridPainter oldDelegate) {
    return oldDelegate.viewport != viewport ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.axisColor != axisColor ||
        oldDelegate.baseStep != baseStep;
  }
}

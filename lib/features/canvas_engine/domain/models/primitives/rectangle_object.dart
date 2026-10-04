import 'dart:math' as math;

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:flutter/material.dart';

@immutable
class RectangleObject implements CanvasObject {
  @override
  final String id;

  @override
  final Offset position; // Top-left corner

  final Size size;

  @override
  final PaintConfig paintConfig;

  RectangleObject({
    required this.id,
    required this.position,
    required this.size,
    this.paintConfig = const PaintConfig(),
  }) : assert(size.width > 0 && size.height > 0, 'Size must be positive');

  @override
  void render(Canvas canvas, PaintConfig resolvedPaint) {
    final Rect rect = Rect.fromLTWH(
      position.dx,
      position.dy,
      size.width,
      size.height,
    );
    canvas.drawRect(rect, resolvedPaint.toPaint());
  }

  @override
  Rect get bounds {
    final strokePadding = paintConfig.paintingStyle == PaintingStyle.stroke
        ? paintConfig.strokeWidth / 2
        : 0.0;
    return Rect.fromLTWH(
      position.dx - strokePadding,
      position.dy - strokePadding,
      size.width + strokePadding * 2,
      size.height + strokePadding * 2,
    );
  }

  @override
  bool hitTest(Offset worldPoint, {double tolerance = 4.0}) {
    if (paintConfig.paintingStyle == PaintingStyle.fill) {
      final Rect hitArea = bounds.inflate(tolerance);
      return hitArea.contains(worldPoint);
    } else {
      final double strokeHalfWidth = paintConfig.strokeWidth / 2.0;
      final double allowedBand = strokeHalfWidth + tolerance;

      final double x1 = position.dx;
      final double x2 = position.dx + size.width;
      final double y1 = position.dy;
      final double y2 = position.dy + size.height;

      final bool isInside =
          worldPoint.dx >= x1 &&
          worldPoint.dx <= x2 &&
          worldPoint.dy >= y1 &&
          worldPoint.dy <= y2;

      if (isInside) {
        final double distToLeft = worldPoint.dx - x1;
        final double distToRight = x2 - worldPoint.dx;
        final double distToTop = worldPoint.dy - y1;
        final double distToBottom = y2 - worldPoint.dy;

        final double minDistToEdge = math.min(
          math.min(distToLeft, distToRight),
          math.min(distToTop, distToBottom),
        );

        return minDistToEdge <= allowedBand;
      } else {
        final double clampedX = worldPoint.dx.clamp(x1, x2);
        final double clampedY = worldPoint.dy.clamp(y1, y2);
        final double dx = worldPoint.dx - clampedX;
        final double dy = worldPoint.dy - clampedY;

        return (dx * dx + dy * dy) <= (allowedBand * allowedBand);
      }
    }
  }

  @override
  String toDartCode() {
    final buffer = StringBuffer();
    final hexColor =
        '0x${paintConfig.color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

    buffer.writeln('// Rectangle: $id');
    buffer.writeln('final paint = Paint()');
    buffer.writeln('  ..color = Color($hexColor)');
    if (paintConfig.opacity < 1.0) {
      buffer.writeln(
        '  ..color = const Color($hexColor).withValues(alpha: ${paintConfig.opacity})',
      );
    }

    buffer.writeln(
      '  ..style = PaintingStyle.${paintConfig.paintingStyle.name}',
    );
    if (paintConfig.paintingStyle == PaintingStyle.stroke) {
      buffer.writeln('  ..strokeWidth = ${paintConfig.strokeWidth}');
      buffer.writeln('  ..strokeCap = StrokeCap.${paintConfig.strokeCap.name}');
      buffer.writeln(
        '  ..strokeJoin = StrokeJoin.${paintConfig.strokeJoin.name};',
      );
    } else {
      buffer.writeln(';');
    }
    buffer.writeln(
      'canvas.drawRect(const Rect.fromLTWH(${position.dx.toStringAsFixed(1)}, ${position.dy.toStringAsFixed(1)}, ${size.width.toStringAsFixed(1)}, ${size.height.toStringAsFixed(1)}), paint);',
    );

    return buffer.toString();
  }

  @override
  CanvasObject copyWithPosition(Offset newPosition) {
    return copyWith(position: newPosition);
  }

  @override
  CanvasObject copyWithPaintConfig(PaintConfig newPaintConfig) {
    return copyWith(paintConfig: newPaintConfig);
  }

  RectangleObject copyWith({
    String? id,
    Offset? position,
    Size? size,
    PaintConfig? paintConfig,
  }) {
    return RectangleObject(
      id: id ?? this.id,
      position: position ?? this.position,
      size: size ?? this.size,
      paintConfig: paintConfig ?? this.paintConfig,
    );
  }
}

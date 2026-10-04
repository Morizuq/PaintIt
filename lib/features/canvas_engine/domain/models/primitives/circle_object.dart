import 'dart:math' as math;

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:flutter/material.dart';

@immutable
class CircleObject implements CanvasObject {
  @override
  final String id;

  @override
  final Offset position; // Geometric center of the circle in the world space

  final double radius;

  @override
  final PaintConfig paintConfig;

  const CircleObject({
    required this.id,
    required this.position,
    required this.radius,
    this.paintConfig = const PaintConfig(),
  }) : assert(radius >= 0.0, 'Radius cannot be negative');

  /// The bounding box of the circle in world space.
  @override
  Rect get bounds {
    final double strokePadding =
        paintConfig.paintingStyle == PaintingStyle.stroke
        ? paintConfig.strokeWidth / 2
        : 0.0;
    final double effectiveRadius = radius + strokePadding;
    return Rect.fromCircle(center: position, radius: effectiveRadius);
  }

  @override
  void render(Canvas canvas, PaintConfig resolvedPaint) {
    canvas.drawCircle(position, radius, resolvedPaint.toPaint());
  }

  @override
  bool hitTest(Offset worldPoint, {double tolerance = 4.0}) {
    final double dx = worldPoint.dx - position.dx;
    final double dy = worldPoint.dy - position.dy;
    final double distanceSquared = (dx * dx) + (dy * dy);

    // Any click inside the circle is a hit
    final double maxRadius = radius + tolerance;
    if (distanceSquared <= (maxRadius * maxRadius)) {
      return true;
    }

    // Outer edge stroke band
    final double distance = math.sqrt(distanceSquared);
    final double strokeHalfWidth = paintConfig.strokeWidth / 2.0;
    return (distance - radius).abs() <= (strokeHalfWidth + tolerance);
  }

  @override
  String toDartCode() {
    final buffer = StringBuffer();
    final hexColor =
        '0x${paintConfig.color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

    buffer.writeln('// Circle: $id');
    buffer.writeln('final paint = Paint()');
    buffer.writeln('  ..color = Color($hexColor)');
    if (paintConfig.opacity < 1.0) {
      buffer.writeln(
        ' ..color = const Color($hexColor).withValues(alpha: ${paintConfig.opacity})',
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
      'canvas.drawCircle(const Offset(${position.dx.toStringAsFixed(1)}, ${position.dy.toStringAsFixed(1)}), ${radius.toStringAsFixed(1)}, paint);',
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

  CircleObject copyWith({
    String? id,
    Offset? position,
    double? radius,
    PaintConfig? paintConfig,
  }) {
    return CircleObject(
      id: id ?? this.id,
      position: position ?? this.position,
      radius: radius ?? this.radius,
      paintConfig: paintConfig ?? this.paintConfig,
    );
  }
}

import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';

/// Canvas primitive representing an elliptical or circular arc.
///
/// Compiles directly to Flutter's [Canvas.drawArc] API and supports open curves
/// or pie/wedge fills via [useCenter].
@immutable
class ArcObject implements CanvasObject {
  @override
  final String id;

  @override
  final Offset position;

  final Size size;

  /// Starting angle of the arc in radians.
  final double startAngle;

  /// Angular sweep of the arc in radians.
  final double sweepAngle;

  /// Whether the arc closes to the center of the bounding rectangle (pie slice).
  final bool useCenter;

  @override
  final PaintConfig paintConfig;

  const ArcObject({
    required this.id,
    required this.position,
    required this.size,
    this.startAngle = 0.0,
    this.sweepAngle = math.pi,
    this.useCenter = false,
    this.paintConfig = const PaintConfig(),
  });

  @override
  void render(Canvas canvas, PaintConfig resolvedPaint) {
    final rect = Rect.fromLTWH(
      position.dx,
      position.dy,
      size.width,
      size.height,
    );
    canvas.drawArc(
      rect,
      startAngle,
      sweepAngle,
      useCenter,
      resolvedPaint.toPaint(),
    );
  }

  @override
  Rect get bounds {
    final double strokePadding =
        paintConfig.paintingStyle == PaintingStyle.stroke
        ? paintConfig.strokeWidth / 2.0
        : 0.0;
    return Rect.fromLTWH(
      position.dx,
      position.dy,
      size.width,
      size.height,
    ).inflate(strokePadding);
  }

  @override
  bool hitTest(Offset worldPoint, {double tolerance = 4.0}) {
    final double strokeHalfWidth = paintConfig.strokeWidth / 2.0;
    final double allowedTolerance =
        paintConfig.paintingStyle == PaintingStyle.stroke
        ? strokeHalfWidth + tolerance
        : tolerance;

    final Rect rect = Rect.fromLTWH(
      position.dx,
      position.dy,
      size.width,
      size.height,
    );
    if (!rect.inflate(allowedTolerance).contains(worldPoint)) {
      return false;
    }

    // 1. Full 360-degree ellipse or closed arc: analytical O(1) interior check
    final bool isFullEllipse = sweepAngle.abs() >= (2.0 * math.pi - 0.05);
    final double rx = size.width / 2.0;
    final double ry = size.height / 2.0;

    if (rx > 0 && ry > 0) {
      final Offset center = Offset(position.dx + rx, position.dy + ry);
      final double effectiveRx = rx + allowedTolerance;
      final double effectiveRy = ry + allowedTolerance;
      final double dx = worldPoint.dx - center.dx;
      final double dy = worldPoint.dy - center.dy;

      // Inside or on the boundary of the ellipse
      if ((dx * dx) / (effectiveRx * effectiveRx) +
              (dy * dy) / (effectiveRy * effectiveRy) <=
          1.0) {
        if (isFullEllipse ||
            paintConfig.paintingStyle == PaintingStyle.fill ||
            useCenter) {
          if (!isFullEllipse) {
            double angle = math.atan2(dy, dx);
            if (angle < 0) angle += 2.0 * math.pi;
            final double normStart =
                (startAngle % (2.0 * math.pi) + 2.0 * math.pi) %
                (2.0 * math.pi);
            final double sweep = sweepAngle.abs();
            final double diff =
                (angle - normStart + 2.0 * math.pi) % (2.0 * math.pi);
            if (diff <= sweep) return true;
          } else {
            return true;
          }
        }
      }
    }

    final Path path = Path()..addArc(rect, startAngle, sweepAngle);
    if (useCenter) {
      path.lineTo(rect.center.dx, rect.center.dy);
      path.close();
    }

    if (paintConfig.paintingStyle == PaintingStyle.fill || useCenter) {
      if (path.contains(worldPoint)) return true;
    }

    // Proximity to stroked arc perimeter
    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      for (double d = 0; d <= metric.length; d += 4.0) {
        final tangent = metric.getTangentForOffset(d);
        if (tangent != null &&
            (worldPoint - tangent.position).distanceSquared <=
                allowedTolerance * allowedTolerance) {
          return true;
        }
      }
    }

    return false;
  }

  @override
  String toDartCode() {
    final buffer = StringBuffer();
    final hexColor =
        '0x${paintConfig.color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

    buffer.writeln('// Arc: $id');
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
      'canvas.drawArc(const Rect.fromLTWH(${position.dx.toStringAsFixed(1)}, ${position.dy.toStringAsFixed(1)}, ${size.width.toStringAsFixed(1)}, ${size.height.toStringAsFixed(1)}), ${startAngle.toStringAsFixed(3)}, ${sweepAngle.toStringAsFixed(3)}, $useCenter, paint);',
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

  ArcObject copyWith({
    String? id,
    Offset? position,
    Size? size,
    double? startAngle,
    double? sweepAngle,
    bool? useCenter,
    PaintConfig? paintConfig,
  }) {
    return ArcObject(
      id: id ?? this.id,
      position: position ?? this.position,
      size: size ?? this.size,
      startAngle: startAngle ?? this.startAngle,
      sweepAngle: sweepAngle ?? this.sweepAngle,
      useCenter: useCenter ?? this.useCenter,
      paintConfig: paintConfig ?? this.paintConfig,
    );
  }
}

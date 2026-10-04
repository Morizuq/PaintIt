import 'dart:ui';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:flutter/material.dart';

@immutable
class PathObject implements CanvasObject {
  @override
  final String id;

  @override
  final Offset position;

  final Path path;

  @override
  final PaintConfig paintConfig;

  const PathObject({
    required this.id,
    required this.position,
    required this.path,
    this.paintConfig = const PaintConfig(),
  });

  @override
  void render(Canvas canvas, PaintConfig resolvedPaint) {
    canvas.drawPath(path, resolvedPaint.toPaint());
  }

  @override
  Rect get bounds {
    final double strokePadding =
        paintConfig.paintingStyle == PaintingStyle.stroke
        ? paintConfig.strokeWidth / 2.0
        : 0.0;
    return path.getBounds().inflate(strokePadding);
  }

  @override
  bool hitTest(Offset worldPoint, {double tolerance = 4.0}) {
    final double strokeHalfWidth = paintConfig.strokeWidth / 2.0;
    final double effectiveTolerance =
        paintConfig.paintingStyle == PaintingStyle.stroke
        ? strokeHalfWidth + tolerance
        : tolerance;

    // Fast bounding box rejection with tolerance
    if (!bounds.inflate(effectiveTolerance).contains(worldPoint)) {
      return false;
    }

    if (paintConfig.paintingStyle == PaintingStyle.fill) {
      if (path.contains(worldPoint)) {
        return true;
      }
      if (tolerance <= 0.0) {
        return false;
      }
      // Check proximity to path perimeter within tolerance band
      return _isPointNearPathBoundary(worldPoint, tolerance);
    } else {
      return _isPointNearPathBoundary(worldPoint, effectiveTolerance);
    }
  }

  bool _isPointNearPathBoundary(Offset point, double maxAllowedDistance) {
    final double maxAllowedDistanceSq = maxAllowedDistance * maxAllowedDistance;
    final PathMetrics metrics = path.computeMetrics();
    const double step = 6.0;

    for (final PathMetric metric in metrics) {
      final double length = metric.length;
      if (length == 0.0) continue;

      final Tangent? initialTangent = metric.getTangentForOffset(0.0);
      if (initialTangent == null) continue;

      Offset previousPoint = initialTangent.position;
      double distanceAlongPath = step;

      while (distanceAlongPath < length) {
        final Tangent? currentTangent = metric.getTangentForOffset(
          distanceAlongPath,
        );
        if (currentTangent != null) {
          final double distSq = _distanceSquaredToSegment(
            point,
            previousPoint,
            currentTangent.position,
          );
          if (distSq <= maxAllowedDistanceSq) {
            return true;
          }
          previousPoint = currentTangent.position;
        }
        distanceAlongPath += step;
      }

      final Tangent? endTangent = metric.getTangentForOffset(length);
      if (endTangent != null) {
        final double distSq = _distanceSquaredToSegment(
          point,
          previousPoint,
          endTangent.position,
        );
        if (distSq <= maxAllowedDistanceSq) {
          return true;
        }
      }
    }

    return false;
  }

  static double _distanceSquaredToSegment(Offset point, Offset a, Offset b) {
    final double dx = b.dx - a.dx;
    final double dy = b.dy - a.dy;
    final double lengthSquared = dx * dx + dy * dy;

    if (lengthSquared == 0.0) {
      final double px = point.dx - a.dx;
      final double py = point.dy - a.dy;
      return px * px + py * py;
    }

    final double t =
        ((point.dx - a.dx) * dx + (point.dy - a.dy) * dy) / lengthSquared;

    final double clampedT = t.clamp(0.0, 1.0);
    final double projX = a.dx + clampedT * dx;
    final double projY = a.dy + clampedT * dy;

    final double diffX = point.dx - projX;
    final double diffY = point.dy - projY;
    return diffX * diffX + diffY * diffY;
  }

  @override
  String toDartCode() {
    final buffer = StringBuffer();
    final hexColor =
        '0x${paintConfig.color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

    buffer.writeln('// Path: $id');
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

    buffer.writeln('final path = Path()');
    if (path.fillType == PathFillType.evenOdd) {
      buffer.writeln('  ..fillType = PathFillType.evenOdd');
    }
    final PathMetrics metrics = path.computeMetrics();
    bool hasCommands = false;
    const double serializationStep = 3.0;

    for (final PathMetric metric in metrics) {
      final double length = metric.length;
      if (length == 0.0) continue;

      final Tangent? startTangent = metric.getTangentForOffset(0.0);
      if (startTangent != null) {
        buffer.writeln(
          '  ..moveTo(${startTangent.position.dx.toStringAsFixed(1)}, ${startTangent.position.dy.toStringAsFixed(1)})',
        );
        hasCommands = true;

        for (double d = serializationStep; d < length; d += serializationStep) {
          final Tangent? tangent = metric.getTangentForOffset(d);
          if (tangent != null) {
            buffer.writeln(
              '  ..lineTo(${tangent.position.dx.toStringAsFixed(1)}, ${tangent.position.dy.toStringAsFixed(1)})',
            );
          }
        }

        final Tangent? endTangent = metric.getTangentForOffset(length);
        if (endTangent != null) {
          buffer.writeln(
            '  ..lineTo(${endTangent.position.dx.toStringAsFixed(1)}, ${endTangent.position.dy.toStringAsFixed(1)})',
          );
        }

        if (metric.isClosed) {
          buffer.writeln('  ..close()');
        }
      }
    }

    if (!hasCommands) {
      buffer.writeln(';');
    } else {
      buffer.writeln(';');
    }
    buffer.writeln('canvas.drawPath(path, paint);');

    return buffer.toString();
  }

  @override
  CanvasObject copyWithPosition(Offset newPosition) {
    final Offset delta = newPosition - position;
    if (delta == Offset.zero) {
      return this;
    }
    return copyWith(position: newPosition, path: path.shift(delta));
  }

  @override
  CanvasObject copyWithPaintConfig(PaintConfig newPaintConfig) {
    return copyWith(paintConfig: newPaintConfig);
  }

  PathObject copyWith({
    String? id,
    Offset? position,
    Path? path,
    PaintConfig? paintConfig,
  }) {
    return PathObject(
      id: id ?? this.id,
      position: position ?? this.position,
      path: path ?? this.path,
      paintConfig: paintConfig ?? this.paintConfig,
    );
  }
}

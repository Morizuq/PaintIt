import 'dart:math' as math;
import 'dart:ui';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:flutter/material.dart';

@immutable
class PathObject implements CanvasObject {
  @override
  final String id;

  @override
  final Offset position;

  final Path path;

  final List<PathCommand>? commands;

  @override
  final PaintConfig paintConfig;

  const PathObject({
    required this.id,
    required this.position,
    required this.path,
    this.commands,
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

    if (paintConfig.paintingStyle == PaintingStyle.stroke) {
      buffer.writeln(
        '  ..style = PaintingStyle.stroke',
      );
      buffer.writeln('  ..strokeWidth = ${paintConfig.strokeWidth}');
      buffer.writeln('  ..strokeCap = StrokeCap.${paintConfig.strokeCap.name}');
      buffer.writeln(
        '  ..strokeJoin = StrokeJoin.${paintConfig.strokeJoin.name};',
      );
    } else {
      buffer.writeln('  ..style = PaintingStyle.fill;');
    }

    buffer.writeln('final path = Path()');
    if (path.fillType == PathFillType.evenOdd) {
      buffer.writeln('  ..fillType = PathFillType.evenOdd');
    }
    if (commands != null && commands!.isNotEmpty) {
      PathCommands.writeCascade(buffer, commands!, indent: '  ');
      buffer.writeln(';');
    } else {
      final PathMetrics metrics = path.computeMetrics();
      bool hasCommands = false;
      const double serializationStep = 2.0;

      for (final PathMetric metric in metrics) {
        final double length = metric.length;
        if (length == 0.0) continue;

        final List<Offset> rawPoints = [];
        for (double d = 0.0; d < length; d += serializationStep) {
          final Tangent? tangent = metric.getTangentForOffset(d);
          if (tangent != null) {
            rawPoints.add(tangent.position);
          }
        }
        final Tangent? endTangent = metric.getTangentForOffset(length);
        if (endTangent != null) {
          if (rawPoints.isEmpty || (rawPoints.last - endTangent.position).distance > 0.01) {
            rawPoints.add(endTangent.position);
          }
        }

        if (rawPoints.isEmpty) continue;

        final List<Offset> points = _simplifyPathPoints(rawPoints, 0.35);
        if (points.isEmpty) continue;

        buffer.writeln(
          '  ..moveTo(${points.first.dx.toStringAsFixed(1)}, ${points.first.dy.toStringAsFixed(1)})',
        );
        hasCommands = true;

        for (int i = 1; i < points.length; i++) {
          buffer.writeln(
            '  ..lineTo(${points[i].dx.toStringAsFixed(1)}, ${points[i].dy.toStringAsFixed(1)})',
          );
        }

        if (metric.isClosed) {
          buffer.writeln('  ..close()');
        }
      }

      if (!hasCommands) {
        buffer.writeln(';');
      } else {
        buffer.writeln(';');
      }
    }
    buffer.writeln('canvas.drawPath(path, paint);');

    return buffer.toString();
  }

  static List<Offset> _simplifyPathPoints(List<Offset> pts, double epsilon) {
    if (pts.length < 3 || epsilon <= 0) return pts;
    double maxDist = 0;
    int idx = 0;
    final Offset first = pts.first;
    final Offset last = pts.last;

    for (int i = 1; i < pts.length - 1; i++) {
      final double d = _perpDistance(pts[i], first, last);
      if (d > maxDist) {
        maxDist = d;
        idx = i;
      }
    }

    if (maxDist > epsilon) {
      final List<Offset> left = _simplifyPathPoints(pts.sublist(0, idx + 1), epsilon);
      final List<Offset> right = _simplifyPathPoints(pts.sublist(idx), epsilon);
      return [...left.sublist(0, left.length - 1), ...right];
    }
    return [first, last];
  }

  static double _perpDistance(Offset p, Offset a, Offset b) {
    final double dx = b.dx - a.dx;
    final double dy = b.dy - a.dy;
    final double lenSq = dx * dx + dy * dy;
    if (lenSq == 0) return (p - a).distance;
    final double num = ((p.dx - a.dx) * dy - (p.dy - a.dy) * dx).abs();
    return num / math.sqrt(lenSq);
  }

  @override
  CanvasObject copyWithPosition(Offset newPosition) {
    final Offset delta = newPosition - position;
    if (delta == Offset.zero) {
      return this;
    }
    return copyWith(
      position: newPosition,
      path: path.shift(delta),
      commands: commands?.map((c) => c.mapPoints((o) => o + delta)).toList(),
    );
  }

  @override
  CanvasObject copyWithPaintConfig(PaintConfig newPaintConfig) {
    return copyWith(paintConfig: newPaintConfig);
  }

  PathObject copyWith({
    String? id,
    Offset? position,
    Path? path,
    List<PathCommand>? commands,
    PaintConfig? paintConfig,
  }) {
    return PathObject(
      id: id ?? this.id,
      position: position ?? this.position,
      path: path ?? this.path,
      commands: commands ?? this.commands,
      paintConfig: paintConfig ?? this.paintConfig,
    );
  }
}

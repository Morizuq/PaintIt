import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';

/// Pure domain service that curves straight line segments and decomposes arcs into malleable Bézier paths.
class CurveMorphEngine {
  const CurveMorphEngine._();

  /// Promotes a [LineObject] into a curved [PathObject] by bulging the line at its midpoint.
  ///
  /// [bendOffset] specifies the displacement of the midpoint perpendicular to the line.
  /// Positive values bend in one direction, negative in the opposite.
  static PathObject curveLine(LineObject line, {double bendOffset = 40.0}) {
    final Offset p0 = line.position;
    final Offset p3 = line.end;
    final Offset delta = p3 - p0;
    final double length = delta.distance;

    // Normal vector perpendicular to the line segment
    final Offset normal = length == 0.0
        ? const Offset(0, -1)
        : Offset(-delta.dy / length, delta.dx / length);

    final Offset midpoint = Offset((p0.dx + p3.dx) / 2.0, (p0.dy + p3.dy) / 2.0);
    final Offset apex = midpoint + normal * bendOffset;

    // Calculate quadratic control point that forces the curve through apex at t = 0.5
    // B(0.5) = 0.5 * midpoint + 0.5 * Pc => Pc = 2 * apex - midpoint
    final Offset quadControl = Offset(
      2.0 * apex.dx - midpoint.dx,
      2.0 * apex.dy - midpoint.dy,
    );

    // Elevate quadratic Bézier to cubic Bézier for Flutter Path compatibility
    final Offset cp1 = Offset(
      p0.dx + (2.0 / 3.0) * (quadControl.dx - p0.dx),
      p0.dy + (2.0 / 3.0) * (quadControl.dy - p0.dy),
    );
    final Offset cp2 = Offset(
      p3.dx + (2.0 / 3.0) * (quadControl.dx - p3.dx),
      p3.dy + (2.0 / 3.0) * (quadControl.dy - p3.dy),
    );

    final List<PathCommand> commands = [
      PathCommand.moveTo(p0.dx, p0.dy),
      PathCommand.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p3.dx, p3.dy),
    ];

    final Path path = PathCommands.toPath(commands);

    return PathObject(
      id: line.id,
      position: path.getBounds().topLeft,
      path: path,
      commands: commands,
      paintConfig: line.paintConfig,
    );
  }

  /// Converts an [ArcObject] into a [PathObject] with cubic Bézier segments,
  /// enabling freeform deformation, node editing, and inversion.
  static PathObject convertArcToPath(ArcObject arc) {
    final Path path = Path();
    final Rect rect = Rect.fromLTWH(
      arc.position.dx,
      arc.position.dy,
      arc.size.width,
      arc.size.height,
    );

    path.addArc(rect, arc.startAngle, arc.sweepAngle);
    if (arc.useCenter) {
      path.lineTo(rect.center.dx, rect.center.dy);
      path.close();
    }

    // Generate explicit cubic Bézier approximation commands
    final List<PathCommand> commands = _approximateArcCommands(
      rect: rect,
      startAngle: arc.startAngle,
      sweepAngle: arc.sweepAngle,
      useCenter: arc.useCenter,
    );

    return PathObject(
      id: arc.id,
      position: rect.topLeft,
      path: path,
      commands: commands,
      paintConfig: arc.paintConfig,
    );
  }

  static List<PathCommand> _approximateArcCommands({
    required Rect rect,
    required double startAngle,
    required double sweepAngle,
    required bool useCenter,
  }) {
    final List<PathCommand> commands = [];
    final double rx = rect.width / 2.0;
    final double ry = rect.height / 2.0;
    final Offset center = rect.center;

    // Subdivide sweep into segments of at most pi / 2 (90 deg) for accurate cubic approximation
    const double maxSegmentAngle = math.pi / 2.0;
    final int segmentCount = (sweepAngle.abs() / maxSegmentAngle).ceil().clamp(1, 16);
    final double segmentAngle = sweepAngle / segmentCount;

    double currentAngle = startAngle;
    final Offset startPoint = Offset(
      center.dx + rx * math.cos(currentAngle),
      center.dy + ry * math.sin(currentAngle),
    );

    commands.add(PathCommand.moveTo(startPoint.dx, startPoint.dy));

    for (int i = 0; i < segmentCount; i++) {
      final double nextAngle = currentAngle + segmentAngle;
      final double halfAngle = segmentAngle / 2.0;
      final double k = (4.0 / 3.0) * math.tan(halfAngle / 2.0);

      final double cosStart = math.cos(currentAngle);
      final double sinStart = math.sin(currentAngle);
      final double cosEnd = math.cos(nextAngle);
      final double sinEnd = math.sin(nextAngle);

      final Offset cp1 = Offset(
        center.dx + rx * (cosStart - k * sinStart),
        center.dy + ry * (sinStart + k * cosStart),
      );
      final Offset cp2 = Offset(
        center.dx + rx * (cosEnd + k * sinEnd),
        center.dy + ry * (sinEnd - k * cosEnd),
      );
      final Offset endPoint = Offset(
        center.dx + rx * cosEnd,
        center.dy + ry * sinEnd,
      );

      commands.add(PathCommand.cubicTo(
        cp1.dx, cp1.dy,
        cp2.dx, cp2.dy,
        endPoint.dx, endPoint.dy,
      ));

      currentAngle = nextAngle;
    }

    if (useCenter) {
      commands.add(PathCommand.lineTo(center.dx, center.dy));
      commands.add(PathCommand.close());
    }

    return commands;
  }
}

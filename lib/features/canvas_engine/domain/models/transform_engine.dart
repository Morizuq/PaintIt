import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/curve_morph_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

/// Pure domain service calculating planar transformations (rotations, horizontal and vertical inversions)
/// for individual canvas primitives and multi-layer selections.
class TransformEngine {
  const TransformEngine._();

  /// Calculates the common centroid of [objects] around which group transformations occur.
  static Offset calculateCentroid(List<CanvasObject> objects) {
    if (objects.isEmpty) return Offset.zero;
    double sumX = 0.0;
    double sumY = 0.0;

    for (final obj in objects) {
      final center = obj.bounds.center;
      sumX += center.dx;
      sumY += center.dy;
    }

    return Offset(sumX / objects.length, sumY / objects.length);
  }

  /// Inverts [object] vertically across [pivot] (turns 'u' into 'n').
  /// If [pivot] is null, inverts around the object's own center.
  static CanvasObject flipVertical(CanvasObject object, [Offset? pivot]) {
    final Offset p = pivot ?? object.bounds.center;

    if (object is PathObject) {
      return _flipPath(object, pivot: p, flipX: false, flipY: true);
    } else if (object is LineObject) {
      return object.copyWith(
        position: Offset(object.position.dx, 2.0 * p.dy - object.position.dy),
        end: Offset(object.end.dx, 2.0 * p.dy - object.end.dy),
      );
    } else if (object is RectangleObject) {
      final double newTop = 2.0 * p.dy - (object.position.dy + object.size.height);
      return object.copyWith(position: Offset(object.position.dx, newTop));
    } else if (object is CircleObject) {
      final double newCenterY = 2.0 * p.dy - object.position.dy;
      return object.copyWith(position: Offset(object.position.dx, newCenterY));
    } else if (object is ArcObject) {
      final double newTop = 2.0 * p.dy - (object.position.dy + object.size.height);
      double newStart = (-object.startAngle - object.sweepAngle) % (2.0 * math.pi);
      if (newStart < 0) newStart += 2.0 * math.pi;

      return object.copyWith(
        position: Offset(object.position.dx, newTop),
        startAngle: newStart,
      );
    }

    return object;
  }

  /// Inverts [object] horizontally across [pivot] (mirror left-to-right).
  static CanvasObject flipHorizontal(CanvasObject object, [Offset? pivot]) {
    final Offset p = pivot ?? object.bounds.center;

    if (object is PathObject) {
      return _flipPath(object, pivot: p, flipX: true, flipY: false);
    } else if (object is LineObject) {
      return object.copyWith(
        position: Offset(2.0 * p.dx - object.position.dx, object.position.dy),
        end: Offset(2.0 * p.dx - object.end.dx, object.end.dy),
      );
    } else if (object is RectangleObject) {
      final double newLeft = 2.0 * p.dx - (object.position.dx + object.size.width);
      return object.copyWith(position: Offset(newLeft, object.position.dy));
    } else if (object is CircleObject) {
      final double newCenterX = 2.0 * p.dx - object.position.dx;
      return object.copyWith(position: Offset(newCenterX, object.position.dy));
    } else if (object is ArcObject) {
      final double newLeft = 2.0 * p.dx - (object.position.dx + object.size.width);
      double newStart = (math.pi - object.startAngle - object.sweepAngle) % (2.0 * math.pi);
      if (newStart < 0) newStart += 2.0 * math.pi;

      return object.copyWith(
        position: Offset(newLeft, object.position.dy),
        startAngle: newStart,
      );
    }

    return object;
  }

  /// Rotates [object] by 180 degrees (pi radians) around [pivot].
  static CanvasObject rotate180(CanvasObject object, [Offset? pivot]) {
    final Offset p = pivot ?? object.bounds.center;
    return rotateBy(object, math.pi, p);
  }

  /// Rotates [object] by [angleRadians] around [pivot].
  static CanvasObject rotateBy(CanvasObject object, double angleRadians, [Offset? pivot]) {
    final Offset p = pivot ?? object.bounds.center;
    if (angleRadians == 0.0) return object;

    if (object is PathObject) {
      return _rotatePath(object, angleRadians, p);
    } else if (object is LineObject) {
      return object.copyWith(
        position: _rotatePoint(object.position, p, angleRadians),
        end: _rotatePoint(object.end, p, angleRadians),
      );
    } else if (object is CircleObject) {
      return object.copyWith(
        position: _rotatePoint(object.position, p, angleRadians),
      );
    } else if (object is ArcObject) {
      final double normalized = (angleRadians % (2.0 * math.pi)).abs();
      final bool isRightAngle = (normalized - math.pi / 2.0).abs() < 0.001 ||
          (normalized - 3.0 * math.pi / 2.0).abs() < 0.001;
      final bool isOpposite = (normalized - math.pi).abs() < 0.001;
      final Offset newCenter = _rotatePoint(object.bounds.center, p, angleRadians);

      if (isRightAngle) {
        // Swap width and height so 360-degree ellipses rotate cleanly
        final double newWidth = object.size.height;
        final double newHeight = object.size.width;
        double newStart = (object.startAngle + angleRadians) % (2.0 * math.pi);
        if (newStart < 0) newStart += 2.0 * math.pi;

        return object.copyWith(
          position: Offset(
            newCenter.dx - newWidth / 2.0,
            newCenter.dy - newHeight / 2.0,
          ),
          size: Size(newWidth, newHeight),
          startAngle: newStart,
        );
      } else if (isOpposite) {
        double newStart = (object.startAngle + math.pi) % (2.0 * math.pi);
        if (newStart < 0) newStart += 2.0 * math.pi;

        return object.copyWith(
          position: Offset(
            newCenter.dx - object.size.width / 2.0,
            newCenter.dy - object.size.height / 2.0,
          ),
          startAngle: newStart,
        );
      } else {
        // For arbitrary angles, promote ArcObject to PathObject to allow diagonal tilt
        final pathObj = CurveMorphEngine.convertArcToPath(object);
        return _rotatePath(pathObj, angleRadians, p);
      }
    } else if (object is RectangleObject) {
      // Check for exact 90 deg / 180 deg / 270 deg rotations
      final double normalized = (angleRadians % (2.0 * math.pi)).abs();
      final bool isRightAngle = (normalized - math.pi / 2.0).abs() < 0.001 ||
          (normalized - 3.0 * math.pi / 2.0).abs() < 0.001;
      final bool isOpposite = (normalized - math.pi).abs() < 0.001;

      final Offset newCenter = _rotatePoint(object.bounds.center, p, angleRadians);

      if (isRightAngle) {
        // Swap width and height for clean 90-degree rotated rectangle
        final double newWidth = object.size.height;
        final double newHeight = object.size.width;
        return object.copyWith(
          position: Offset(newCenter.dx - newWidth / 2.0, newCenter.dy - newHeight / 2.0),
          size: Size(newWidth, newHeight),
        );
      } else if (isOpposite) {
        return object.copyWith(
          position: Offset(
            newCenter.dx - object.size.width / 2.0,
            newCenter.dy - object.size.height / 2.0,
          ),
        );
      } else {
        // For arbitrary angles, promote rectangle to a 4-point PathObject
        final pathObj = _rectangleToPath(object);
        return _rotatePath(pathObj, angleRadians, p);
      }
    }

    return object;
  }

  /// Transforms a group of [objects] around their shared centroid.
  static List<CanvasObject> transformGroup({
    required List<CanvasObject> objects,
    required CanvasObject Function(CanvasObject obj, Offset groupCentroid) transformFn,
  }) {
    if (objects.isEmpty) return const [];
    final Offset centroid = calculateCentroid(objects);
    return objects.map((obj) => transformFn(obj, centroid)).toList();
  }

  static PathObject _flipPath(
    PathObject pathObj, {
    required Offset pivot,
    required bool flipX,
    required bool flipY,
  }) {
    Offset mapPoint(Offset pt) {
      final double x = flipX ? 2.0 * pivot.dx - pt.dx : pt.dx;
      final double y = flipY ? 2.0 * pivot.dy - pt.dy : pt.dy;
      return Offset(x, y);
    }

    final List<PathCommand>? newCommands = pathObj.commands != null
        ? pathObj.commands!.map((c) => c.mapPoints(mapPoint)).toList()
        : null;

    final Matrix4 m = Matrix4.identity()
      ..translate(pivot.dx, pivot.dy, 0.0)
      ..scale(flipX ? -1.0 : 1.0, flipY ? -1.0 : 1.0, 1.0)
      ..translate(-pivot.dx, -pivot.dy, 0.0);

    final Path transformedPath = pathObj.path.transform(m.storage);

    return pathObj.copyWith(
      position: transformedPath.getBounds().topLeft,
      path: transformedPath,
      commands: newCommands,
    );
  }

  static PathObject _rotatePath(PathObject pathObj, double angle, Offset pivot) {
    Offset mapPoint(Offset pt) => _rotatePoint(pt, pivot, angle);

    final List<PathCommand>? newCommands = pathObj.commands != null
        ? pathObj.commands!.map((c) => c.mapPoints(mapPoint)).toList()
        : null;

    final Matrix4 m = Matrix4.identity()
      ..translate(pivot.dx, pivot.dy, 0.0)
      ..rotateZ(angle)
      ..translate(-pivot.dx, -pivot.dy, 0.0);

    final Path transformedPath = pathObj.path.transform(m.storage);

    return pathObj.copyWith(
      position: transformedPath.getBounds().topLeft,
      path: transformedPath,
      commands: newCommands,
    );
  }

  static PathObject _rectangleToPath(RectangleObject rect) {
    final Rect r = Rect.fromLTWH(
      rect.position.dx,
      rect.position.dy,
      rect.size.width,
      rect.size.height,
    );
    final List<PathCommand> commands = [
      PathCommand.moveTo(r.left, r.top),
      PathCommand.lineTo(r.right, r.top),
      PathCommand.lineTo(r.right, r.bottom),
      PathCommand.lineTo(r.left, r.bottom),
      PathCommand.close(),
    ];
    final Path path = PathCommands.toPath(commands);
    return PathObject(
      id: rect.id,
      position: r.topLeft,
      path: path,
      commands: commands,
      paintConfig: rect.paintConfig,
    );
  }

  static Offset _rotatePoint(Offset point, Offset pivot, double angle) {
    final double cosTheta = math.cos(angle);
    final double sinTheta = math.sin(angle);
    final double dx = point.dx - pivot.dx;
    final double dy = point.dy - pivot.dy;
    return Offset(
      pivot.dx + (dx * cosTheta - dy * sinTheta),
      pivot.dy + (dx * sinTheta + dy * cosTheta),
    );
  }
}

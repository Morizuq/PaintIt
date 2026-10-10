import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';

/// Pure domain service calculating geometric transformations when resizing shapes.
class ShapeResizer {
  const ShapeResizer._();

  /// Calculates a resized version of [original] given an active [handle]
  /// and the pointer's current [currentPoint] in world coordinates.
  static CanvasObject resize({
    required CanvasObject original,
    required ResizeHandle handle,
    required Offset currentPoint,
  }) {
    if (original is RectangleObject) {
      return _resizeRectangle(original, handle, currentPoint);
    } else if (original is CircleObject) {
      return _resizeCircle(original, handle, currentPoint);
    } else if (original is ArcObject) {
      return _resizeArc(original, handle, currentPoint);
    } else if (original is PathObject) {
      return _resizePath(original, handle, currentPoint);
    } else if (original is LineObject) {
      return _resizeLine(original, handle, currentPoint);
    }
    return original;
  }

  /// Proportionally scales all [objects] within their collective [initialGroupBounds]
  /// anchored to the opposite corner of the dragged [handle].
  static List<CanvasObject> resizeGroup({
    required List<CanvasObject> objects,
    required Rect initialGroupBounds,
    required ResizeHandle handle,
    required Offset currentPoint,
    bool proportional = true,
  }) {
    if (objects.isEmpty ||
        initialGroupBounds.width < 1.0 ||
        initialGroupBounds.height < 1.0) {
      return objects;
    }

    final Offset anchor = handle.getAnchor(initialGroupBounds);

    double newWidth = (currentPoint.dx - anchor.dx).abs();
    double newHeight = (currentPoint.dy - anchor.dy).abs();

    if (proportional) {
      final double scaleFactor = math.max(
        0.05,
        math.max(
          newWidth / initialGroupBounds.width,
          newHeight / initialGroupBounds.height,
        ),
      );
      newWidth = math.max(8.0, initialGroupBounds.width * scaleFactor);
      newHeight = math.max(8.0, initialGroupBounds.height * scaleFactor);
    } else {
      newWidth = math.max(8.0, newWidth);
      newHeight = math.max(8.0, newHeight);
    }

    final double scaleX = newWidth / initialGroupBounds.width;
    final double scaleY = newHeight / initialGroupBounds.height;

    final Matrix4 matrix = Matrix4.identity()
      ..translateByDouble(anchor.dx, anchor.dy, 0.0, 1.0)
      ..scaleByDouble(scaleX, scaleY, 1.0, 1.0)
      ..translateByDouble(-anchor.dx, -anchor.dy, 0.0, 1.0);

    return objects
        .map((obj) => _scaleObject(obj, anchor, scaleX, scaleY, matrix))
        .toList();
  }

  static CanvasObject _scaleObject(
    CanvasObject obj,
    Offset anchor,
    double scaleX,
    double scaleY,
    Matrix4 matrix,
  ) {
    if (obj is RectangleObject) {
      final Offset newPos = Offset(
        anchor.dx + scaleX * (obj.position.dx - anchor.dx),
        anchor.dy + scaleY * (obj.position.dy - anchor.dy),
      );
      return obj.copyWith(
        position: newPos,
        size: Size(
          math.max(2.0, obj.size.width * scaleX),
          math.max(2.0, obj.size.height * scaleY),
        ),
      );
    } else if (obj is CircleObject) {
      final Offset newCenter = Offset(
        anchor.dx + scaleX * (obj.position.dx - anchor.dx),
        anchor.dy + scaleY * (obj.position.dy - anchor.dy),
      );
      final double radiusScale =
          (scaleX == scaleY) ? scaleX : math.sqrt(scaleX * scaleY);
      return obj.copyWith(
        position: newCenter,
        radius: math.max(2.0, obj.radius * radiusScale),
      );
    } else if (obj is ArcObject) {
      final Offset newPos = Offset(
        anchor.dx + scaleX * (obj.position.dx - anchor.dx),
        anchor.dy + scaleY * (obj.position.dy - anchor.dy),
      );
      return obj.copyWith(
        position: newPos,
        size: Size(
          math.max(2.0, obj.size.width * scaleX),
          math.max(2.0, obj.size.height * scaleY),
        ),
      );
    } else if (obj is LineObject) {
      final Offset newStart = Offset(
        anchor.dx + scaleX * (obj.position.dx - anchor.dx),
        anchor.dy + scaleY * (obj.position.dy - anchor.dy),
      );
      final Offset newEnd = Offset(
        anchor.dx + scaleX * (obj.end.dx - anchor.dx),
        anchor.dy + scaleY * (obj.end.dy - anchor.dy),
      );
      return obj.copyWith(position: newStart, end: newEnd);
    } else if (obj is PathObject) {
      final Path transformedPath = obj.path.transform(matrix.storage);
      final List<PathCommand>? newCommands = obj.commands?.map((c) {
        return c.mapPoints((pt) => Offset(
              anchor.dx + scaleX * (pt.dx - anchor.dx),
              anchor.dy + scaleY * (pt.dy - anchor.dy),
            ));
      }).toList();
      return obj.copyWith(
        position: transformedPath.getBounds().topLeft,
        path: transformedPath,
        commands: newCommands,
      );
    }
    return obj;
  }

  static RectangleObject _resizeRectangle(
    RectangleObject rect,
    ResizeHandle handle,
    Offset currentPoint,
  ) {
    final Rect contentRect = Rect.fromLTWH(
      rect.position.dx,
      rect.position.dy,
      rect.size.width,
      rect.size.height,
    );
    final Offset anchor = handle.getAnchor(contentRect);

    final double left = math.min(anchor.dx, currentPoint.dx);
    final double right = math.max(anchor.dx, currentPoint.dx);
    final double top = math.min(anchor.dy, currentPoint.dy);
    final double bottom = math.max(anchor.dy, currentPoint.dy);

    // Enforce minimum dimension of 4.0px to prevent zero/negative size assertions
    final double width = math.max(4.0, right - left);
    final double height = math.max(4.0, bottom - top);

    return rect.copyWith(
      position: Offset(left, top),
      size: Size(width, height),
    );
  }

  static CircleObject _resizeCircle(
    CircleObject circle,
    ResizeHandle handle,
    Offset currentPoint,
  ) {
    final Rect contentRect = Rect.fromCircle(
      center: circle.position,
      radius: circle.radius,
    );
    final Offset anchor = handle.getAnchor(contentRect);

    // Scaling anchored to opposite corner of bounding box
    final Offset newCenter = Offset(
      (anchor.dx + currentPoint.dx) / 2.0,
      (anchor.dy + currentPoint.dy) / 2.0,
    );

    // Diagonal of a square with side 2R is 2R * sqrt(2)
    // Distance from anchor to corner is 2R * sqrt(2)
    final double distance = (currentPoint - anchor).distance;
    final double radius = math.max(2.0, distance / (2.0 * math.sqrt(2)));

    return circle.copyWith(
      position: newCenter,
      radius: radius,
    );
  }

  static PathObject _resizePath(
    PathObject pathObj,
    ResizeHandle handle,
    Offset currentPoint,
  ) {
    final Rect initialBounds = pathObj.bounds;
    if (initialBounds.width < 1.0 || initialBounds.height < 1.0) {
      return pathObj;
    }

    final Offset anchor = handle.getAnchor(initialBounds);

    final double newWidth = math.max(4.0, (currentPoint.dx - anchor.dx).abs());
    final double newHeight = math.max(4.0, (currentPoint.dy - anchor.dy).abs());

    final double scaleX = newWidth / initialBounds.width;
    final double scaleY = newHeight / initialBounds.height;

    final Matrix4 matrix = Matrix4.translationValues(anchor.dx, anchor.dy, 0.0)
      ..multiply(Matrix4.diagonal3Values(scaleX, scaleY, 1.0))
      ..multiply(Matrix4.translationValues(-anchor.dx, -anchor.dy, 0.0));

    final Path transformedPath = pathObj.path.transform(matrix.storage);

    return pathObj.copyWith(
      position: transformedPath.getBounds().topLeft,
      path: transformedPath,
    );
  }

  static LineObject _resizeLine(
    LineObject line,
    ResizeHandle handle,
    Offset currentPoint,
  ) {
    // When resizing a line, update the endpoint closest to the dragged corner handle
    final double distToStart = (currentPoint - line.position).distance;
    final double distToEnd = (currentPoint - line.end).distance;

    if (distToStart < distToEnd) {
      return line.copyWith(position: currentPoint);
    } else {
      return line.copyWith(end: currentPoint);
    }
  }

  static ArcObject _resizeArc(
    ArcObject arc,
    ResizeHandle handle,
    Offset currentPoint,
  ) {
    final Rect contentRect = Rect.fromLTWH(
      arc.position.dx,
      arc.position.dy,
      arc.size.width,
      arc.size.height,
    );
    final Offset anchor = handle.getAnchor(contentRect);

    final double left = math.min(anchor.dx, currentPoint.dx);
    final double right = math.max(anchor.dx, currentPoint.dx);
    final double top = math.min(anchor.dy, currentPoint.dy);
    final double bottom = math.max(anchor.dy, currentPoint.dy);

    final double width = math.max(4.0, right - left);
    final double height = math.max(4.0, bottom - top);

    return arc.copyWith(
      position: Offset(left, top),
      size: Size(width, height),
    );
  }
}

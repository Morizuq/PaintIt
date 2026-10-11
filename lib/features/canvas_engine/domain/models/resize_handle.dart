import 'dart:math' as math;
import 'package:flutter/material.dart';

/// The 4 corner handles of a selection bounding box.
enum ResizeHandle {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight;

  /// Returns the coordinate of this handle on the given [bounds].
  Offset getCorner(Rect bounds) {
    switch (this) {
      case ResizeHandle.topLeft:
        return bounds.topLeft;
      case ResizeHandle.topRight:
        return bounds.topRight;
      case ResizeHandle.bottomLeft:
        return bounds.bottomLeft;
      case ResizeHandle.bottomRight:
        return bounds.bottomRight;
    }
  }

  /// Returns the opposite corner that remains fixed (anchored) during resize.
  Offset getAnchor(Rect bounds) {
    switch (this) {
      case ResizeHandle.topLeft:
        return bounds.bottomRight;
      case ResizeHandle.topRight:
        return bounds.bottomLeft;
      case ResizeHandle.bottomLeft:
        return bounds.topRight;
      case ResizeHandle.bottomRight:
        return bounds.topLeft;
    }
  }

  /// Hit-tests all 4 corner handles against [worldPoint] within [tolerance].
  ///
  /// For points falling inside [bounds], the effective hit tolerance is clamped
  /// to 35% of the object's dimensions (or strictly 0 for small bounding boxes)
  /// to prevent handle hit zones from engulfing the interior body and suffocating
  /// move/drag gestures.
  static ResizeHandle? hitTest(
    Rect bounds,
    Offset worldPoint,
    double tolerance, {
    double minScreenDimension = 32.0,
    double zoomScale = 1.0,
  }) {
    final bool isInside = bounds.contains(worldPoint);
    final double screenMinDim =
        math.min(bounds.width, bounds.height) * zoomScale;

    // If the click is inside the bounds of a small object, the interior is reserved
    // for translation/moving. Corner handles can only be grabbed from the outside.
    if (isInside && screenMinDim < minScreenDimension) {
      return null;
    }

    final double effectiveTolerance = isInside
        ? math.min(tolerance, math.min(bounds.width, bounds.height) * 0.35)
        : tolerance;

    for (final handle in ResizeHandle.values) {
      final corner = handle.getCorner(bounds);
      if ((corner - worldPoint).distance <= effectiveTolerance) {
        return handle;
      }
    }
    return null;
  }
}

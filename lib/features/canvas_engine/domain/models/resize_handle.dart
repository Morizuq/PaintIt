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
  static ResizeHandle? hitTest(Rect bounds, Offset worldPoint, double tolerance) {
    for (final handle in ResizeHandle.values) {
      final corner = handle.getCorner(bounds);
      if ((corner - worldPoint).distance <= tolerance) {
        return handle;
      }
    }
    return null;
  }
}

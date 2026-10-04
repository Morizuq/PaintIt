import 'package:flutter/material.dart';

class CanvasViewport {
  final Offset position;
  final double zoomScale;

  const CanvasViewport({
    this.position = Offset.zero,
    this.zoomScale = 1.0,
  }) : assert(
         zoomScale >= 0.05 && zoomScale <= 20.0,
         'zoomScale must be between 0.05 and 20.0',
       );

  CanvasViewport copyWith({
    Offset? position,
    double? zoomScale,
  }) {
    return CanvasViewport(
      position: position ?? this.position,
      zoomScale: zoomScale ?? this.zoomScale,
    );
  }

  Offset screenToWorld(Offset screenPoint) {
    return (screenPoint - position) / zoomScale;
  }

  Offset worldToScreen(Offset worldPoint) {
    return worldPoint * zoomScale + position;
  }

  /// Calculates the visible rectangle in world space given the screen [size].
  Rect getVisibleWorldRect(Size size) {
    if (size.isEmpty) return Rect.zero;
    final Offset topLeft = screenToWorld(Offset.zero);
    final Offset bottomRight = screenToWorld(Offset(size.width, size.height));
    return Rect.fromPoints(topLeft, bottomRight);
  }

  /// Calculates a new viewport that frames [targetBounds] within [screenSize] with [padding].
  static CanvasViewport fitToRect({
    required Rect targetBounds,
    required Size screenSize,
    EdgeInsets padding = const EdgeInsets.all(80.0),
    double minZoom = 0.1,
    double maxZoom = 4.0,
  }) {
    if (targetBounds.isEmpty || screenSize.isEmpty) {
      return const CanvasViewport(position: Offset.zero, zoomScale: 1.0);
    }

    final double availWidth =
        (screenSize.width - padding.horizontal).clamp(50.0, double.infinity);
    final double availHeight =
        (screenSize.height - padding.vertical).clamp(50.0, double.infinity);

    final double width = targetBounds.width > 0 ? targetBounds.width : 50.0;
    final double height = targetBounds.height > 0 ? targetBounds.height : 50.0;

    final double scaleX = availWidth / width;
    final double scaleY = availHeight / height;
    final double targetScale = (scaleX < scaleY ? scaleX : scaleY).clamp(minZoom, maxZoom);

    final Offset screenCenter = Offset(screenSize.width / 2, screenSize.height / 2);
    final Offset targetCenter = targetBounds.center;
    final Offset newPosition = screenCenter - (targetCenter * targetScale);

    return CanvasViewport(
      position: newPosition,
      zoomScale: targetScale,
    );
  }

  /// Centers the viewport on [worldPoint] while preserving or setting [zoomScale].
  CanvasViewport centerOnPoint(Offset worldPoint, Size screenSize, {double? zoom}) {
    final double targetZoom = zoom ?? zoomScale;
    final Offset screenCenter = Offset(screenSize.width / 2, screenSize.height / 2);
    final Offset newPosition = screenCenter - (worldPoint * targetZoom);
    return CanvasViewport(position: newPosition, zoomScale: targetZoom);
  }

  @override
  bool operator ==(Object other) {
    return other is CanvasViewport &&
        other.position == position &&
        other.zoomScale == zoomScale;
  }

  @override
  int get hashCode => Object.hash(position, zoomScale);
}
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Renders transient interaction overlays (draft previews, selection boxes, corner handles)
/// without repainting the persistent scene geometry or the grid.
class OverlayPainter extends CustomPainter {
  final CanvasScene scene;
  final CanvasObject? draftObject;
  final Color selectionColor;

  const OverlayPainter({
    required this.scene,
    this.draftObject,
    this.selectionColor = const Color(0xFFB9FF66),
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(scene.viewport.position.dx, scene.viewport.position.dy);
    canvas.scale(scene.viewport.zoomScale);

    // 1. Render transient draft preview during creation gestures
    if (draftObject != null) {
      draftObject!.render(canvas, draftObject!.paintConfig);
    }

    // 2. Render selection bounding boxes and handles
    if (scene.selectedIds.isNotEmpty) {
      final double handleRadius = 4.0 / scene.viewport.zoomScale;
      final double strokeWidth = 1.5 / scene.viewport.zoomScale;

      final Paint boxPaint = Paint()
        ..color = selectionColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      final Paint handleFill = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;

      final Paint handleStroke = Paint()
        ..color = selectionColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      for (final obj in scene.objects) {
        if (scene.selectedIds.contains(obj.id)) {
          final CanvasObject targetObj =
              (draftObject != null && draftObject!.id == obj.id)
                  ? draftObject!
                  : obj;
          final Rect bounds = targetObj.bounds;

          // Draw selection outline
          canvas.drawRect(bounds, boxPaint);

          // Draw 4 corner handles
          final List<Offset> corners = [
            bounds.topLeft,
            bounds.topRight,
            bounds.bottomLeft,
            bounds.bottomRight,
          ];

          for (final corner in corners) {
            canvas.drawCircle(corner, handleRadius, handleFill);
            canvas.drawCircle(corner, handleRadius, handleStroke);
          }
        }
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(OverlayPainter oldDelegate) {
    return oldDelegate.scene != scene ||
        oldDelegate.draftObject != draftObject ||
        oldDelegate.selectionColor != selectionColor;
  }
}

import 'package:flutter/material.dart';

import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interaction tool for dragging and panning the viewport around the infinite scene.
class HandTool implements CanvasTool {
  @override
  String get name => 'Hand';

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    // Panning is handled primarily in screen coordinates by GestureSurface.
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {}

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {}

  @override
  void onCancel(CanvasToolContext context) {}
}

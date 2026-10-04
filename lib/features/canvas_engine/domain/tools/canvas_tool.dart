
import 'package:flutter/material.dart';

import 'canvas_tool_context.dart';

/// Strategy interface representing an interactive canvas tool (e.g. Select, Rectangle, Pen).
abstract class CanvasTool {
  /// The unique human-readable name of the tool.
  String get name;

  /// Called when a pointer contacts the canvas at [worldPoint].
  void onPointerDown(Offset worldPoint, CanvasToolContext context);

  /// Called when a pointer moves across the canvas at [worldPoint].
  void onPointerMove(Offset worldPoint, CanvasToolContext context);

  /// Called when a pointer is lifted from the canvas at [worldPoint].
  void onPointerUp(Offset worldPoint, CanvasToolContext context);

  /// Called when an ongoing tool operation is canceled.
  void onCancel(CanvasToolContext context);
}
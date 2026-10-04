import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive tool for creating Rectangle objects via drag-to-preview gestures.
class RectangleTool implements CanvasTool {
  final PaintConfig paintConfig;

  RectangleTool({this.paintConfig = const PaintConfig()});

  @override
  String get name => 'Rectangle';

  Offset? _startPoint;

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _startPoint = worldPoint;
    context.setDraftObject(
      RectangleObject(
        id: 'draft_rect',
        position: worldPoint,
        size: const Size(1, 1),
        paintConfig: paintConfig,
      ),
    );
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_startPoint == null) return;

    final double left = math.min(_startPoint!.dx, worldPoint.dx);
    final double top = math.min(_startPoint!.dy, worldPoint.dy);
    final double width = (worldPoint.dx - _startPoint!.dx).abs();
    final double height = (worldPoint.dy - _startPoint!.dy).abs();

    context.setDraftObject(
      RectangleObject(
        id: 'draft_rect',
        position: Offset(left, top),
        size: Size(width <= 0 ? 1 : width, height <= 0 ? 1 : height),
        paintConfig: paintConfig,
      ),
    );
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    if (_startPoint != null) {
      final double left = math.min(_startPoint!.dx, worldPoint.dx);
      final double top = math.min(_startPoint!.dy, worldPoint.dy);
      final double width = (worldPoint.dx - _startPoint!.dx).abs();
      final double height = (worldPoint.dy - _startPoint!.dy).abs();

      context.setDraftObject(null);

      // Only commit if the user dragged a visible shape
      if (width >= 3.0 && height >= 3.0) {
        final newObject = RectangleObject(
          id: 'rect_${DateTime.now().microsecondsSinceEpoch}',
          position: Offset(left, top),
          size: Size(width, height),
          paintConfig: paintConfig,
        );

        context.executeCommand(AddObjectCommand(object: newObject));
        context.setSelectedIds({newObject.id});
      }
    }

    _startPoint = null;
  }

  @override
  void onCancel(CanvasToolContext context) {
    _startPoint = null;
    context.setDraftObject(null);
  }
}

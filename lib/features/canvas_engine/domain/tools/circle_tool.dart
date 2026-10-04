import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive tool for creating Circle objects via drag-to-preview gestures.
class CircleTool implements CanvasTool {
  final PaintConfig paintConfig;

  CircleTool({this.paintConfig = const PaintConfig()});

  @override
  String get name => 'Circle';

  Offset? _centerPoint;

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _centerPoint = worldPoint;
    context.setDraftObject(
      CircleObject(
        id: 'draft_circle',
        position: worldPoint,
        radius: 1.0,
        paintConfig: paintConfig,
      ),
    );
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_centerPoint == null) return;

    final double radius = (worldPoint - _centerPoint!).distance;

    context.setDraftObject(
      CircleObject(
        id: 'draft_circle',
        position: _centerPoint!,
        radius: radius <= 0 ? 1.0 : radius,
        paintConfig: paintConfig,
      ),
    );
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    if (_centerPoint != null) {
      final double radius = (worldPoint - _centerPoint!).distance;
      context.setDraftObject(null);

      if (radius >= 3.0) {
        final newCircle = CircleObject(
          id: 'circle_${DateTime.now().microsecondsSinceEpoch}',
          position: _centerPoint!,
          radius: radius,
          paintConfig: paintConfig,
        );

        context.executeCommand(AddObjectCommand(object: newCircle));
        context.setSelectedIds({newCircle.id});
      }
    }

    _centerPoint = null;
  }

  @override
  void onCancel(CanvasToolContext context) {
    _centerPoint = null;
    context.setDraftObject(null);
  }
}

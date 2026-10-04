import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive tool for creating straight Line primitives via click-and-drag gestures.
class LineTool implements CanvasTool {
  final PaintConfig paintConfig;

  LineTool({
    this.paintConfig = const PaintConfig(
      paintingStyle: PaintingStyle.stroke,
      strokeWidth: 2.0,
    ),
  });

  @override
  String get name => 'Line';

  Offset? _startPoint;

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _startPoint = worldPoint;
    context.setDraftObject(
      LineObject(
        id: 'draft_line',
        position: worldPoint,
        end: worldPoint,
        paintConfig: paintConfig.copyWith(paintingStyle: PaintingStyle.stroke),
      ),
    );
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_startPoint == null) return;

    context.setDraftObject(
      LineObject(
        id: 'draft_line',
        position: _startPoint!,
        end: worldPoint,
        paintConfig: paintConfig.copyWith(paintingStyle: PaintingStyle.stroke),
      ),
    );
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    if (_startPoint != null) {
      final double distance = (worldPoint - _startPoint!).distance;
      context.setDraftObject(null);

      // Only commit if the user dragged at least 3px
      if (distance >= 3.0) {
        final newObject = LineObject(
          id: 'line_${DateTime.now().microsecondsSinceEpoch}',
          position: _startPoint!,
          end: worldPoint,
          paintConfig: paintConfig.copyWith(paintingStyle: PaintingStyle.stroke),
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

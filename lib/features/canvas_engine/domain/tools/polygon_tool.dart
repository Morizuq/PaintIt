import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive tool for clicking vertices to trace custom polygons and vector logos.
class PolygonTool implements CanvasTool {
  @override
  String get name => 'Polygon / Pen';

  final List<Offset> _vertices = [];

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    final double zoom =
        context.currentScene.viewport.zoomScale.clamp(0.05, 20.0);
    final double snapRadius = 14.0 / zoom;

    // 1. If we have at least 3 points and clicked near the start, close the polygon
    if (_vertices.length >= 3 &&
        (_vertices.first - worldPoint).distance <= snapRadius) {
      _commitPolygon(context);
      return;
    }

    // 2. Otherwise add vertex
    _vertices.add(worldPoint);
    _updateDraft(context, worldPoint);
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_vertices.isEmpty) return;
    _updateDraft(context, worldPoint);
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    // Vertices are added on pointer down for crisp click-to-place UX
  }

  @override
  void onCancel(CanvasToolContext context) {
    _reset(context);
  }

  void _updateDraft(CanvasToolContext context, Offset currentPoint) {
    if (_vertices.isEmpty) return;

    final Path draftPath = Path();
    draftPath.moveTo(_vertices.first.dx, _vertices.first.dy);

    for (int i = 1; i < _vertices.length; i++) {
      draftPath.lineTo(_vertices[i].dx, _vertices[i].dy);
    }
    // Rubber-band to current cursor
    draftPath.lineTo(currentPoint.dx, currentPoint.dy);

    final draft = PathObject(
      id: 'draft_polygon',
      position: draftPath.getBounds().topLeft,
      path: draftPath,
      paintConfig: const PaintConfig(
        color: Color(0xFFB9FF66),
        paintingStyle: PaintingStyle.stroke,
        strokeWidth: 2.0,
      ),
    );

    context.setDraftObject(draft);
  }

  void _commitPolygon(CanvasToolContext context) {
    if (_vertices.length < 3) {
      _reset(context);
      return;
    }

    final Path closedPath = Path();
    closedPath.moveTo(_vertices.first.dx, _vertices.first.dy);
    for (int i = 1; i < _vertices.length; i++) {
      closedPath.lineTo(_vertices[i].dx, _vertices[i].dy);
    }
    closedPath.close();

    final String id = 'polygon_${DateTime.now().millisecondsSinceEpoch % 10000}';
    final pathObject = PathObject(
      id: id,
      position: closedPath.getBounds().topLeft,
      path: closedPath,
      paintConfig: const PaintConfig(
        color: Color(0xFFEA3338), // Dynamic red accent
        paintingStyle: PaintingStyle.fill,
        strokeWidth: 2.0,
      ),
    );

    context.executeCommand(AddObjectCommand(object: pathObject));
    context.setSelectedIds({id});
    _reset(context);
  }

  void _reset(CanvasToolContext context) {
    _vertices.clear();
    context.setDraftObject(null);
  }
}

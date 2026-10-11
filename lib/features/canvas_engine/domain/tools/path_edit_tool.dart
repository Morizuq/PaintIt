import 'dart:ui';

import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive vector sculpting tool for directly manipulating anchor points
/// and Bézier control handles of a [PathObject] on the canvas.
class PathEditTool implements CanvasTool {
  @override
  String get name => 'Vector Edit';

  final String targetObjectId;

  PathNode? _activeNode;
  PathObject? _initialObject;
  PathObject? _currentDraft;
  bool _hasMoved = false;

  PathEditTool({required this.targetObjectId});

  PathNode? get activeNode => _activeNode;

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _activeNode = null;
    _initialObject = null;
    _currentDraft = null;
    _hasMoved = false;

    final target = _resolveTarget(context);
    if (target == null) return;

    final double zoom = context.currentScene.viewport.zoomScale.clamp(0.05, 20.0);
    final double hitRadius = 14.0 / zoom;

    final nodes = PathNodeEngine.extractNodes(target);
    final hit = PathNodeEngine.hitTestNode(nodes, worldPoint, hitRadius);

    if (hit != null) {
      _activeNode = hit;
      _initialObject = target;
      _currentDraft = target;
      context.setDraftObject(target);
    }
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_activeNode == null || _initialObject == null) return;

    _hasMoved = true;
    final baseObj = _currentDraft ?? _initialObject!;
    final updated = PathNodeEngine.updateNodePosition(
      baseObj,
      _activeNode!,
      worldPoint,
      moveAssociatedHandles: _activeNode!.isAnchor,
    );

    // Update activeNode position for continuous relative drag
    _activeNode = _activeNode!.copyWith(position: worldPoint);
    _currentDraft = updated;
    context.setDraftObject(updated);
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    if (_hasMoved && _initialObject != null && _currentDraft != null) {
      context.executeCommand(
        UpdateObjectCommand(
          oldObject: _initialObject!,
          newObject: _currentDraft!,
        ),
      );
    }

    context.setDraftObject(null);
    _activeNode = null;
    _initialObject = null;
    _currentDraft = null;
    _hasMoved = false;
  }

  @override
  void onCancel(CanvasToolContext context) {
    context.setDraftObject(null);
    _activeNode = null;
    _initialObject = null;
    _currentDraft = null;
    _hasMoved = false;
  }

  PathObject? _resolveTarget(CanvasToolContext context) {
    for (final obj in context.currentScene.objects) {
      if (obj.id == targetObjectId && obj is PathObject) {
        return obj;
      }
    }
    return null;
  }
}

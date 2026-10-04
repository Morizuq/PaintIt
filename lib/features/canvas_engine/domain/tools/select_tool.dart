import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/commands/move_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';
import 'package:paintit/features/canvas_engine/domain/models/shape_resizer.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive tool for selecting, translating, and resizing objects on the canvas.
class SelectTool implements CanvasTool {
  @override
  String get name => 'Select';

  Offset? _dragStartWorld;
  Map<String, Offset>? _initialPositions;
  bool _hasMoved = false;

  ResizeHandle? _activeHandle;
  CanvasObject? _initialResizingObject;

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _dragStartWorld = worldPoint;
    _hasMoved = false;
    _activeHandle = null;
    _initialResizingObject = null;

    final CanvasObject? selected = context.currentScene.selectedObject;

    // 1. If an object is already selected, check if user clicked a corner handle
    if (selected != null) {
      final double zoom = context.currentScene.viewport.zoomScale.clamp(0.05, 20.0);
      final double handleHitRadius = 14.0 / zoom;
      final ResizeHandle? handle =
          ResizeHandle.hitTest(selected.bounds, worldPoint, handleHitRadius);

      if (handle != null) {
        _activeHandle = handle;
        _initialResizingObject = selected;
        return;
      }
    }

    // 2. Otherwise check for object selection or translation
    final CanvasObject? hit = context.currentScene.findTopmostObjectAt(worldPoint);

    if (hit != null) {
      if (!context.currentScene.selectedIds.contains(hit.id)) {
        context.setSelectedIds({hit.id});
      }

      _initialPositions = {
        for (final obj in context.currentScene.objects)
          if (context.currentScene.selectedIds.contains(obj.id) || obj.id == hit.id)
            obj.id: obj.position,
      };
    } else {
      context.setSelectedIds({});
      _initialPositions = null;
    }
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_dragStartWorld == null) return;

    // Resizing mode
    if (_activeHandle != null && _initialResizingObject != null) {
      _hasMoved = true;
      final CanvasObject resized = ShapeResizer.resize(
        original: _initialResizingObject!,
        handle: _activeHandle!,
        currentPoint: worldPoint,
      );
      context.setDraftObject(resized);
      return;
    }

    // Translating / Moving mode
    if (_initialPositions == null) return;

    final Offset delta = worldPoint - _dragStartWorld!;

    if (!_hasMoved && delta.distance < 1.5) return;
    _hasMoved = true;

    final CanvasObject? selected = context.currentScene.selectedObject;
    if (selected != null && _initialPositions!.containsKey(selected.id)) {
      final CanvasObject draft =
          selected.copyWithPosition(_initialPositions![selected.id]! + delta);
      context.setDraftObject(draft);
    }
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    // 1. Handle commit for resizing
    if (_hasMoved && _activeHandle != null && _initialResizingObject != null) {
      final CanvasObject resized = ShapeResizer.resize(
        original: _initialResizingObject!,
        handle: _activeHandle!,
        currentPoint: worldPoint,
      );

      context.executeCommand(
        UpdateObjectCommand(
          oldObject: _initialResizingObject!,
          newObject: resized,
        ),
      );
    }
    // 2. Handle commit for moving
    else if (_hasMoved && _initialPositions != null && _dragStartWorld != null) {
      final Offset delta = worldPoint - _dragStartWorld!;

      if (delta != Offset.zero) {
        final Map<String, Offset> newPositions = {
          for (final entry in _initialPositions!.entries)
            entry.key: entry.value + delta,
        };

        context.executeCommand(
          MoveObjectsCommand(
            oldPositions: _initialPositions!,
            newPositions: newPositions,
          ),
        );
      }
    }

    context.setDraftObject(null);
    _reset();
  }

  @override
  void onCancel(CanvasToolContext context) {
    context.setDraftObject(null);
    _reset();
  }

  void _reset() {
    _dragStartWorld = null;
    _initialPositions = null;
    _hasMoved = false;
    _activeHandle = null;
    _initialResizingObject = null;
  }
}

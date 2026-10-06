import 'package:flutter/services.dart';

import 'package:paintit/features/canvas_engine/domain/commands/move_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';
import 'package:paintit/features/canvas_engine/domain/models/shape_resizer.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive tool for selecting, translating (individually or grouped),
/// and resizing objects on the canvas with Figma-like marquee and Shift-click behaviors.
class SelectTool implements CanvasTool {
  @override
  String get name => 'Select';

  Offset? _dragStartWorld;
  Map<String, Offset>? _initialPositions;
  bool _hasMoved = false;
  bool _isMarquee = false;
  Set<String> _selectionBeforeMarquee = const {};

  ResizeHandle? _activeHandle;
  CanvasObject? _initialResizingObject;

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _dragStartWorld = worldPoint;
    _hasMoved = false;
    _activeHandle = null;
    _initialResizingObject = null;
    _isMarquee = false;
    _selectionBeforeMarquee = const {};

    final CanvasScene scene = context.currentScene;

    // 1. If exactly one object is selected, check if user clicked a corner resize handle
    if (scene.selectedIds.length == 1) {
      final CanvasObject? selected = scene.selectedObject;
      if (selected != null) {
        final double zoom = scene.viewport.zoomScale.clamp(0.05, 20.0);
        final double handleHitRadius = 14.0 / zoom;
        final ResizeHandle? handle =
            ResizeHandle.hitTest(selected.bounds, worldPoint, handleHitRadius);

        if (handle != null) {
          _activeHandle = handle;
          _initialResizingObject = selected;
          return;
        }
      }
    }

    // 2. Check for object hit
    final CanvasObject? hit = scene.findTopmostObjectAt(worldPoint);
    final bool isShift = _isShiftPressed();

    if (hit != null) {
      if (isShift) {
        // Shift-click: toggle membership in selection set
        final updatedIds = Set<String>.from(scene.selectedIds);
        if (updatedIds.contains(hit.id)) {
          updatedIds.remove(hit.id);
        } else {
          updatedIds.add(hit.id);
        }
        context.setSelectedIds(updatedIds);
      } else {
        // Standard click: if clicking an unselected object, isolate it.
        // If clicking an object that is ALREADY part of a multi-selection, preserve the group!
        if (!scene.selectedIds.contains(hit.id)) {
          context.setSelectedIds({hit.id});
        }
      }

      // Record initial positions for all currently selected objects
      final Set<String> activeIds = context.currentScene.selectedIds;
      _initialPositions = {
        for (final obj in context.currentScene.objects)
          if (activeIds.contains(obj.id)) obj.id: obj.position,
      };
    } else {
      // Clicked on empty canvas
      if (!isShift) {
        context.setSelectedIds({});
      }
      _initialPositions = null;
      _isMarquee = true;
      _selectionBeforeMarquee = Set<String>.from(context.currentScene.selectedIds);
    }
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_dragStartWorld == null) return;

    // 1. Resizing mode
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

    // 2. Marquee selection drag mode (Figma-style rubber-band selection)
    if (_isMarquee) {
      _hasMoved = true;
      final Rect marquee = Rect.fromPoints(_dragStartWorld!, worldPoint);
      context.setMarqueeRect(marquee);

      final Set<String> enclosedIds = {
        for (final obj in context.currentScene.objects)
          if (marquee.overlaps(obj.bounds) || marquee.contains(obj.bounds.center))
            obj.id,
      };

      context.setSelectedIds(_selectionBeforeMarquee.union(enclosedIds));
      return;
    }

    // 3. Translating / Moving mode for all selected objects simultaneously
    if (_initialPositions == null || _initialPositions!.isEmpty) return;

    final Offset delta = worldPoint - _dragStartWorld!;
    if (!_hasMoved && delta.distance < 1.5) return;
    _hasMoved = true;

    final List<CanvasObject> drafts = [];
    for (final obj in context.currentScene.objects) {
      final Offset? initialPos = _initialPositions![obj.id];
      if (initialPos != null) {
        drafts.add(obj.copyWithPosition(initialPos + delta));
      }
    }
    context.setDraftObjects(drafts);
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
    // 2. Handle finish for marquee selection
    else if (_isMarquee) {
      context.setMarqueeRect(null);
    }
    // 3. Handle commit for moving all selected objects together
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

    context.setDraftObjects(null);
    _reset();
  }

  @override
  void onCancel(CanvasToolContext context) {
    context.setMarqueeRect(null);
    context.setDraftObjects(null);
    _reset();
  }

  void _reset() {
    _dragStartWorld = null;
    _initialPositions = null;
    _hasMoved = false;
    _isMarquee = false;
    _selectionBeforeMarquee = const {};
    _activeHandle = null;
    _initialResizingObject = null;
  }

  bool _isShiftPressed() {
    try {
      return HardwareKeyboard.instance.isShiftPressed;
    } catch (_) {
      return false;
    }
  }
}

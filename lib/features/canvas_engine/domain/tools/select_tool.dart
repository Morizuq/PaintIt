import 'dart:math' as math;
import 'package:flutter/services.dart';

import 'package:paintit/features/canvas_engine/domain/commands/move_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/transform_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/alignment_guide.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_subpath_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';
import 'package:paintit/features/canvas_engine/domain/models/shape_resizer.dart';
import 'package:paintit/features/canvas_engine/domain/models/snap_alignment_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/transform_engine.dart';
import 'canvas_tool.dart';
import 'canvas_tool_context.dart';

/// Interactive tool for selecting, translating (individually or grouped),
/// resizing, rotating via on-canvas handle, and directly dragging vector nodes on PathObjects.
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
  List<CanvasObject>? _initialGroupObjects;
  Rect? _initialGroupBounds;
  List<CanvasObject>? _currentGroupResizedDrafts;

  PathNode? _activeNode;
  PathObject? _initialNodeObject;
  PathObject? _currentNodeDraft;

  bool _isRotating = false;
  Offset? _rotatePivot;
  double _initialRotateAngle = 0.0;
  CanvasObject? _initialRotateObject;
  CanvasObject? _currentRotateDraft;
  double _currentRotationAngle = 0.0;

  List<AlignmentGuide> _activeGuides = const [];
  Offset? _lastEffectiveDelta;

  bool get isRotating => _isRotating;
  ResizeHandle? get activeHandle => _activeHandle;
  PathNode? get activeNode => _activeNode;
  Offset? get rotatePivot => _rotatePivot;
  double get currentRotationAngle => _currentRotationAngle;
  List<AlignmentGuide> get activeGuides => _activeGuides;

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _dragStartWorld = worldPoint;
    _hasMoved = false;
    _activeHandle = null;
    _initialResizingObject = null;
    _activeNode = null;
    _initialNodeObject = null;
    _currentNodeDraft = null;
    _isRotating = false;
    _rotatePivot = null;
    _initialRotateAngle = 0.0;
    _initialRotateObject = null;
    _currentRotateDraft = null;
    _currentRotationAngle = 0.0;
    _isMarquee = false;
    _selectionBeforeMarquee = const {};

    final CanvasScene scene = context.currentScene;

    // 1. Check if user clicked an anchor node, rotation handle, or corner resize handle
    if (scene.selectedIds.length == 1) {
      final CanvasObject? selected = scene.selectedObject;
      if (selected != null) {
        final double zoom = scene.viewport.zoomScale.clamp(0.05, 20.0);
        final double handleHitRadius = 14.0 / zoom;
        final double screenMinDim =
            math.min(selected.bounds.width, selected.bounds.height) * zoom;
        final bool isSmallObject = screenMinDim < 40.0;
        final bool isBodyHit = selected.hitTest(worldPoint);

        // If the user clicked directly on the body of a small object, prioritize
        // translating/moving it over handle resizing or vector node deforming.
        if (isBodyHit && isSmallObject) {
          // Fall through to Step 2 for immediate object drag/move
        } else {
          // Check if user clicked an anchor node on a PathObject (only on simple primitives <= 8 anchors
          // when sufficiently sized on screen to prevent node hijacking on small vector elements)
          if (!isSmallObject && selected is PathObject) {
            final nodes = PathNodeEngine.extractNodes(selected);
            final anchorCount = nodes.where((n) => n.isAnchor).length;
            if (anchorCount <=
                PathSubpathEngine.kMaxSelectModeAnchorThreshold) {
              final hitNode = PathNodeEngine.hitTestNode(
                nodes,
                worldPoint,
                handleHitRadius,
              );
              if (hitNode != null) {
                _activeNode = hitNode;
                _initialNodeObject = selected;
                _currentNodeDraft = selected;
                return;
              }
            }
          }

          // Check top rotation handle stalk & knob
          final double stalkLength = 22.0 / zoom;
          final Offset rotateKnob = Offset(
            selected.bounds.center.dx,
            selected.bounds.top - stalkLength,
          );
          if ((worldPoint - rotateKnob).distance <= handleHitRadius) {
            _isRotating = true;
            _rotatePivot = selected.bounds.center;
            _initialRotateAngle = math.atan2(
              worldPoint.dy - _rotatePivot!.dy,
              worldPoint.dx - _rotatePivot!.dx,
            );
            _initialRotateObject = selected;
            return;
          }

          final ResizeHandle? handle = ResizeHandle.hitTest(
            selected.bounds,
            worldPoint,
            handleHitRadius,
            minScreenDimension: 32.0,
            zoomScale: zoom,
          );

          if (handle != null) {
            _activeHandle = handle;
            _initialResizingObject = selected;
            return;
          }
        }
      }
    } else if (scene.selectedIds.length > 1) {
      // Check if user clicked a corner resize handle on the unified group bounding box
      final Rect? groupBounds = scene.selectedBounds;
      if (groupBounds != null) {
        final double zoom = scene.viewport.zoomScale.clamp(0.05, 20.0);
        final double handleHitRadius = 14.0 / zoom;

        // If pointer directly hits one of the selected objects inside the group,
        // prioritize moving the multi-selection over corner resizing.
        final CanvasObject? hitObj = scene.findTopmostObjectAt(worldPoint);
        final bool isHitOnSelection =
            hitObj != null && scene.selectedIds.contains(hitObj.id);

        if (!isHitOnSelection) {
          final ResizeHandle? handle = ResizeHandle.hitTest(
            groupBounds,
            worldPoint,
            handleHitRadius,
            minScreenDimension: 32.0,
            zoomScale: zoom,
          );
          if (handle != null) {
            _activeHandle = handle;
            _initialGroupBounds = groupBounds;
            _initialGroupObjects = [
              for (final obj in scene.objects)
                if (scene.selectedIds.contains(obj.id)) obj,
            ];
            return;
          }
        }
      }
    }

    // 2. Check for object hit
    final CanvasObject? hit = scene.findTopmostObjectAt(worldPoint);
    final bool isShift = _isShiftPressed();
    final bool isDirectSelect = _isDirectSelectPressed();

    if (hit != null) {
      final Set<String> groupMembers = scene.getGroupMembers(hit.id);
      if (isShift) {
        // Shift-click: toggle membership of the clicked object or its entire group
        final updatedIds = Set<String>.from(scene.selectedIds);
        if (updatedIds.contains(hit.id)) {
          updatedIds.removeAll(groupMembers);
        } else {
          updatedIds.addAll(groupMembers);
        }
        context.setSelectedIds(updatedIds);
      } else if (isDirectSelect) {
        // Cmd/Ctrl-click: directly select the child object, bypassing the group
        context.setSelectedIds({hit.id});
      } else {
        // Standard click:
        // 1. If clicking an object in an ALREADY selected persistent group,
        //    drill down to select only that individual child object.
        // 2. If clicking an object that is NOT currently selected, select it
        //    (or its entire group if it belongs to a persistent group).
        // 3. If clicking an already selected object in an ad-hoc multi-selection,
        //    retain the multi-selection so dragging moves all items together.
        final bool isEntirePersistentGroupSelected =
            scene.isGrouped(hit.id) &&
            groupMembers.length > 1 &&
            scene.selectedIds.containsAll(groupMembers);

        if (isEntirePersistentGroupSelected) {
          context.setSelectedIds({hit.id});
        } else if (!scene.selectedIds.contains(hit.id)) {
          context.setSelectedIds(groupMembers);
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
      if (!isShift && !isDirectSelect) {
        context.setSelectedIds({});
      }
      _initialPositions = null;
      _isMarquee = true;
      _selectionBeforeMarquee = Set<String>.from(
        context.currentScene.selectedIds,
      );
    }
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_dragStartWorld == null) return;

    // 0. On-canvas rotation handle dragging
    if (_isRotating && _initialRotateObject != null && _rotatePivot != null) {
      _hasMoved = true;
      final double currentRad = math.atan2(
        worldPoint.dy - _rotatePivot!.dy,
        worldPoint.dx - _rotatePivot!.dx,
      );
      double deltaRad = currentRad - _initialRotateAngle;

      // Magnetic snapping to 45 degree increments
      double deg = deltaRad * 180.0 / math.pi;
      deg = deg % 360.0;
      if (deg < 0) deg += 360.0;
      for (int step = 0; step < 360; step += 45) {
        if ((deg - step).abs() <= 3.5 || (deg - (step + 360)).abs() <= 3.5) {
          deltaRad = step * math.pi / 180.0;
          break;
        }
      }

      final rotated = TransformEngine.rotateBy(
        _initialRotateObject!,
        deltaRad,
        _rotatePivot!,
      );
      _currentRotateDraft = rotated;
      _currentRotationAngle = deltaRad;
      context.setDraftObject(rotated);
      return;
    }

    // 1. Vector anchor node dragging mode
    if (_activeNode != null && _initialNodeObject != null) {
      _hasMoved = true;
      final base = _currentNodeDraft ?? _initialNodeObject!;
      final updated = PathNodeEngine.updateNodePosition(
        base,
        _activeNode!,
        worldPoint,
        moveAssociatedHandles: _activeNode!.isAnchor,
      );
      _activeNode = _activeNode!.copyWith(position: worldPoint);
      _currentNodeDraft = updated;
      context.setDraftObject(updated);
      return;
    }

    // 2. Resizing mode (Single object or Group of objects)
    if (_activeHandle != null) {
      if (_initialResizingObject != null) {
        _hasMoved = true;
        final CanvasObject resized = ShapeResizer.resize(
          original: _initialResizingObject!,
          handle: _activeHandle!,
          currentPoint: worldPoint,
        );
        context.setDraftObject(resized);
        return;
      } else if (_initialGroupObjects != null && _initialGroupBounds != null) {
        _hasMoved = true;
        final resizedGroup = ShapeResizer.resizeGroup(
          objects: _initialGroupObjects!,
          initialGroupBounds: _initialGroupBounds!,
          handle: _activeHandle!,
          currentPoint: worldPoint,
          proportional: true,
        );
        _currentGroupResizedDrafts = resizedGroup;
        context.setDraftObjects(resizedGroup);
        return;
      }
    }

    // 3. Marquee selection drag mode (Figma-style rubber-band selection)
    if (_isMarquee) {
      _hasMoved = true;
      final Rect marquee = Rect.fromPoints(_dragStartWorld!, worldPoint);
      context.setMarqueeRect(marquee);

      final Set<String> enclosedIds = {
        for (final obj in context.currentScene.objects)
          if (marquee.overlaps(obj.bounds) ||
              marquee.contains(obj.bounds.center))
            obj.id,
      };

      context.setSelectedIds(_selectionBeforeMarquee.union(enclosedIds));
      return;
    }

    // 4. Translating / Moving mode for all selected objects simultaneously
    if (_initialPositions == null || _initialPositions!.isEmpty) return;

    final Offset delta = worldPoint - _dragStartWorld!;
    if (!_hasMoved && delta.distance < 1.5) return;
    _hasMoved = true;

    // Calculate original combined bounding box of moving selection
    Rect? movingOriginalBounds;
    for (final obj in context.currentScene.objects) {
      if (_initialPositions!.containsKey(obj.id)) {
        movingOriginalBounds = movingOriginalBounds == null
            ? obj.bounds
            : movingOriginalBounds.expandToInclude(obj.bounds);
      }
    }

    Offset effectiveDelta = delta;

    if (movingOriginalBounds != null) {
      final double zoom = context.currentScene.viewport.zoomScale.clamp(
        0.05,
        20.0,
      );
      final double snapTolerance = 7.0 / zoom;

      // Extract target bounding boxes of all stationary (unselected) objects
      final List<Rect> targetBounds = [
        for (final obj in context.currentScene.objects)
          if (!_initialPositions!.containsKey(obj.id)) obj.bounds,
      ];

      final Rect proposedMovingBounds = movingOriginalBounds.shift(delta);
      final snapResult = SnapAlignmentEngine.calculateSnap(
        movingBounds: proposedMovingBounds,
        targetBounds: targetBounds,
        snapThreshold: snapTolerance,
        overhang: 18.0 / zoom,
      );

      effectiveDelta = delta + snapResult.snappedOffset;
      _activeGuides = snapResult.guides;
    } else {
      _activeGuides = const [];
    }

    _lastEffectiveDelta = effectiveDelta;

    final List<CanvasObject> drafts = [];
    for (final obj in context.currentScene.objects) {
      final Offset? initialPos = _initialPositions![obj.id];
      if (initialPos != null) {
        drafts.add(obj.copyWithPosition(initialPos + effectiveDelta));
      }
    }
    context.setDraftObjects(drafts);
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    // 0. Handle commit for on-canvas rotation handle
    if (_hasMoved &&
        _isRotating &&
        _initialRotateObject != null &&
        _currentRotateDraft != null) {
      context.executeCommand(
        TransformObjectsCommand.single(
          oldObject: _initialRotateObject!,
          newObject: _currentRotateDraft!,
        ),
      );
    }
    // 1. Handle commit for vector anchor node dragging
    else if (_hasMoved &&
        _activeNode != null &&
        _initialNodeObject != null &&
        _currentNodeDraft != null) {
      context.executeCommand(
        UpdateObjectCommand(
          oldObject: _initialNodeObject!,
          newObject: _currentNodeDraft!,
        ),
      );
    }
    // 2. Handle commit for resizing (Single object or Group of objects)
    else if (_hasMoved && _activeHandle != null) {
      if (_initialResizingObject != null) {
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
      } else if (_initialGroupObjects != null &&
          _currentGroupResizedDrafts != null) {
        context.executeCommand(
          TransformObjectsCommand(
            oldList: _initialGroupObjects!,
            newList: _currentGroupResizedDrafts!,
          ),
        );
      }
    }
    // 3. Handle finish for marquee selection
    else if (_isMarquee) {
      context.setMarqueeRect(null);
    }
    // 4. Handle commit for moving all selected objects together
    else if (_hasMoved &&
        _initialPositions != null &&
        _dragStartWorld != null) {
      final Offset delta =
          _lastEffectiveDelta ?? (worldPoint - _dragStartWorld!);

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

    _activeGuides = const [];
    _lastEffectiveDelta = null;
    context.setDraftObjects(null);
    _reset();
  }

  @override
  void onCancel(CanvasToolContext context) {
    _activeGuides = const [];
    _lastEffectiveDelta = null;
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
    _initialGroupObjects = null;
    _initialGroupBounds = null;
    _currentGroupResizedDrafts = null;
    _activeNode = null;
    _initialNodeObject = null;
    _currentNodeDraft = null;
    _isRotating = false;
    _rotatePivot = null;
    _initialRotateAngle = 0.0;
    _initialRotateObject = null;
    _currentRotateDraft = null;
    _currentRotationAngle = 0.0;
    _activeGuides = const [];
    _lastEffectiveDelta = null;
  }

  bool _isShiftPressed() {
    try {
      final kb = HardwareKeyboard.instance;
      return kb.isShiftPressed ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.shiftLeft) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.shiftRight);
    } catch (_) {
      return false;
    }
  }

  bool _isDirectSelectPressed() {
    try {
      final kb = HardwareKeyboard.instance;
      return kb.isMetaPressed ||
          kb.isControlPressed ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.metaLeft) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.metaRight) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.controlLeft) ||
          kb.isLogicalKeyPressed(LogicalKeyboardKey.controlRight);
    } catch (_) {
      return false;
    }
  }
}

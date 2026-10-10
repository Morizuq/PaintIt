import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:flutter/material.dart';

@immutable
class CanvasScene {
  final List<CanvasObject> objects;
  final Set<String> selectedIds;
  final CanvasViewport viewport;
  final Map<String, Set<String>> groups;

  const CanvasScene({
    required this.objects,
    this.selectedIds = const {},
    this.viewport = const CanvasViewport(),
    this.groups = const {},
  });

  CanvasScene copyWith({
    List<CanvasObject>? objects,
    Set<String>? selectedIds,
    CanvasViewport? viewport,
    Map<String, Set<String>>? groups,
  }) {
    return CanvasScene(
      objects: objects ?? this.objects,
      selectedIds: selectedIds ?? this.selectedIds,
      viewport: viewport ?? this.viewport,
      groups: groups ?? this.groups,
    );
  }

  /// Returns all object IDs belonging to the same group as [objectId], or `{objectId}` if ungrouped.
  Set<String> getGroupMembers(String objectId) {
    for (final members in groups.values) {
      if (members.contains(objectId)) {
        return members;
      }
    }
    return {objectId};
  }

  /// Returns true if [objectId] is part of a persistent group.
  bool isGrouped(String objectId) {
    for (final members in groups.values) {
      if (members.contains(objectId)) return true;
    }
    return false;
  }

  CanvasObject? get selectedObject {
    if (selectedIds.isEmpty) return null;
    final String firstId = selectedIds.first;
    for (final object in objects) {
      if (object.id == firstId) return object;
    }
    return null;
  }

  /// The union bounding box enclosing all persistent objects in the scene.
  /// Returns null if the scene contains no objects.
  Rect? get contentBounds {
    if (objects.isEmpty) return null;
    Rect combined = objects.first.bounds;
    for (int i = 1; i < objects.length; i++) {
      combined = combined.expandToInclude(objects[i].bounds);
    }
    return combined;
  }

  /// The union bounding box of all currently selected objects in the scene.
  /// Returns null if no objects are selected.
  Rect? get selectedBounds {
    final selected = objects.where((obj) => selectedIds.contains(obj.id)).toList();
    if (selected.isEmpty) return null;
    Rect combined = selected.first.bounds;
    for (int i = 1; i < selected.length; i++) {
      combined = combined.expandToInclude(selected[i].bounds);
    }
    return combined;
  }

  CanvasObject? findTopmostObjectAt(Offset point) {
    // 8 screen pixels converted to world space coordinates
    final double dynamicTolerance = 8.0 / viewport.zoomScale.clamp(0.05, 20.0);

    for (int i = objects.length - 1; i >= 0; i--) {
      if (objects[i].hitTest(point, tolerance: dynamicTolerance)) {
        return objects[i];
      }
    }

    // Interior fallback: allow selecting hollow stroked shapes by clicking inside their bounding box
    for (int i = objects.length - 1; i >= 0; i--) {
      if (objects[i].bounds.inflate(dynamicTolerance).contains(point)) {
        return objects[i];
      }
    }

    return null;
  }
}

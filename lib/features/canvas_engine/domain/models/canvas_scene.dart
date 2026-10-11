import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:flutter/material.dart';

@immutable
class CanvasScene {
  final List<CanvasObject> objects;
  final Set<String> selectedIds;
  final CanvasViewport viewport;
  final Map<String, Set<String>> groups;
  final Map<String, String> groupNames;

  final Set<String> hiddenIds;
  final Set<String> lockedIds;

  const CanvasScene({
    required this.objects,
    this.selectedIds = const {},
    this.viewport = const CanvasViewport(),
    this.groups = const {},
    this.groupNames = const {},
    this.hiddenIds = const {},
    this.lockedIds = const {},
  });

  CanvasScene copyWith({
    List<CanvasObject>? objects,
    Set<String>? selectedIds,
    CanvasViewport? viewport,
    Map<String, Set<String>>? groups,
    Map<String, String>? groupNames,
    Set<String>? hiddenIds,
    Set<String>? lockedIds,
  }) {
    return CanvasScene(
      objects: objects ?? this.objects,
      selectedIds: selectedIds ?? this.selectedIds,
      viewport: viewport ?? this.viewport,
      groups: groups ?? this.groups,
      groupNames: groupNames ?? this.groupNames,
      hiddenIds: hiddenIds ?? this.hiddenIds,
      lockedIds: lockedIds ?? this.lockedIds,
    );
  }

  /// Returns the human-readable display name of [groupId], falling back to 'Group $fallbackIndex' or 'Group'.
  String getGroupName(String groupId, [int? fallbackIndex]) {
    final customName = groupNames[groupId];
    if (customName != null && customName.trim().isNotEmpty) {
      return customName.trim();
    }
    return fallbackIndex != null ? 'Group $fallbackIndex' : 'Group';
  }

  /// Recursively resolves all leaf object IDs contained in [groupId] (including inside any subgroups).
  Set<String> resolveLeafObjectIds(String groupId) {
    final Set<String> result = {};
    final members = groups[groupId] ?? const {};
    for (final memberId in members) {
      if (groups.containsKey(memberId)) {
        result.addAll(resolveLeafObjectIds(memberId));
      } else {
        result.add(memberId);
      }
    }
    return result;
  }

  /// Returns the immediate parent group ID containing [itemId] (where [itemId] can be an object ID or subgroup ID).
  String? getParentGroupId(String itemId) {
    for (final entry in groups.entries) {
      if (entry.value.contains(itemId)) {
        return entry.key;
      }
    }
    return null;
  }

  /// Returns the top-level root group ID containing [itemId].
  String getRootGroupId(String itemId) {
    String current = itemId;
    final Set<String> visited = {};
    while (true) {
      visited.add(current);
      final parent = getParentGroupId(current);
      if (parent == null || visited.contains(parent)) return current;
      current = parent;
    }
  }

  /// Returns true if [groupId] is a subgroup of another group.
  bool isSubgroup(String groupId) => getParentGroupId(groupId) != null;

  /// Returns true if [groupId] is a top-level group (not nested in another group).
  bool isTopLevelGroup(String groupId) =>
      groups.containsKey(groupId) && !isSubgroup(groupId);

  /// Returns direct child group IDs belonging to [groupId].
  Set<String> getDirectChildGroups(String groupId) {
    final members = groups[groupId] ?? const {};
    return members.where(groups.containsKey).toSet();
  }

  /// Returns direct child object IDs belonging to [groupId].
  Set<String> getDirectChildObjects(String groupId) {
    final members = groups[groupId] ?? const {};
    return members.where((id) => !groups.containsKey(id)).toSet();
  }

  /// Returns all object IDs belonging to the same group or subgroup as [objectId], or `{objectId}` if ungrouped.
  ///
  /// Supports hierarchical multi-level drill-down selection:
  /// - When unselected: returns the entire root group's leaf objects.
  /// - When the root group is already selected: drills down into the immediate subgroup's leaf objects!
  /// Returns all object IDs belonging to the same group or subgroup as [objectId], or `{objectId}` if ungrouped.
  ///
  /// Supports hierarchical multi-level drill-down selection:
  /// - When unselected: returns the entire root group's leaf objects.
  /// - When the root group is already selected: drills down into the subgroup's leaf objects.
  /// - When the subgroup is already selected: isolates the individual leaf object.
  Set<String> getGroupMembers(String objectId) {
    final immediateParentId = getGroupIdForObject(objectId);
    if (immediateParentId == null) {
      return {objectId};
    }

    // Build ancestor chain from immediate parent up to root group
    final List<String> groupAncestors = [];
    String? current = immediateParentId;
    final Set<String> visited = {};
    while (current != null && !visited.contains(current)) {
      groupAncestors.add(current);
      visited.add(current);
      current = getParentGroupId(current);
    }

    if (groupAncestors.length == 1) {
      // 1-level flat group
      return resolveLeafObjectIds(groupAncestors.first);
    }

    // Already isolated leaf object: maintain leaf selection
    if (selectedIds.length == 1 && selectedIds.contains(objectId)) {
      return {objectId};
    }

    // Immediate subgroup already selected: isolate leaf object
    final immediateLeaves = resolveLeafObjectIds(immediateParentId);
    if (selectedIds.containsAll(immediateLeaves) &&
        selectedIds.length <= immediateLeaves.length) {
      return {objectId};
    }

    // Check ancestors top-down [rootGroup, ..., childGroup]
    final topDown = groupAncestors.reversed.toList();
    for (int i = 0; i < topDown.length - 1; i++) {
      final parentLeaves = resolveLeafObjectIds(topDown[i]);
      if (selectedIds.containsAll(parentLeaves) &&
          selectedIds.length <= parentLeaves.length) {
        return resolveLeafObjectIds(topDown[i + 1]);
      }
    }

    // Default: select the root group
    return resolveLeafObjectIds(topDown.first);
  }

  /// Returns true if [objectId] is part of a persistent group or subgroup.
  bool isGrouped(String objectId) {
    for (final members in groups.values) {
      if (members.contains(objectId)) return true;
    }
    return false;
  }

  /// Returns the immediate group ID containing [objectId], or null if ungrouped.
  String? getGroupIdForObject(String objectId) {
    for (final entry in groups.entries) {
      if (entry.value.contains(objectId)) {
        return entry.key;
      }
    }
    return null;
  }

  bool isHidden(String objectId) => hiddenIds.contains(objectId);
  bool isLocked(String objectId) => lockedIds.contains(objectId);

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
    final selected = objects
        .where(
          (obj) => selectedIds.contains(obj.id) && !hiddenIds.contains(obj.id),
        )
        .toList();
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
      final obj = objects[i];
      if (hiddenIds.contains(obj.id) || lockedIds.contains(obj.id)) continue;
      if (obj.hitTest(point, tolerance: dynamicTolerance)) {
        return obj;
      }
    }

    // Interior fallback: allow selecting hollow stroked shapes by clicking inside their bounding box
    for (int i = objects.length - 1; i >= 0; i--) {
      final obj = objects[i];
      if (hiddenIds.contains(obj.id) || lockedIds.contains(obj.id)) continue;
      if (obj.bounds.inflate(dynamicTolerance).contains(point)) {
        return obj;
      }
    }

    return null;
  }
}

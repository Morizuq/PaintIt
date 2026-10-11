import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/data/repositories/local_canvas_scene_repository.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/command_history.dart';
import 'package:paintit/features/canvas_engine/domain/commands/delete_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/group_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/move_layer_hierarchy_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/rename_group_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/reorder_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/split_path_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/ungroup_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_clipboard.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/layer_ordering_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_subpath_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/reference_image.dart';
import 'package:paintit/features/canvas_engine/domain/repositories/canvas_scene_repository.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'canvas_engine_state.dart';

/// Riverpod provider for the persistent scene storage repository.
final canvasSceneRepositoryProvider = Provider<CanvasSceneRepository>(
  (ref) => LocalCanvasSceneRepository(),
);

/// Riverpod provider for the central canvas engine state and controller.
final canvasControllerProvider =
    NotifierProvider<CanvasController, CanvasEngineState>(CanvasController.new);

/// Central orchestrator for the canvas engine. Implements [CanvasToolContext]
/// so interactive domain tools can inspect and mutate the scene.
class CanvasController extends Notifier<CanvasEngineState>
    implements CanvasToolContext {
  final CommandHistory _commandHistory = CommandHistory();

  @override
  CanvasEngineState build() {
    // Asynchronously restore last saved snapshot
    Future.microtask(() => restorePersistedScene());
    return const CanvasEngineState();
  }

  /// Restores the most recent scene snapshot from the repository.
  Future<void> restorePersistedScene() async {
    try {
      final repo = ref.read(canvasSceneRepositoryProvider);
      final savedScene = await repo.loadLastScene();
      if (savedScene != null && savedScene.objects.isNotEmpty) {
        state = state.copyWith(scene: savedScene);
      }
    } catch (_) {
      // Isolate storage read failures from UI rendering
    }
  }

  /// Persists active scene snapshot to repository asynchronously on command commit.
  void _persistActiveScene() {
    try {
      final repo = ref.read(canvasSceneRepositoryProvider);
      repo.saveScene(state.scene);
    } catch (_) {
      // Isolate storage write failures from UI interactions
    }
  }

  // --- CanvasToolContext implementation ---

  @override
  CanvasScene get currentScene => state.scene;

  @override
  void executeCommand(CanvasCommand command) {
    final CanvasScene newScene = _commandHistory.execute(command, state.scene);
    _syncWithHistory(newScene);
  }

  @override
  void setDraftObject(CanvasObject? draft) {
    setDraftObjects(draft != null ? [draft] : null);
  }

  @override
  void setDraftObjects(List<CanvasObject>? drafts) {
    state = state.copyWith(draftObjects: drafts, clearDrafts: drafts == null);
  }

  @override
  void setMarqueeRect(Rect? rect) {
    state = state.copyWith(marqueeRect: rect, clearMarquee: rect == null);
  }

  @override
  void setSelectedIds(Set<String> selectedIds) {
    state = state.copyWith(
      scene: state.scene.copyWith(selectedIds: selectedIds),
    );
  }

  /// Selects all persistent objects on the canvas (Cmd/Ctrl + A).
  void selectAll() {
    if (state.scene.objects.isEmpty) return;
    setSelectedIds({for (final obj in state.scene.objects) obj.id});
  }

  /// Groups currently selected objects into a persistent logical unit (Cmd/Ctrl + G).
  bool groupSelected() {
    if (state.scene.selectedIds.length < 2) {
      state = state.copyWith(
        statusNotice: 'Select 2 or more objects to create a group',
      );
      return false;
    }

    // Idempotency guard: prevent creating redundant 1:1 wrapper groups
    final selectedSet = state.scene.selectedIds;
    for (final entry in state.scene.groups.entries) {
      final leaves = state.scene.resolveLeafObjectIds(entry.key);
      if (leaves.length == selectedSet.length &&
          leaves.containsAll(selectedSet)) {
        state = state.copyWith(
          statusNotice:
              'Selection is already grouped as "${state.scene.getGroupName(entry.key)}"',
        );
        return false;
      }
    }

    final String groupId = 'group_${DateTime.now().microsecondsSinceEpoch}';
    executeCommand(
      GroupObjectsCommand(
        groupId: groupId,
        memberIds: Set<String>.from(state.scene.selectedIds),
      ),
    );
    state = state.copyWith(
      statusNotice: 'Grouped ${state.scene.selectedIds.length} objects',
    );
    return true;
  }

  /// Dissolves persistent groups for currently selected objects (Cmd/Ctrl + Shift + G).
  bool ungroupSelected() {
    if (state.scene.selectedIds.isEmpty) {
      state = state.copyWith(statusNotice: 'No objects selected to ungroup');
      return false;
    }
    final removed = <String, Set<String>>{};
    for (final entry in state.scene.groups.entries) {
      if (entry.value.any(state.scene.selectedIds.contains)) {
        removed[entry.key] = entry.value;
      }
    }
    if (removed.isEmpty) {
      state = state.copyWith(
        statusNotice: 'Selected objects are not in any group',
      );
      return false;
    }
    executeCommand(UngroupObjectsCommand(removedGroups: removed));
    state = state.copyWith(statusNotice: 'Ungrouped selection');
    return true;
  }

  /// Renames an existing persistent logical group.
  void renameGroup(String groupId, String newName) {
    if (!state.scene.groups.containsKey(groupId)) return;
    final currentName = state.scene.groupNames[groupId];
    final trimmed = newName.trim();
    if (currentName == trimmed) return;
    executeCommand(
      RenameGroupCommand(
        groupId: groupId,
        oldName: currentName,
        newName: trimmed,
      ),
    );
    state = state.copyWith(
      statusNotice: 'Renamed group to "${trimmed.isEmpty ? 'Group' : trimmed}"',
    );
  }

  /// Decomposes a compound [PathObject] into its constituent sub-path layers.
  bool separatePathSubpaths(PathObject pathObj) {
    final subparts = PathSubpathEngine.separateSubpaths(pathObj);
    if (subparts.length <= 1) {
      state = state.copyWith(
        statusNotice: 'Vector path contains only a single continuous contour',
      );
      return false;
    }

    final String groupId = 'group_${DateTime.now().microsecondsSinceEpoch}';
    executeCommand(
      SplitPathCommand(
        originalObject: pathObj,
        newObjects: subparts,
        groupId: groupId,
      ),
    );
    state = state.copyWith(
      statusNotice: 'Separated vector into ${subparts.length} distinct parts',
    );
    return true;
  }

  /// Toggles whether anchor nodes are explicitly drawn for vector paths in SelectTool.
  void toggleShowPathNodesInSelectMode() {
    final next = !state.showPathNodesInSelectMode;
    state = state.copyWith(
      showPathNodesInSelectMode: next,
      statusNotice: next
          ? 'Vector nodes shown in Select mode'
          : 'Vector nodes hidden (clean view)',
    );
  }

  /// Reparents an entity (object or subgroup) into a target group.
  void moveEntityToGroup(String rawId, String targetGroupId) {
    final String cleanId = rawId.startsWith('group:')
        ? rawId.substring(6)
        : rawId;
    if (state.scene.groups.containsKey(cleanId)) {
      moveGroupToGroup(cleanId, targetGroupId);
    } else {
      moveObjectToGroup(cleanId, targetGroupId);
    }
  }

  /// Nests [childGroupId] inside [parentGroupId] as a subgroup.
  void moveGroupToGroup(String childGroupId, String parentGroupId) {
    if (childGroupId == parentGroupId) return;
    if (!state.scene.groups.containsKey(childGroupId) ||
        !state.scene.groups.containsKey(parentGroupId)) {
      return;
    }
    // Prevent cycles
    final String rootOfParent = state.scene.getRootGroupId(parentGroupId);
    if (rootOfParent == childGroupId) return;

    final newGroups = Map<String, Set<String>>.from(
      state.scene.groups.map((k, v) => MapEntry(k, Set<String>.from(v))),
    );

    // Remove childGroupId from any previous parent group
    for (final entry in newGroups.entries) {
      if (entry.key != parentGroupId && entry.value.contains(childGroupId)) {
        entry.value.remove(childGroupId);
      }
    }
    newGroups.putIfAbsent(parentGroupId, () => <String>{}).add(childGroupId);

    executeCommand(
      MoveLayerHierarchyCommand(
        oldObjects: state.scene.objects,
        newObjects: state.scene.objects,
        oldGroups: state.scene.groups,
        newGroups: newGroups,
      ),
    );

    state = state.copyWith(
      statusNotice:
          'Nested ${state.scene.getGroupName(childGroupId)} inside ${state.scene.getGroupName(parentGroupId)}',
    );
  }

  /// Removes an entity (object or subgroup) from its enclosing parent group.
  void removeEntityFromGroup(String rawId) {
    final String cleanId = rawId.startsWith('group:')
        ? rawId.substring(6)
        : rawId;
    if (state.scene.groups.containsKey(cleanId)) {
      final parentId = state.scene.getParentGroupId(cleanId);
      if (parentId == null) return;
      final newGroups = Map<String, Set<String>>.from(
        state.scene.groups.map((k, v) => MapEntry(k, Set<String>.from(v))),
      );
      newGroups[parentId]?.remove(cleanId);
      executeCommand(
        MoveLayerHierarchyCommand(
          oldObjects: state.scene.objects,
          newObjects: state.scene.objects,
          oldGroups: state.scene.groups,
          newGroups: newGroups,
        ),
      );
      state = state.copyWith(statusNotice: 'Promoted group to top level');
    } else {
      removeObjectFromGroup(cleanId);
    }
  }

  /// Reparents an object into a target group, adjusting scene hierarchy and z-order.
  void moveObjectToGroup(String objectId, String targetGroupId) {
    if (!state.scene.groups.containsKey(targetGroupId)) return;
    final targetMembers = state.scene.groups[targetGroupId] ?? const {};
    if (targetMembers.contains(objectId)) return;

    final targetObject = state.scene.objects.cast<CanvasObject?>().firstWhere(
      (obj) => obj?.id == objectId,
      orElse: () => null,
    );
    if (targetObject == null) return;

    // 1. Update group memberships
    final newGroups = Map<String, Set<String>>.from(
      state.scene.groups.map((k, v) => MapEntry(k, Set<String>.from(v))),
    );
    for (final entry in newGroups.entries) {
      if (entry.key != targetGroupId && entry.value.contains(objectId)) {
        entry.value.remove(objectId);
      }
    }
    newGroups.removeWhere((_, members) => members.isEmpty);
    newGroups.putIfAbsent(targetGroupId, () => <String>{}).add(objectId);

    // 2. Adjust z-order so the moved object is placed alongside the target group's members
    final newObjects = List<CanvasObject>.from(state.scene.objects);
    newObjects.removeWhere((o) => o.id == objectId);

    // Find the highest index among target group members currently in newObjects
    int insertIndex = -1;
    for (int i = newObjects.length - 1; i >= 0; i--) {
      if (targetMembers.contains(newObjects[i].id)) {
        insertIndex = i + 1;
        break;
      }
    }
    if (insertIndex < 0 || insertIndex > newObjects.length) {
      newObjects.add(targetObject);
    } else {
      newObjects.insert(insertIndex, targetObject);
    }

    executeCommand(
      MoveLayerHierarchyCommand(
        oldObjects: state.scene.objects,
        newObjects: newObjects,
        oldGroups: state.scene.groups,
        newGroups: newGroups,
      ),
    );

    state = state.copyWith(
      statusNotice:
          'Moved layer into ${state.scene.getGroupName(targetGroupId)}',
    );
  }

  /// Removes an object from its enclosing group, promoting it to root level.
  void removeObjectFromGroup(String objectId) {
    final groupId = state.scene.getGroupIdForObject(objectId);
    if (groupId == null) return;

    final newGroups = Map<String, Set<String>>.from(
      state.scene.groups.map((k, v) => MapEntry(k, Set<String>.from(v))),
    );
    newGroups[groupId]?.remove(objectId);
    if (newGroups[groupId]?.isEmpty ?? false) {
      newGroups.remove(groupId);
    }

    executeCommand(
      MoveLayerHierarchyCommand(
        oldObjects: state.scene.objects,
        newObjects: state.scene.objects,
        oldGroups: state.scene.groups,
        newGroups: newGroups,
      ),
    );

    state = state.copyWith(statusNotice: 'Removed layer from group');
  }

  /// Reorders a layer relative to [targetId], either above or below in the z-order stack.
  void reorderLayer({
    required String draggedId,
    required String targetId,
    required bool placeAbove,
  }) {
    if (draggedId == targetId) return;

    final draggedObj = state.scene.objects.cast<CanvasObject?>().firstWhere(
      (obj) => obj?.id == draggedId,
      orElse: () => null,
    );
    if (draggedObj == null) return;

    final newObjects = List<CanvasObject>.from(state.scene.objects);
    newObjects.removeWhere((o) => o.id == draggedId);

    final targetIndex = newObjects.indexWhere((o) => o.id == targetId);
    if (targetIndex < 0) return;

    final insertIndex = placeAbove ? targetIndex + 1 : targetIndex;
    newObjects.insert(insertIndex.clamp(0, newObjects.length), draggedObj);

    // If target is in a group and dragged is not, or vice versa, manage group membership
    final targetGroupId = state.scene.getGroupIdForObject(targetId);
    final draggedGroupId = state.scene.getGroupIdForObject(draggedId);

    Map<String, Set<String>> newGroups = state.scene.groups;
    if (targetGroupId != draggedGroupId) {
      newGroups = Map<String, Set<String>>.from(
        state.scene.groups.map((k, v) => MapEntry(k, Set<String>.from(v))),
      );
      if (draggedGroupId != null) {
        newGroups[draggedGroupId]?.remove(draggedId);
        if (newGroups[draggedGroupId]?.isEmpty ?? false) {
          newGroups.remove(draggedGroupId);
        }
      }
      if (targetGroupId != null) {
        newGroups.putIfAbsent(targetGroupId, () => <String>{}).add(draggedId);
      }
    }

    executeCommand(
      MoveLayerHierarchyCommand(
        oldObjects: state.scene.objects,
        newObjects: newObjects,
        oldGroups: state.scene.groups,
        newGroups: newGroups,
      ),
    );
  }

  void setStatusNotice(String? notice) {
    state = state.copyWith(statusNotice: notice);
  }

  void clearStatusNotice() {
    state = state.copyWith(clearStatusNotice: true);
  }

  void toggleVisibility(String objectId) {
    final currentHidden = Set<String>.from(state.scene.hiddenIds);
    if (currentHidden.contains(objectId)) {
      currentHidden.remove(objectId);
    } else {
      currentHidden.add(objectId);
    }
    final newSelected = Set<String>.from(state.scene.selectedIds);
    if (currentHidden.contains(objectId)) {
      newSelected.remove(objectId);
    }
    state = state.copyWith(
      scene: state.scene.copyWith(
        hiddenIds: currentHidden,
        selectedIds: newSelected,
      ),
    );
  }

  void toggleLock(String objectId) {
    final currentLocked = Set<String>.from(state.scene.lockedIds);
    if (currentLocked.contains(objectId)) {
      currentLocked.remove(objectId);
    } else {
      currentLocked.add(objectId);
    }
    final newSelected = Set<String>.from(state.scene.selectedIds);
    if (currentLocked.contains(objectId)) {
      newSelected.remove(objectId);
    }
    state = state.copyWith(
      scene: state.scene.copyWith(
        lockedIds: currentLocked,
        selectedIds: newSelected,
      ),
    );
  }

  void toggleGroupVisibility(String groupId) {
    final members = state.scene.resolveLeafObjectIds(groupId);
    if (members.isEmpty) return;
    final allHidden = members.every(state.scene.hiddenIds.contains);
    final currentHidden = Set<String>.from(state.scene.hiddenIds);
    if (allHidden) {
      currentHidden.removeAll(members);
    } else {
      currentHidden.addAll(members);
    }
    final newSelected = Set<String>.from(state.scene.selectedIds);
    newSelected.removeWhere(currentHidden.contains);
    state = state.copyWith(
      scene: state.scene.copyWith(
        hiddenIds: currentHidden,
        selectedIds: newSelected,
      ),
    );
  }

  void toggleGroupLock(String groupId) {
    final members = state.scene.resolveLeafObjectIds(groupId);
    if (members.isEmpty) return;
    final allLocked = members.every(state.scene.lockedIds.contains);
    final currentLocked = Set<String>.from(state.scene.lockedIds);
    if (allLocked) {
      currentLocked.removeAll(members);
    } else {
      currentLocked.addAll(members);
    }
    final newSelected = Set<String>.from(state.scene.selectedIds);
    newSelected.removeWhere(currentLocked.contains);
    state = state.copyWith(
      scene: state.scene.copyWith(
        lockedIds: currentLocked,
        selectedIds: newSelected,
      ),
    );
  }

  void selectGroup(String groupId) {
    final members = state.scene.resolveLeafObjectIds(groupId);
    if (members.isNotEmpty) {
      setSelectedIds(members);
    }
  }

  void selectLayer(String objectId, {bool additive = false}) {
    if (additive) {
      final newSelected = Set<String>.from(state.scene.selectedIds);
      if (newSelected.contains(objectId)) {
        newSelected.remove(objectId);
      } else {
        newSelected.add(objectId);
      }
      setSelectedIds(newSelected);
    } else {
      setSelectedIds({objectId});
    }
  }

  // --- Public controller actions ---

  /// Reverts the most recent command on the undo stack.
  void undo() {
    if (!_commandHistory.canUndo) return;
    final CanvasScene previousScene = _commandHistory.undo(state.scene);
    _syncWithHistory(previousScene);
  }

  /// Re-applies the most recently undone command from the redo stack.
  void redo() {
    if (!_commandHistory.canRedo) return;
    final CanvasScene nextScene = _commandHistory.redo(state.scene);
    _syncWithHistory(nextScene);
  }

  /// Updates the canvas viewport (pan offset, zoom scale).
  void updateViewport(CanvasViewport viewport) {
    state = state.copyWith(scene: state.scene.copyWith(viewport: viewport));
  }

  /// Translates the viewport position by screen [delta].
  void panBy(Offset delta) {
    final CanvasViewport current = state.scene.viewport;
    updateViewport(current.copyWith(position: current.position + delta));
  }

  /// Scales zoom centered around [screenPoint] by [factor].
  void zoomAtScreenPoint(Offset screenPoint, double factor) {
    final CanvasViewport viewport = state.scene.viewport;
    final double newZoom = (viewport.zoomScale * factor).clamp(0.05, 20.0);
    if (newZoom == viewport.zoomScale) return;

    final Offset cursorWorld = viewport.screenToWorld(screenPoint);
    final Offset newPosition = screenPoint - (cursorWorld * newZoom);
    updateViewport(
      viewport.copyWith(position: newPosition, zoomScale: newZoom),
    );
  }

  /// Increments zoom centered at screen center by standard multiplier (1.25x).
  void zoomIn([Size? screenSize]) {
    final center = screenSize != null
        ? Offset(screenSize.width / 2, screenSize.height / 2)
        : const Offset(400, 300);
    zoomAtScreenPoint(center, 1.25);
  }

  /// Decrements zoom centered at screen center by standard multiplier (0.8x).
  void zoomOut([Size? screenSize]) {
    final center = screenSize != null
        ? Offset(screenSize.width / 2, screenSize.height / 2)
        : const Offset(400, 300);
    zoomAtScreenPoint(center, 0.8);
  }

  /// Sets zoom to a specific scale centered on screen.
  void setZoomScale(double targetScale, [Size? screenSize]) {
    final center = screenSize != null
        ? Offset(screenSize.width / 2, screenSize.height / 2)
        : const Offset(400, 300);
    final clamped = targetScale.clamp(0.05, 20.0);
    final factor = clamped / state.scene.viewport.zoomScale;
    zoomAtScreenPoint(center, factor);
  }

  /// Adjusts viewport pan and zoom to frame all scene objects comfortably within [screenSize].
  void zoomToFitAll(
    Size screenSize, {
    EdgeInsets padding = const EdgeInsets.all(80.0),
  }) {
    final Rect? bounds = state.scene.contentBounds;
    if (bounds == null) {
      updateViewport(
        const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      return;
    }
    final CanvasViewport newViewport = CanvasViewport.fitToRect(
      targetBounds: bounds,
      screenSize: screenSize,
      padding: padding,
    );
    updateViewport(newViewport);
  }

  /// Adjusts viewport pan and zoom to frame selected objects within [screenSize].
  /// Falls back to framing all objects if selection is empty.
  void zoomToSelection(
    Size screenSize, {
    EdgeInsets padding = const EdgeInsets.all(80.0),
  }) {
    final Rect? bounds =
        state.scene.selectedBounds ?? state.scene.contentBounds;
    if (bounds == null) {
      updateViewport(
        const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      return;
    }
    final CanvasViewport newViewport = CanvasViewport.fitToRect(
      targetBounds: bounds,
      screenSize: screenSize,
      padding: padding,
    );
    updateViewport(newViewport);
  }

  /// Centers the camera viewport directly over [object].
  void centerOnObject(CanvasObject object, Size screenSize, {double? zoom}) {
    final CanvasViewport current = state.scene.viewport;
    final CanvasViewport newViewport = current.centerOnPoint(
      object.bounds.center,
      screenSize,
      zoom: zoom,
    );
    updateViewport(newViewport);
  }

  /// Deletes all currently selected objects as an undoable command.
  void deleteSelected() {
    if (state.scene.selectedIds.isEmpty) return;
    final List<CanvasObject> toDelete = state.scene.objects
        .where((obj) => state.scene.selectedIds.contains(obj.id))
        .toList();

    if (toDelete.isNotEmpty) {
      executeCommand(DeleteObjectsCommand(deletedObjects: toDelete));
      setSelectedIds({});
    }
  }

  /// Copies the currently selected objects to the canvas clipboard.
  void copySelection() {
    final selected = state.scene.objects
        .where((obj) => state.scene.selectedIds.contains(obj.id))
        .toList();
    if (selected.isNotEmpty) {
      CanvasClipboard.copy(selected);
    }
  }

  /// Pastes the clipboard contents into the scene with a cascading offset.
  void paste() {
    if (!CanvasClipboard.hasData) return;
    final duplicates = CanvasClipboard.paste();
    if (duplicates.isNotEmpty) {
      executeCommand(AddObjectsCommand(addedObjects: duplicates));
      setSelectedIds({for (final obj in duplicates) obj.id});
    }
  }

  /// Duplicates the current selection immediately with an offset (Cmd/Ctrl + D).
  void duplicateSelection() {
    final selected = state.scene.objects
        .where((obj) => state.scene.selectedIds.contains(obj.id))
        .toList();
    if (selected.isEmpty) return;

    final duplicates = CanvasClipboard.duplicate(selected);
    if (duplicates.isNotEmpty) {
      executeCommand(AddObjectsCommand(addedObjects: duplicates));
      setSelectedIds({for (final obj in duplicates) obj.id});
    }
  }

  /// Moves selected objects to the top of the layer stack (foreground).
  void bringToFront() {
    if (state.scene.selectedIds.isEmpty) return;
    final oldObjects = state.scene.objects;
    final newObjects = LayerOrderingEngine.bringToFront(
      oldObjects,
      state.scene.selectedIds,
    );
    if (!listEquals(oldObjects, newObjects)) {
      executeCommand(
        ReorderObjectsCommand(oldObjects: oldObjects, newObjects: newObjects),
      );
    }
  }

  /// Moves selected objects to the bottom of the layer stack (background).
  void sendToBack() {
    if (state.scene.selectedIds.isEmpty) return;
    final oldObjects = state.scene.objects;
    final newObjects = LayerOrderingEngine.sendToBack(
      oldObjects,
      state.scene.selectedIds,
    );
    if (!listEquals(oldObjects, newObjects)) {
      executeCommand(
        ReorderObjectsCommand(oldObjects: oldObjects, newObjects: newObjects),
      );
    }
  }

  /// Moves selected objects up by one layer position.
  void bringForward() {
    if (state.scene.selectedIds.isEmpty) return;
    final oldObjects = state.scene.objects;
    final newObjects = LayerOrderingEngine.bringForward(
      oldObjects,
      state.scene.selectedIds,
    );
    if (!listEquals(oldObjects, newObjects)) {
      executeCommand(
        ReorderObjectsCommand(oldObjects: oldObjects, newObjects: newObjects),
      );
    }
  }

  /// Moves selected objects down by one layer position.
  void sendBackward() {
    if (state.scene.selectedIds.isEmpty) return;
    final oldObjects = state.scene.objects;
    final newObjects = LayerOrderingEngine.sendBackward(
      oldObjects,
      state.scene.selectedIds,
    );
    if (!listEquals(oldObjects, newObjects)) {
      executeCommand(
        ReorderObjectsCommand(oldObjects: oldObjects, newObjects: newObjects),
      );
    }
  }

  /// Sets or updates the reference image for manual tracing.
  void setReferenceImage(ReferenceImage? referenceImage) {
    state = state.copyWith(
      referenceImage: referenceImage,
      clearReferenceImage: referenceImage == null,
    );
  }

  /// Updates the opacity of the active reference image.
  void updateReferenceOpacity(double opacity) {
    if (state.referenceImage == null) return;
    state = state.copyWith(
      referenceImage: state.referenceImage!.copyWith(opacity: opacity),
    );
  }

  /// Clears the canvas scene and empties the undo/redo command history.
  void clearScene() {
    try {
      ref.read(canvasSceneRepositoryProvider).clearScene();
    } catch (_) {
      // Isolate storage cleanup failures
    }
    _commandHistory.clear();
    state = const CanvasEngineState();
  }

  void _syncWithHistory(CanvasScene newScene) {
    state = state.copyWith(
      scene: newScene,
      canUndo: _commandHistory.canUndo,
      canRedo: _commandHistory.canRedo,
      undoCount: _commandHistory.undoCount,
      redoCount: _commandHistory.redoCount,
    );
    _persistActiveScene();
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/command_history.dart';
import 'package:paintit/features/canvas_engine/domain/commands/delete_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/group_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/reorder_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/ungroup_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_clipboard.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/layer_ordering_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/reference_image.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'canvas_engine_state.dart';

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
    return const CanvasEngineState();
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
  void groupSelected() {
    if (state.scene.selectedIds.length < 2) return;
    final String groupId = 'group_${DateTime.now().microsecondsSinceEpoch}';
    executeCommand(
      GroupObjectsCommand(
        groupId: groupId,
        memberIds: Set<String>.from(state.scene.selectedIds),
      ),
    );
  }

  /// Dissolves persistent groups for currently selected objects (Cmd/Ctrl + Shift + G).
  void ungroupSelected() {
    if (state.scene.selectedIds.isEmpty) return;
    final removed = <String, Set<String>>{};
    for (final entry in state.scene.groups.entries) {
      if (entry.value.any(state.scene.selectedIds.contains)) {
        removed[entry.key] = entry.value;
      }
    }
    if (removed.isEmpty) return;
    executeCommand(UngroupObjectsCommand(removedGroups: removed));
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
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/command_history.dart';
import 'package:paintit/features/canvas_engine/domain/commands/delete_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/reference_image.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'canvas_engine_state.dart';

/// Riverpod provider for the central canvas engine state and controller.
final canvasControllerProvider =
    NotifierProvider<CanvasController, CanvasEngineState>(
  CanvasController.new,
);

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
    state = state.copyWith(
      draftObjects: drafts,
      clearDrafts: drafts == null,
    );
  }

  @override
  void setMarqueeRect(Rect? rect) {
    state = state.copyWith(
      marqueeRect: rect,
      clearMarquee: rect == null,
    );
  }

  @override
  void setSelectedIds(Set<String> selectedIds) {
    state = state.copyWith(
      scene: state.scene.copyWith(selectedIds: selectedIds),
    );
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
    state = state.copyWith(
      scene: state.scene.copyWith(viewport: viewport),
    );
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
    updateViewport(viewport.copyWith(position: newPosition, zoomScale: newZoom));
  }

  /// Adjusts viewport pan and zoom to frame all scene objects comfortably within [screenSize].
  void zoomToFitAll(Size screenSize, {EdgeInsets padding = const EdgeInsets.all(80.0)}) {
    final Rect? bounds = state.scene.contentBounds;
    if (bounds == null) {
      updateViewport(const CanvasViewport(position: Offset.zero, zoomScale: 1.0));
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
  void zoomToSelection(Size screenSize, {EdgeInsets padding = const EdgeInsets.all(80.0)}) {
    final Rect? bounds = state.scene.selectedBounds ?? state.scene.contentBounds;
    if (bounds == null) {
      updateViewport(const CanvasViewport(position: Offset.zero, zoomScale: 1.0));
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

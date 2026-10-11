import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/reference_image.dart';

/// Immutable snapshot representing the complete reactive state of the canvas engine.
@immutable
class CanvasEngineState {
  /// The persistent scene graph (objects, viewport, selection).
  final CanvasScene scene;

  /// Optional transient preview objects rendered during an active gesture
  /// (e.g. while dragging to create a shape or moving multiple selected objects).
  final List<CanvasObject>? draftObjects;

  /// Optional transient selection marquee rectangle in world coordinates.
  final Rect? marqueeRect;

  /// Convenience getter for single-object draft compatibility.
  CanvasObject? get draftObject =>
      draftObjects != null && draftObjects!.isNotEmpty ? draftObjects!.first : null;

  /// Whether an undo operation is currently possible.
  final bool canUndo;

  /// Whether a redo operation is currently possible.
  final bool canRedo;

  /// Current count of undoable commands in history.
  final int undoCount;

  /// Current count of redoable commands in history.
  final int redoCount;

  /// Optional reference image rendered as a semi-transparent underlay for manual tracing.
  final ReferenceImage? referenceImage;

  /// Optional lightweight transient status notice shown to the user (e.g. shortcut feedback).
  final String? statusNotice;

  /// Whether vector anchor nodes are explicitly visible during standard [SelectTool] selection.
  /// Defaults to false to prevent overwhelming node clutter on complex imported vector artwork.
  final bool showPathNodesInSelectMode;

  const CanvasEngineState({
    this.scene = const CanvasScene(objects: []),
    this.draftObjects,
    CanvasObject? draftObject,
    this.marqueeRect,
    this.referenceImage,
    this.statusNotice,
    this.showPathNodesInSelectMode = false,
    this.canUndo = false,
    this.canRedo = false,
    this.undoCount = 0,
    this.redoCount = 0,
  }) : assert(
          draftObjects == null || draftObject == null,
          'Specify either draftObjects or draftObject, not both.',
        );

  CanvasEngineState copyWith({
    CanvasScene? scene,
    List<CanvasObject>? draftObjects,
    CanvasObject? draftObject,
    bool clearDraft = false,
    bool clearDrafts = false,
    Rect? marqueeRect,
    bool clearMarquee = false,
    ReferenceImage? referenceImage,
    bool clearReferenceImage = false,
    String? statusNotice,
    bool clearStatusNotice = false,
    bool? showPathNodesInSelectMode,
    bool? canUndo,
    bool? canRedo,
    int? undoCount,
    int? redoCount,
  }) {
    final List<CanvasObject>? resolvedDrafts;
    if (clearDraft || clearDrafts) {
      resolvedDrafts = null;
    } else if (draftObjects != null) {
      resolvedDrafts = draftObjects;
    } else if (draftObject != null) {
      resolvedDrafts = [draftObject];
    } else {
      resolvedDrafts = this.draftObjects;
    }

    return CanvasEngineState(
      scene: scene ?? this.scene,
      draftObjects: resolvedDrafts,
      marqueeRect: clearMarquee ? null : (marqueeRect ?? this.marqueeRect),
      referenceImage: clearReferenceImage
          ? null
          : (referenceImage ?? this.referenceImage),
      statusNotice: clearStatusNotice ? null : (statusNotice ?? this.statusNotice),
      showPathNodesInSelectMode:
          showPathNodesInSelectMode ?? this.showPathNodesInSelectMode,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      undoCount: undoCount ?? this.undoCount,
      redoCount: redoCount ?? this.redoCount,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CanvasEngineState &&
        other.scene == scene &&
        listEquals(other.draftObjects, draftObjects) &&
        other.marqueeRect == marqueeRect &&
        other.referenceImage == referenceImage &&
        other.statusNotice == statusNotice &&
        other.showPathNodesInSelectMode == showPathNodesInSelectMode &&
        other.canUndo == canUndo &&
        other.canRedo == canRedo &&
        other.undoCount == undoCount &&
        other.redoCount == redoCount;
  }

  @override
  int get hashCode => Object.hash(
        scene,
        draftObjects,
        marqueeRect,
        referenceImage,
        statusNotice,
        showPathNodesInSelectMode,
        canUndo,
        canRedo,
        undoCount,
        redoCount,
      );
}

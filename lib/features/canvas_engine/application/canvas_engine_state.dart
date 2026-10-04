import 'package:flutter/foundation.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/reference_image.dart';

/// Immutable snapshot representing the complete reactive state of the canvas engine.
@immutable
class CanvasEngineState {
  /// The persistent scene graph (objects, viewport, selection).
  final CanvasScene scene;

  /// An optional transient preview object rendered during an active gesture
  /// (e.g. while dragging to create a rectangle or moving an object).
  final CanvasObject? draftObject;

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

  const CanvasEngineState({
    this.scene = const CanvasScene(objects: []),
    this.draftObject,
    this.referenceImage,
    this.canUndo = false,
    this.canRedo = false,
    this.undoCount = 0,
    this.redoCount = 0,
  });

  CanvasEngineState copyWith({
    CanvasScene? scene,
    CanvasObject? draftObject,
    bool clearDraft = false,
    ReferenceImage? referenceImage,
    bool clearReferenceImage = false,
    bool? canUndo,
    bool? canRedo,
    int? undoCount,
    int? redoCount,
  }) {
    return CanvasEngineState(
      scene: scene ?? this.scene,
      draftObject: clearDraft ? null : (draftObject ?? this.draftObject),
      referenceImage: clearReferenceImage
          ? null
          : (referenceImage ?? this.referenceImage),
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
        other.draftObject == draftObject &&
        other.referenceImage == referenceImage &&
        other.canUndo == canUndo &&
        other.canRedo == canRedo &&
        other.undoCount == undoCount &&
        other.redoCount == redoCount;
  }

  @override
  int get hashCode => Object.hash(
        scene,
        draftObject,
        referenceImage,
        canUndo,
        canRedo,
        undoCount,
        redoCount,
      );
}

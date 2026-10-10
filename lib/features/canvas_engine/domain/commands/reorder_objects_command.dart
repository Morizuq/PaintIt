import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Atomically reorders the visual layer stack (Z-index sequence)
/// in the canvas scene, supporting single-step undo and redo.
class ReorderObjectsCommand implements CanvasCommand {
  final List<CanvasObject> oldObjects;
  final List<CanvasObject> newObjects;

  const ReorderObjectsCommand({
    required this.oldObjects,
    required this.newObjects,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    return scene.copyWith(objects: newObjects);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    return scene.copyWith(objects: oldObjects);
  }
}

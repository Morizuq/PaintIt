import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Atomically inserts multiple objects into the canvas scene and updates selection,
/// supporting single-step undo and redo.
class AddObjectsCommand implements CanvasCommand {
  final List<CanvasObject> addedObjects;

  const AddObjectsCommand({required this.addedObjects});

  @override
  CanvasScene execute(CanvasScene scene) {
    return scene.copyWith(
      objects: [...scene.objects, ...addedObjects],
      selectedIds: {for (final obj in addedObjects) obj.id},
    );
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final Set<String> addedIds = {for (final obj in addedObjects) obj.id};
    return scene.copyWith(
      objects: scene.objects.where((obj) => !addedIds.contains(obj.id)).toList(),
      selectedIds: {},
    );
  }
}

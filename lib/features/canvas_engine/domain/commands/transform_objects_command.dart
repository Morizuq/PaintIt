import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Replaces one or more objects in the scene after geometric transformation
/// (rotation, inversion, curving), retaining full undo/redo capabilities.
class TransformObjectsCommand implements CanvasCommand {
  final Map<String, CanvasObject> oldObjects;
  final Map<String, CanvasObject> newObjects;

  TransformObjectsCommand({
    required List<CanvasObject> oldList,
    required List<CanvasObject> newList,
  })  : oldObjects = {for (final obj in oldList) obj.id: obj},
        newObjects = {for (final obj in newList) obj.id: obj};

  factory TransformObjectsCommand.single({
    required CanvasObject oldObject,
    required CanvasObject newObject,
  }) {
    return TransformObjectsCommand(
      oldList: [oldObject],
      newList: [newObject],
    );
  }

  @override
  CanvasScene execute(CanvasScene scene) {
    final updatedObjects = scene.objects.map((obj) {
      return newObjects[obj.id] ?? obj;
    }).toList();
    return scene.copyWith(objects: updatedObjects);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final revertedObjects = scene.objects.map((obj) {
      return oldObjects[obj.id] ?? obj;
    }).toList();
    return scene.copyWith(objects: revertedObjects);
  }
}

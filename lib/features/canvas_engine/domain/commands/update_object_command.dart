import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'canvas_command.dart';

/// Replaces an existing object in the scene with an updated version,
/// retaining full undo/redo capability.
class UpdateObjectCommand implements CanvasCommand {
  final CanvasObject oldObject;
  final CanvasObject newObject;

  const UpdateObjectCommand({
    required this.oldObject,
    required this.newObject,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    final updatedObjects = scene.objects.map((obj) {
      return obj.id == newObject.id ? newObject : obj;
    }).toList();
    return scene.copyWith(objects: updatedObjects);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final revertedObjects = scene.objects.map((obj) {
      return obj.id == oldObject.id ? oldObject : obj;
    }).toList();
    return scene.copyWith(objects: revertedObjects);
  }
}

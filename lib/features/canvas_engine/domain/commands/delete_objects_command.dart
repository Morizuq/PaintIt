import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

import 'canvas_command.dart';

class DeleteObjectsCommand implements CanvasCommand {
  final List<CanvasObject> deletedObjects;
  final Set<String> deletedIds;

  DeleteObjectsCommand({required this.deletedObjects})
    : deletedIds = {for (final object in deletedObjects) object.id};

  @override
  CanvasScene execute(CanvasScene scene) {
    final newObjects = scene.objects
        .where((object) => !deletedIds.contains(object.id))
        .toList();
    return scene.copyWith(objects: newObjects);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final newObjects = [...scene.objects, ...deletedObjects];
    return scene.copyWith(objects: newObjects);
  }
}

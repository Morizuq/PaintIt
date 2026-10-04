import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

import 'canvas_command.dart';

class AddObjectCommand implements CanvasCommand {
  final CanvasObject object;

  const AddObjectCommand({required this.object});

  @override
  CanvasScene execute(CanvasScene scene) {
    return scene.copyWith(objects: [...scene.objects, object]);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    return scene.copyWith(
      objects: scene.objects
          .where((object) => object.id != this.object.id)
          .toList(),
    );
  }
}

import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Atomically reparents or moves layers within and across groups,
/// and updates their visual z-order in the scene hierarchy.
class MoveLayerHierarchyCommand implements CanvasCommand {
  final List<CanvasObject> oldObjects;
  final List<CanvasObject> newObjects;
  final Map<String, Set<String>> oldGroups;
  final Map<String, Set<String>> newGroups;

  const MoveLayerHierarchyCommand({
    required this.oldObjects,
    required this.newObjects,
    required this.oldGroups,
    required this.newGroups,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    return scene.copyWith(
      objects: newObjects,
      groups: newGroups,
    );
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    return scene.copyWith(
      objects: oldObjects,
      groups: oldGroups,
    );
  }
}

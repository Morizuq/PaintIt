import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Dissolves one or more persistent logical groups back into independent objects.
class UngroupObjectsCommand implements CanvasCommand {
  final Map<String, Set<String>> removedGroups;

  const UngroupObjectsCommand({
    required this.removedGroups,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    final updatedGroups = Map<String, Set<String>>.from(scene.groups);
    for (final id in removedGroups.keys) {
      updatedGroups.remove(id);
    }
    return scene.copyWith(groups: updatedGroups);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final updatedGroups = Map<String, Set<String>>.from(scene.groups)..addAll(removedGroups);
    return scene.copyWith(groups: updatedGroups);
  }
}

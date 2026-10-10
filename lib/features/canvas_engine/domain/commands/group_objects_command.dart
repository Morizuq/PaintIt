import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Binds multiple canvas objects into a persistent logical group.
class GroupObjectsCommand implements CanvasCommand {
  final String groupId;
  final Set<String> memberIds;

  const GroupObjectsCommand({
    required this.groupId,
    required this.memberIds,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    final updatedGroups = Map<String, Set<String>>.from(scene.groups);
    updatedGroups[groupId] = memberIds;
    return scene.copyWith(groups: updatedGroups);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final updatedGroups = Map<String, Set<String>>.from(scene.groups)..remove(groupId);
    return scene.copyWith(groups: updatedGroups);
  }
}

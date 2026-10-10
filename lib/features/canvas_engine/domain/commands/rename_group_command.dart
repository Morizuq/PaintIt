import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Atomically updates a logical group's display name, supporting undo/redo.
class RenameGroupCommand implements CanvasCommand {
  final String groupId;
  final String? oldName;
  final String newName;

  const RenameGroupCommand({
    required this.groupId,
    required this.oldName,
    required this.newName,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    final updatedNames = Map<String, String>.from(scene.groupNames);
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      updatedNames.remove(groupId);
    } else {
      updatedNames[groupId] = trimmed;
    }
    return scene.copyWith(groupNames: updatedNames);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final updatedNames = Map<String, String>.from(scene.groupNames);
    if (oldName == null || oldName!.trim().isEmpty) {
      updatedNames.remove(groupId);
    } else {
      updatedNames[groupId] = oldName!.trim();
    }
    return scene.copyWith(groupNames: updatedNames);
  }
}

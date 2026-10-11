import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Dissolves one or more persistent logical groups back into independent objects.
class UngroupObjectsCommand implements CanvasCommand {
  final Map<String, Set<String>> removedGroups;

  const UngroupObjectsCommand({required this.removedGroups});

  @override
  CanvasScene execute(CanvasScene scene) {
    final updatedGroups = Map<String, Set<String>>.from(scene.groups);
    for (final entry in removedGroups.entries) {
      final subGroupId = entry.key;
      final members = entry.value;
      updatedGroups.remove(subGroupId);

      // If this was a subgroup inside a parent group, hoist members up to parent
      for (final parentEntry in updatedGroups.entries) {
        if (parentEntry.value.contains(subGroupId)) {
          final parentMembers = Set<String>.from(parentEntry.value);
          parentMembers.remove(subGroupId);
          parentMembers.addAll(members);
          updatedGroups[parentEntry.key] = parentMembers;
        }
      }
    }
    return scene.copyWith(groups: updatedGroups);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final updatedGroups = Map<String, Set<String>>.from(scene.groups)
      ..addAll(removedGroups);
    for (final entry in removedGroups.entries) {
      final subGroupId = entry.key;
      final members = entry.value;
      for (final parentEntry in updatedGroups.entries) {
        if (parentEntry.key != subGroupId &&
            parentEntry.value.containsAll(members)) {
          final parentMembers = Set<String>.from(parentEntry.value);
          parentMembers.removeAll(members);
          parentMembers.add(subGroupId);
          updatedGroups[parentEntry.key] = parentMembers;
        }
      }
    }
    return scene.copyWith(groups: updatedGroups);
  }
}

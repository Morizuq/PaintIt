import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Binds multiple canvas objects or subgroups into a persistent logical group.
class GroupObjectsCommand implements CanvasCommand {
  final String groupId;
  final Set<String> memberIds;
  final String? parentGroupId;

  const GroupObjectsCommand({
    required this.groupId,
    required this.memberIds,
    this.parentGroupId,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    final updatedGroups = Map<String, Set<String>>.from(scene.groups);
    final String? resolvedParent =
        parentGroupId ?? _findCommonParent(scene, memberIds);
    if (resolvedParent != null && updatedGroups.containsKey(resolvedParent)) {
      final updatedParentMembers = Set<String>.from(
        updatedGroups[resolvedParent]!,
      );
      updatedParentMembers.removeAll(memberIds);
      final consumedSubgroups = <String>[];
      for (final child in updatedParentMembers.where(updatedGroups.containsKey)) {
        final leaves = scene.resolveLeafObjectIds(child);
        if (leaves.isNotEmpty && memberIds.containsAll(leaves)) {
          consumedSubgroups.add(child);
        }
      }
      updatedParentMembers.removeAll(consumedSubgroups);
      updatedParentMembers.add(groupId);
      updatedGroups[resolvedParent] = updatedParentMembers;
    }
    updatedGroups[groupId] = memberIds;
    return scene.copyWith(groups: updatedGroups);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final String? resolvedParent =
        parentGroupId ?? scene.getParentGroupId(groupId);
    final updatedGroups = Map<String, Set<String>>.from(scene.groups)
      ..remove(groupId);
    if (resolvedParent != null && updatedGroups.containsKey(resolvedParent)) {
      final updatedParentMembers = Set<String>.from(
        updatedGroups[resolvedParent]!,
      );
      updatedParentMembers.remove(groupId);
      updatedParentMembers.addAll(memberIds);
      updatedGroups[resolvedParent] = updatedParentMembers;
    }
    return scene.copyWith(groups: updatedGroups);
  }

  String? _findCommonParent(CanvasScene scene, Set<String> members) {
    if (members.isEmpty) return null;

    // 1. Immediate parent check
    String? immediate;
    bool allSameImmediate = true;
    for (final m in members) {
      final p = scene.getParentGroupId(m);
      if (p == null) {
        allSameImmediate = false;
        break;
      }
      if (immediate == null) {
        immediate = p;
      } else if (immediate != p) {
        allSameImmediate = false;
        break;
      }
    }
    if (allSameImmediate && immediate != null) {
      return immediate;
    }

    // 2. Lowest Common Ancestor (LCA)
    List<String>? candidateAncestors;
    for (final m in members) {
      final List<String> ancestors = [];
      String? curr = scene.getParentGroupId(m);
      final Set<String> visited = {};
      while (curr != null && !visited.contains(curr)) {
        ancestors.add(curr);
        visited.add(curr);
        curr = scene.getParentGroupId(curr);
      }
      if (ancestors.isEmpty) return null;
      if (candidateAncestors == null) {
        candidateAncestors = ancestors;
      } else {
        candidateAncestors =
            candidateAncestors.where(ancestors.contains).toList();
        if (candidateAncestors.isEmpty) return null;
      }
    }

    return candidateAncestors?.firstOrNull;
  }
}

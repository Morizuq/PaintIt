import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';

/// Atomically decomposes a compound [PathObject] into multiple independent [PathObject]s,
/// preserving relative layer positioning, optionally grouping the resulting parts,
/// and supporting single-step undo and redo.
class SplitPathCommand implements CanvasCommand {
  final PathObject originalObject;
  final List<PathObject> newObjects;
  final String? groupId;

  const SplitPathCommand({
    required this.originalObject,
    required this.newObjects,
    this.groupId,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    final List<CanvasObject> updatedObjects = [];
    bool inserted = false;

    for (final obj in scene.objects) {
      if (obj.id == originalObject.id) {
        updatedObjects.addAll(newObjects);
        inserted = true;
      } else {
        updatedObjects.add(obj);
      }
    }

    if (!inserted) {
      updatedObjects.addAll(newObjects);
    }

    final Map<String, Set<String>> updatedGroups = {
      for (final entry in scene.groups.entries)
        entry.key: Set<String>.from(entry.value),
    };

    // If original object belonged to any group, replace it with constituent parts
    for (final entry in updatedGroups.entries) {
      if (entry.value.contains(originalObject.id)) {
        entry.value.remove(originalObject.id);
        entry.value.addAll(newObjects.map((o) => o.id));
      }
    }

    // Register new group if created
    if (groupId != null && newObjects.isNotEmpty) {
      updatedGroups[groupId!] = newObjects.map((o) => o.id).toSet();
    }

    return scene.copyWith(
      objects: updatedObjects,
      groups: updatedGroups,
      selectedIds: {for (final obj in newObjects) obj.id},
    );
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final Set<String> newIds = {for (final obj in newObjects) obj.id};
    final List<CanvasObject> restoredObjects = [];
    bool restored = false;

    for (final obj in scene.objects) {
      if (newIds.contains(obj.id)) {
        if (!restored) {
          restoredObjects.add(originalObject);
          restored = true;
        }
      } else {
        restoredObjects.add(obj);
      }
    }

    if (!restored) {
      restoredObjects.add(originalObject);
    }

    final Map<String, Set<String>> updatedGroups = {
      for (final entry in scene.groups.entries)
        entry.key: Set<String>.from(entry.value),
    };

    if (groupId != null) {
      updatedGroups.remove(groupId);
    }

    for (final entry in updatedGroups.entries) {
      if (entry.value.any(newIds.contains)) {
        entry.value.removeAll(newIds);
        entry.value.add(originalObject.id);
      }
    }

    return scene.copyWith(
      objects: restoredObjects,
      groups: updatedGroups,
      selectedIds: {originalObject.id},
    );
  }
}

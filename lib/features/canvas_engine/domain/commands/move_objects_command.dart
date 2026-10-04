import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:flutter/material.dart';

import 'canvas_command.dart';

class MoveObjectsCommand implements CanvasCommand {
  final Map<String, Offset> oldPositions;
  final Map<String, Offset> newPositions;

  const MoveObjectsCommand({
    required this.oldPositions,
    required this.newPositions,
  });

  @override
  CanvasScene execute(CanvasScene scene) {
    final newObjects = scene.objects.map((object) {
      final newPosition = newPositions[object.id];
      if (newPosition != null) {
        return object.copyWithPosition(newPosition);
      }
      return object;
    }).toList();
    return scene.copyWith(objects: newObjects);
  }

  @override
  CanvasScene undo(CanvasScene scene) {
    final newObjects = scene.objects.map((object) {
      final oldPosition = oldPositions[object.id];
      if (oldPosition != null) {
        return object.copyWithPosition(oldPosition);
      }
      return object;
    }).toList();
    return scene.copyWith(objects: newObjects);
  }
}

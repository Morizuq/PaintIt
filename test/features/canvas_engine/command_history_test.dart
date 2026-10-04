import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/command_history.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CommandHistory', () {
    late CommandHistory history;
    late CanvasScene initialScene;
    late CircleObject circle1;

    setUp(() {
      history = CommandHistory(maxCapacity: 3);
      initialScene = const CanvasScene(objects: []);
      circle1 = const CircleObject(
        id: 'circle_1',
        position: Offset(10, 10),
        radius: 20,
      );
    });

    test('execute adds command to undo stack and clears redo stack', () {
      final scene1 = history.execute(
        AddObjectCommand(object: circle1),
        initialScene,
      );

      expect(scene1.objects.length, 1);
      expect(history.canUndo, isTrue);
      expect(history.canRedo, isFalse);
      expect(history.undoCount, 1);
      expect(history.redoCount, 0);
    });

    test('undo restores previous scene and enables redo', () {
      final scene1 = history.execute(
        AddObjectCommand(object: circle1),
        initialScene,
      );

      final undoneScene = history.undo(scene1);
      expect(undoneScene.objects.isEmpty, isTrue);
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isTrue);
      expect(history.redoCount, 1);
    });

    test('redo re-applies undone command', () {
      final scene1 = history.execute(
        AddObjectCommand(object: circle1),
        initialScene,
      );

      final undoneScene = history.undo(scene1);
      final redoneScene = history.redo(undoneScene);

      expect(redoneScene.objects.length, 1);
      expect(redoneScene.objects.first.id, 'circle_1');
      expect(history.canUndo, isTrue);
      expect(history.canRedo, isFalse);
    });

    test('executing a new command clears redo stack', () {
      final scene1 = history.execute(
        AddObjectCommand(object: circle1),
        initialScene,
      );
      final undoneScene = history.undo(scene1);
      expect(history.canRedo, isTrue);

      final circle2 = const CircleObject(
        id: 'circle_2',
        position: Offset(50, 50),
        radius: 10,
      );
      history.execute(AddObjectCommand(object: circle2), undoneScene);

      expect(history.canRedo, isFalse);
      expect(history.redoCount, 0);
    });

    test('bounds history to maxCapacity', () {
      var currentScene = initialScene;
      for (int i = 0; i < 5; i++) {
        final circle = CircleObject(
          id: 'circle_$i',
          position: Offset(i * 10.0, i * 10.0),
          radius: 10,
        );
        currentScene = history.execute(
          AddObjectCommand(object: circle),
          currentScene,
        );
      }

      // Max capacity is 3, so only 3 commands are retained
      expect(history.undoCount, 3);
      expect(history.undoStack.length, 3);
    });

    test('clear empties both undo and redo stacks', () {
      final scene1 = history.execute(
        AddObjectCommand(object: circle1),
        initialScene,
      );
      history.undo(scene1);
      expect(history.canRedo, isTrue);

      history.clear();
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isFalse);
      expect(history.undoCount, 0);
      expect(history.redoCount, 0);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_clipboard.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

void main() {
  setUp(() {
    CanvasClipboard.clear();
  });

  group('CanvasClipboard Domain Tests', () {
    test('initially has no data', () {
      expect(CanvasClipboard.hasData, isFalse);
      expect(CanvasClipboard.buffer, isEmpty);
    });

    test('copy stores objects in buffer', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(10, 20),
        size: const Size(50, 50),
      );

      CanvasClipboard.copy([rect]);
      expect(CanvasClipboard.hasData, isTrue);
      expect(CanvasClipboard.buffer.length, 1);
      expect(CanvasClipboard.buffer.first.id, 'rect_1');
    });

    test('paste cascades offset across sequential calls', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(10, 20),
        size: const Size(50, 50),
      );

      CanvasClipboard.copy([rect]);

      // First paste: (+20, +20)
      final paste1 = CanvasClipboard.paste();
      expect(paste1.length, 1);
      expect(paste1.first.position, const Offset(30, 40));
      expect(paste1.first.id, isNot('rect_1'));

      // Second paste: (+40, +40)
      final paste2 = CanvasClipboard.paste();
      expect(paste2.length, 1);
      expect(paste2.first.position, const Offset(50, 60));
    });

    test('duplicate clones selection immediately without overwriting clipboard buffer', () {
      final circle = CircleObject(
        id: 'circle_1',
        position: const Offset(100, 100),
        radius: 25,
      );

      final duplicates = CanvasClipboard.duplicate([circle], offset: const Offset(15, 15));
      expect(duplicates.length, 1);
      expect(duplicates.first.position, const Offset(115, 115));
      expect(duplicates.first.id, isNot('circle_1'));

      // Clipboard buffer remains empty
      expect(CanvasClipboard.hasData, isFalse);
    });

    test('correctly clones LineObject updating both endpoints', () {
      final line = LineObject(
        id: 'line_1',
        position: const Offset(0, 0),
        end: const Offset(100, 50),
      );

      final clones = CanvasClipboard.duplicate([line], offset: const Offset(20, 20));
      expect(clones.length, 1);
      final clonedLine = clones.first as LineObject;

      expect(clonedLine.position, const Offset(20, 20));
      expect(clonedLine.end, const Offset(120, 70));
    });
  });

  group('AddObjectsCommand Tests', () {
    test('atomically adds multiple objects and selects them with undo support', () {
      final obj1 = RectangleObject(
        id: 'obj_1',
        position: const Offset(0, 0),
        size: const Size(10, 10),
      );
      final obj2 = CircleObject(
        id: 'obj_2',
        position: const Offset(50, 50),
        radius: 10,
      );

      final scene = const CanvasScene(objects: []);
      final command = AddObjectsCommand(addedObjects: [obj1, obj2]);

      final executed = command.execute(scene);
      expect(executed.objects.length, 2);
      expect(executed.selectedIds, {'obj_1', 'obj_2'});

      final undone = command.undo(executed);
      expect(undone.objects, isEmpty);
      expect(undone.selectedIds, isEmpty);
    });
  });

  group('CanvasController Clipboard & Duplication Workflow Tests', () {
    test('Ctrl+C, Ctrl+V copies and pastes selection with undo/redo', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(canvasControllerProvider.notifier);

      final rect = RectangleObject(
        id: 'original_rect',
        position: const Offset(10, 10),
        size: const Size(50, 50),
      );

      // Add object to scene and select it
      controller.executeCommand(AddObjectsCommand(addedObjects: [rect]));
      controller.setSelectedIds({'original_rect'});

      // Copy selection
      controller.copySelection();
      expect(CanvasClipboard.hasData, isTrue);

      // Paste
      controller.paste();
      final sceneAfterPaste = container.read(canvasControllerProvider).scene;
      expect(sceneAfterPaste.objects.length, 2);
      expect(sceneAfterPaste.selectedIds.length, 1);
      expect(sceneAfterPaste.selectedIds.first, isNot('original_rect'));

      // Undo removes the pasted copy and selection
      controller.undo();
      final sceneAfterUndo = container.read(canvasControllerProvider).scene;
      expect(sceneAfterUndo.objects.length, 1);
      expect(sceneAfterUndo.objects.first.id, 'original_rect');
    });

    test('Ctrl+D duplicates selection immediately with single-step undo', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(canvasControllerProvider.notifier);

      final circle = CircleObject(
        id: 'c_orig',
        position: const Offset(20, 20),
        radius: 15,
      );

      controller.executeCommand(AddObjectsCommand(addedObjects: [circle]));
      controller.setSelectedIds({'c_orig'});

      // Duplicate
      controller.duplicateSelection();
      final state = container.read(canvasControllerProvider);
      expect(state.scene.objects.length, 2);

      // Newly duplicated object is selected and displaced by +20, +20
      final duplicatedObj = state.scene.selectedObject!;
      expect(duplicatedObj.position, const Offset(40, 40));

      // Undo
      controller.undo();
      expect(container.read(canvasControllerProvider).scene.objects.length, 1);
    });
  });
}

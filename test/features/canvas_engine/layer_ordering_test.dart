import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/reorder_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/layer_ordering_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

void main() {
  group('LayerOrderingEngine Tests', () {
    final shapeA = RectangleObject(id: 'A', position: Offset.zero, size: const Size(10, 10));
    final shapeB = CircleObject(id: 'B', position: Offset.zero, radius: 10);
    final shapeC = LineObject(id: 'C', position: Offset.zero, end: const Offset(10, 10));
    final shapeD = RectangleObject(id: 'D', position: Offset.zero, size: const Size(20, 20));

    final initialList = [shapeA, shapeB, shapeC, shapeD]; // Bottom-to-Top: A, B, C, D

    test('bringToFront moves selected object to end of list (top-most layer)', () {
      // Shape A was at the very bottom (under B, C, D)
      final reordered = LayerOrderingEngine.bringToFront(initialList, {'A'});
      expect(reordered.map((o) => o.id).toList(), ['B', 'C', 'D', 'A']);
    });

    test('sendToBack moves selected object to start of list (bottom-most layer)', () {
      // Shape D was at the very top (above A, B, C)
      final reordered = LayerOrderingEngine.sendToBack(initialList, {'D'});
      expect(reordered.map((o) => o.id).toList(), ['D', 'A', 'B', 'C']);
    });

    test('bringForward swaps selected object with the item immediately above it', () {
      // Shape B is below C. Bringing B forward should place it above C: [A, C, B, D]
      final reordered = LayerOrderingEngine.bringForward(initialList, {'B'});
      expect(reordered.map((o) => o.id).toList(), ['A', 'C', 'B', 'D']);
    });

    test('bringForward does nothing when selected object is already at top', () {
      final reordered = LayerOrderingEngine.bringForward(initialList, {'D'});
      expect(reordered.map((o) => o.id).toList(), ['A', 'B', 'C', 'D']);
    });

    test('sendBackward swaps selected object with the item immediately below it', () {
      // Shape C is above B. Sending C backward should place it below B: [A, C, B, D]
      final reordered = LayerOrderingEngine.sendBackward(initialList, {'C'});
      expect(reordered.map((o) => o.id).toList(), ['A', 'C', 'B', 'D']);
    });

    test('sendBackward does nothing when selected object is already at bottom', () {
      final reordered = LayerOrderingEngine.sendBackward(initialList, {'A'});
      expect(reordered.map((o) => o.id).toList(), ['A', 'B', 'C', 'D']);
    });

    test('bringToFront with multiple selections preserves their relative order', () {
      // Select A and C in [A, B, C, D] -> should result in [B, D, A, C]
      final reordered = LayerOrderingEngine.bringToFront(initialList, {'A', 'C'});
      expect(reordered.map((o) => o.id).toList(), ['B', 'D', 'A', 'C']);
    });
  });

  group('ReorderObjectsCommand Tests', () {
    test('executes reordering and undoes back to original layer order', () {
      final shape1 = CircleObject(id: 'c1', position: Offset.zero, radius: 10);
      final shape2 = CircleObject(id: 'c2', position: Offset.zero, radius: 20);

      final scene = CanvasScene(objects: [shape1, shape2]);
      final command = ReorderObjectsCommand(
        oldObjects: [shape1, shape2],
        newObjects: [shape2, shape1],
      );

      final executed = command.execute(scene);
      expect(executed.objects.first.id, 'c2');
      expect(executed.objects.last.id, 'c1');

      final undone = command.undo(executed);
      expect(undone.objects.first.id, 'c1');
      expect(undone.objects.last.id, 'c2');
    });
  });

  group('CanvasController Layer Movement: Shape under circle to atop circle', () {
    test('bringToFront moves occluded shape atop the occluding circle with undo support', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(canvasControllerProvider.notifier);

      // User scenario: Green curve was drawn first (bottom), then large red circle (top)
      final greenCurve = LineObject(
        id: 'green_curve',
        position: const Offset(50, 50),
        end: const Offset(150, 150),
      );
      final redCircle = CircleObject(
        id: 'red_circle',
        position: const Offset(100, 100),
        radius: 80,
      );

      // Scene order: [green_curve (bottom), red_circle (top)]
      controller.executeCommand(
        AddObjectsCommand(addedObjects: [greenCurve, redCircle]),
      );

      final initialScene = container.read(canvasControllerProvider).scene;
      expect(initialScene.objects.first.id, 'green_curve');
      expect(initialScene.objects.last.id, 'red_circle');

      // Select the green curve underneath
      controller.setSelectedIds({'green_curve'});

      // Move the shape that is under the circle, atop of it!
      controller.bringToFront();

      final reorderedScene = container.read(canvasControllerProvider).scene;
      // Now green_curve is at the top of the stack, rendered atop red_circle!
      expect(reorderedScene.objects.first.id, 'red_circle');
      expect(reorderedScene.objects.last.id, 'green_curve');

      // Undo brings it back underneath
      controller.undo();
      final undoneScene = container.read(canvasControllerProvider).scene;
      expect(undoneScene.objects.first.id, 'green_curve');
      expect(undoneScene.objects.last.id, 'red_circle');
    });
  });
}

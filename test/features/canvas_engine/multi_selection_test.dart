import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/move_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';
import 'package:paintit/features/canvas_engine/domain/models/shape_resizer.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

void main() {
  group('Multi-Selection & Group Movement', () {
    late ProviderContainer container;
    late CanvasController controller;
    late CircleObject circle;
    late RectangleObject rect1;
    late RectangleObject rect2;

    setUp(() {
      container = ProviderContainer();
      controller = container.read(canvasControllerProvider.notifier);

      circle = const CircleObject(
        id: 'circle-1',
        position: Offset(100, 100),
        radius: 50,
        paintConfig: PaintConfig(color: Colors.red),
      );
      rect1 = RectangleObject(
        id: 'rect-1',
        position: const Offset(120, 120),
        size: const Size(60, 40),
        paintConfig: const PaintConfig(
          color: Colors.black,
          paintingStyle: PaintingStyle.fill,
        ),
      );
      rect2 = RectangleObject(
        id: 'rect-2',
        position: const Offset(120, 100),
        size: const Size(40, 80),
        paintConfig: const PaintConfig(
          color: Colors.black,
          paintingStyle: PaintingStyle.fill,
        ),
      );

      controller.executeCommand(AddObjectsCommand(addedObjects: [circle, rect1, rect2]));
    });

    tearDown(() {
      container.dispose();
    });

    test('selectAll selects all objects currently in the scene', () {
      controller.setSelectedIds({});
      expect(controller.state.scene.selectedIds, isEmpty);

      controller.selectAll();

      expect(controller.state.scene.selectedIds, equals({'circle-1', 'rect-1', 'rect-2'}));
      expect(controller.state.scene.selectedBounds, isNotNull);
    });

    test('selectAll on empty scene leaves selection empty', () {
      final emptyContainer = ProviderContainer();
      final emptyController = emptyContainer.read(canvasControllerProvider.notifier);
      emptyController.selectAll();
      expect(emptyController.state.scene.selectedIds, isEmpty);
      emptyContainer.dispose();
    });

    test('MoveObjectsCommand moves all grouped objects simultaneously and undoes cleanly', () {
      controller.selectAll();

      final initialPositions = {
        circle.id: circle.position,
        rect1.id: rect1.position,
        rect2.id: rect2.position,
      };

      const Offset delta = Offset(50, 75);
      final newPositions = {
        circle.id: circle.position + delta,
        rect1.id: rect1.position + delta,
        rect2.id: rect2.position + delta,
      };

      controller.executeCommand(
        MoveObjectsCommand(
          oldPositions: initialPositions,
          newPositions: newPositions,
        ),
      );

      final movedCircle = controller.state.scene.objects.firstWhere((o) => o.id == circle.id);
      final movedRect1 = controller.state.scene.objects.firstWhere((o) => o.id == rect1.id);
      final movedRect2 = controller.state.scene.objects.firstWhere((o) => o.id == rect2.id);

      expect(movedCircle.position, equals(const Offset(150, 175)));
      expect(movedRect1.position, equals(const Offset(170, 195)));
      expect(movedRect2.position, equals(const Offset(170, 175)));

      // Single-step atomic undo
      controller.undo();

      final undoneCircle = controller.state.scene.objects.firstWhere((o) => o.id == circle.id);
      expect(undoneCircle.position, equals(const Offset(100, 100)));
    });

    test('SelectTool preserves multi-selection when pointer clicks on an already selected object', () {
      final tool = SelectTool();
      controller.setSelectedIds({'circle-1', 'rect-1'});

      // Click on circle-1 (part of the selection)
      tool.onPointerDown(const Offset(80, 80), controller);

      // Both should remain selected and move together
      expect(controller.state.scene.selectedIds, containsAll(['circle-1', 'rect-1']));

      // Pointer move
      tool.onPointerMove(const Offset(110, 110), controller);
      expect(controller.state.draftObjects, isNotNull);
      expect(controller.state.draftObjects!.length, equals(2));

      // Pointer up commits the group move
      tool.onPointerUp(const Offset(110, 110), controller);
      expect(controller.state.draftObjects, isNull);
    });

    test('groupSelected and ungroupSelected manage persistent groups with undo/redo', () {
      controller.setSelectedIds({'rect-1', 'rect-2'});
      controller.groupSelected();

      expect(controller.state.scene.groups.length, equals(1));
      final groupId = controller.state.scene.groups.keys.first;
      expect(controller.state.scene.groups[groupId], equals({'rect-1', 'rect-2'}));
      expect(controller.state.scene.isGrouped('rect-1'), isTrue);

      // Deselect all
      controller.setSelectedIds({});

      // Now click on rect-1 using SelectTool: should automatically select both rect-1 and rect-2!
      final tool = SelectTool();
      tool.onPointerDown(const Offset(130, 130), controller);
      expect(controller.state.scene.selectedIds, equals({'rect-1', 'rect-2'}));

      // Ungroup
      controller.ungroupSelected();
      expect(controller.state.scene.groups, isEmpty);
      expect(controller.state.scene.isGrouped('rect-1'), isFalse);

      // Undo restores the group
      controller.undo();
      expect(controller.state.scene.groups.length, equals(1));

      // Redo ungroups again
      controller.redo();
      expect(controller.state.scene.groups, isEmpty);
    });

    test('ShapeResizer.resizeGroup scales all objects proportionally anchored to opposite corner', () {
      final initialBounds = Rect.fromPoints(
        const Offset(100, 100),
        const Offset(200, 200),
      );

      final resized = ShapeResizer.resizeGroup(
        objects: [circle, rect1],
        initialGroupBounds: initialBounds,
        handle: ResizeHandle.bottomRight,
        currentPoint: const Offset(150, 150), // half size (0.5 scale)
        proportional: true,
      );

      expect(resized.length, equals(2));
      final resizedCircle = resized[0] as CircleObject;
      final resizedRect = resized[1] as RectangleObject;

      // Circle radius scaled down proportionally
      expect(resizedCircle.radius, closeTo(25.0, 1.0));
      // Rect dimensions scaled down proportionally
      expect(resizedRect.size.width, closeTo(30.0, 1.0));
      expect(resizedRect.size.height, closeTo(20.0, 1.0));
    });
  });
}


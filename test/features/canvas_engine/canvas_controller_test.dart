import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/canvas_controller.dart';
import 'package:paintit/features/canvas_engine/application/tool_controller.dart';
import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/tools/rectangle_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

void main() {
  group('CanvasController', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('initial state has empty scene and false undo/redo flags', () {
      final state = container.read(canvasControllerProvider);

      expect(state.scene.objects, isEmpty);
      expect(state.scene.selectedIds, isEmpty);
      expect(state.draftObject, isNull);
      expect(state.canUndo, isFalse);
      expect(state.canRedo, isFalse);
    });

    test('executeCommand updates scene and enables undo', () {
      final controller = container.read(canvasControllerProvider.notifier);
      final rect = RectangleObject(
        id: 'r1',
        position: const Offset(10, 10),
        size: const Size(50, 50),
      );

      controller.executeCommand(AddObjectCommand(object: rect));

      final state = container.read(canvasControllerProvider);
      expect(state.scene.objects.length, 1);
      expect(state.scene.objects.first.id, 'r1');
      expect(state.canUndo, isTrue);
      expect(state.canRedo, isFalse);
    });

    test('undo and redo work correctly through controller', () {
      final controller = container.read(canvasControllerProvider.notifier);
      final rect = RectangleObject(
        id: 'r1',
        position: const Offset(10, 10),
        size: const Size(50, 50),
      );

      controller.executeCommand(AddObjectCommand(object: rect));
      expect(container.read(canvasControllerProvider).scene.objects.length, 1);

      // Undo
      controller.undo();
      var state = container.read(canvasControllerProvider);
      expect(state.scene.objects, isEmpty);
      expect(state.canUndo, isFalse);
      expect(state.canRedo, isTrue);

      // Redo
      controller.redo();
      state = container.read(canvasControllerProvider);
      expect(state.scene.objects.length, 1);
      expect(state.canUndo, isTrue);
      expect(state.canRedo, isFalse);
    });

    test('setDraftObject updates draft without mutating persistent scene', () {
      final controller = container.read(canvasControllerProvider.notifier);
      final draft = CircleObject(
        id: 'draft',
        position: const Offset(100, 100),
        radius: 25,
      );

      controller.setDraftObject(draft);

      var state = container.read(canvasControllerProvider);
      expect(state.draftObject, isNotNull);
      expect(state.draftObject!.id, 'draft');
      expect(state.scene.objects, isEmpty);

      controller.setDraftObject(null);
      state = container.read(canvasControllerProvider);
      expect(state.draftObject, isNull);
    });

    test('setSelectedIds updates selected set in scene', () {
      final controller = container.read(canvasControllerProvider.notifier);
      controller.setSelectedIds({'obj_1', 'obj_2'});

      final state = container.read(canvasControllerProvider);
      expect(state.scene.selectedIds, {'obj_1', 'obj_2'});
    });

    test('updateViewport updates pan and zoom scale', () {
      final controller = container.read(canvasControllerProvider.notifier);
      const newViewport = CanvasViewport(
        position: Offset(150, 200),
        zoomScale: 2.5,
      );

      controller.updateViewport(newViewport);

      final state = container.read(canvasControllerProvider);
      expect(state.scene.viewport.position, const Offset(150, 200));
      expect(state.scene.viewport.zoomScale, 2.5);
    });

    test('deleteSelected removes selected objects as an undoable command', () {
      final controller = container.read(canvasControllerProvider.notifier);
      final rect = RectangleObject(
        id: 'r1',
        position: const Offset(10, 10),
        size: const Size(50, 50),
      );

      controller.executeCommand(AddObjectCommand(object: rect));
      controller.setSelectedIds({'r1'});

      controller.deleteSelected();

      var state = container.read(canvasControllerProvider);
      expect(state.scene.objects, isEmpty);
      expect(state.scene.selectedIds, isEmpty);

      // Undo deletion
      controller.undo();
      state = container.read(canvasControllerProvider);
      expect(state.scene.objects.length, 1);
      expect(state.scene.objects.first.id, 'r1');
    });

    test('clearScene resets all scene state and empties command history', () {
      final controller = container.read(canvasControllerProvider.notifier);
      final rect = RectangleObject(
        id: 'r1',
        position: const Offset(10, 10),
        size: const Size(50, 50),
      );

      controller.executeCommand(AddObjectCommand(object: rect));
      controller.clearScene();

      final state = container.read(canvasControllerProvider);
      expect(state.scene.objects, isEmpty);
      expect(state.canUndo, isFalse);
      expect(state.canRedo, isFalse);
    });

    test(
      'integration: CanvasController directly drives RectangleTool and SelectTool',
      () {
        final controller = container.read(canvasControllerProvider.notifier);
        final rectTool = RectangleTool(
          paintConfig: const PaintConfig(paintingStyle: PaintingStyle.fill),
        );

        // 1. Create a rectangle via RectangleTool
        rectTool.onPointerDown(const Offset(10, 10), controller);
        rectTool.onPointerMove(const Offset(60, 50), controller);
        rectTool.onPointerUp(const Offset(60, 50), controller);

        var state = container.read(canvasControllerProvider);
        expect(state.scene.objects.length, 1);
        expect(state.scene.selectedIds.length, 1);

        // 2. Move the rectangle via SelectTool
        final selectTool = SelectTool();
        selectTool.onPointerDown(const Offset(20, 20), controller);
        selectTool.onPointerMove(const Offset(40, 30), controller);
        selectTool.onPointerUp(const Offset(40, 30), controller);

        state = container.read(canvasControllerProvider);
        final moved = state.scene.objects.first;
        expect(moved.position, const Offset(30, 20));

        // 3. Undo the move
        controller.undo();
        state = container.read(canvasControllerProvider);
        expect(state.scene.objects.first.position, const Offset(10, 10));
      },
    );

    test(
      'updates PathObject paintConfig and style via UpdateObjectCommand with undo/redo',
      () {
        final controller = container.read(canvasControllerProvider.notifier);
        final Path path = Path()..addRect(const Rect.fromLTWH(0, 0, 50, 50));
        final pathObj = PathObject(
          id: 'polygon_test',
          position: Offset.zero,
          path: path,
          paintConfig: const PaintConfig(
            color: Color(0xFFEA3338),
            paintingStyle: PaintingStyle.fill,
          ),
        );

        controller.executeCommand(AddObjectCommand(object: pathObj));

        // Update paint configuration to stroke and green
        final updatedObj = pathObj.copyWithPaintConfig(
          const PaintConfig(
            color: Color(0xFFB9FF66),
            paintingStyle: PaintingStyle.stroke,
            strokeWidth: 4.0,
          ),
        );
        controller.executeCommand(
          UpdateObjectCommand(oldObject: pathObj, newObject: updatedObj),
        );

        var state = container.read(canvasControllerProvider);
        final current = state.scene.objects.first;
        expect(current.paintConfig.color, const Color(0xFFB9FF66));
        expect(current.paintConfig.paintingStyle, PaintingStyle.stroke);
        expect(current.paintConfig.strokeWidth, 4.0);

        // Undo reverts to fill and red
        controller.undo();
        state = container.read(canvasControllerProvider);
        final reverted = state.scene.objects.first;
        expect(reverted.paintConfig.color, const Color(0xFFEA3338));
        expect(reverted.paintConfig.paintingStyle, PaintingStyle.fill);

        // Redo restores stroke and green
        controller.redo();
        state = container.read(canvasControllerProvider);
        final reapplied = state.scene.objects.first;
        expect(reapplied.paintConfig.color, const Color(0xFFB9FF66));
        expect(reapplied.paintConfig.paintingStyle, PaintingStyle.stroke);
      },
    );
  });

  group('ToolController', () {
    test('defaults to SelectTool and allows setting active tool', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initialTool = container.read(toolControllerProvider);
      expect(initialTool, isA<SelectTool>());

      final rectTool = RectangleTool();
      container.read(toolControllerProvider.notifier).setTool(rectTool);

      final updatedTool = container.read(toolControllerProvider);
      expect(updatedTool, isA<RectangleTool>());
    });
  });
}

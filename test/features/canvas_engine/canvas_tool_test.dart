import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Test mock implementation of CanvasToolContext for verification
class MockCanvasToolContext implements CanvasToolContext {
  @override
  CanvasScene currentScene;
  CanvasCommand? lastExecutedCommand;
  CanvasObject? currentDraftObject;
  Set<String> lastSelectedIds = {};

  MockCanvasToolContext({required this.currentScene});

  @override
  void executeCommand(CanvasCommand command) {
    lastExecutedCommand = command;
    currentScene = command.execute(currentScene);
  }

  @override
  void setDraftObject(CanvasObject? draft) {
    currentDraftObject = draft;
  }

  @override
  void setDraftObjects(List<CanvasObject>? drafts) {
    currentDraftObject = drafts?.isNotEmpty == true ? drafts!.first : null;
  }

  @override
  void setMarqueeRect(Rect? rect) {}

  @override
  void setSelectedIds(Set<String> selectedIds) {
    lastSelectedIds = selectedIds;
    currentScene = currentScene.copyWith(selectedIds: selectedIds);
  }
}

/// A sample Rectangle creation tool for unit testing the tool contract
class TestRectangleTool implements CanvasTool {
  Offset? _startPoint;

  @override
  String get name => 'Rectangle';

  @override
  void onPointerDown(Offset worldPoint, CanvasToolContext context) {
    _startPoint = worldPoint;
    context.setDraftObject(
      RectangleObject(
        id: 'draft',
        position: worldPoint,
        size: const Size(1, 1),
        paintConfig: const PaintConfig(color: Colors.blue),
      ),
    );
  }

  @override
  void onPointerMove(Offset worldPoint, CanvasToolContext context) {
    if (_startPoint == null) return;
    final rect = Rect.fromPoints(_startPoint!, worldPoint);
    context.setDraftObject(
      RectangleObject(
        id: 'draft',
        position: rect.topLeft,
        size: Size(
          rect.width <= 0 ? 1 : rect.width,
          rect.height <= 0 ? 1 : rect.height,
        ),
        paintConfig: const PaintConfig(color: Colors.blue),
      ),
    );
  }

  @override
  void onPointerUp(Offset worldPoint, CanvasToolContext context) {
    if (_startPoint == null) return;
    final rect = Rect.fromPoints(_startPoint!, worldPoint);
    context.setDraftObject(null); // Clear preview

    if (rect.width > 2 && rect.height > 2) {
      final newRect = RectangleObject(
        id: 'rect_${DateTime.now().millisecondsSinceEpoch}',
        position: rect.topLeft,
        size: rect.size,
      );
      context.executeCommand(AddObjectCommand(object: newRect));
    }
    _startPoint = null;
  }

  @override
  void onCancel(CanvasToolContext context) {
    _startPoint = null;
    context.setDraftObject(null);
  }
}

void main() {
  group('CanvasTool and CanvasToolContext', () {
    test('tool updates draft during drag and executes command on pointer up', () {
      final context = MockCanvasToolContext(
        currentScene: const CanvasScene(objects: []),
      );
      final tool = TestRectangleTool();

      // 1. Pointer Down
      tool.onPointerDown(const Offset(10, 10), context);
      expect(context.currentDraftObject, isNotNull);
      expect(context.currentDraftObject!.position, const Offset(10, 10));

      // 2. Pointer Move
      tool.onPointerMove(const Offset(60, 40), context);
      expect(context.currentDraftObject, isNotNull);
      final draft = context.currentDraftObject as RectangleObject;
      expect(draft.size, const Size(50, 30));

      // 3. Pointer Up
      tool.onPointerUp(const Offset(60, 40), context);
      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isA<AddObjectCommand>());
      expect(context.currentScene.objects.length, 1);
      final created = context.currentScene.objects.first as RectangleObject;
      expect(created.position, const Offset(10, 10));
      expect(created.size, const Size(50, 30));
    });

    test('onCancel clears draft and resets tool state', () {
      final context = MockCanvasToolContext(
        currentScene: const CanvasScene(objects: []),
      );
      final tool = TestRectangleTool();

      tool.onPointerDown(const Offset(10, 10), context);
      expect(context.currentDraftObject, isNotNull);

      tool.onCancel(context);
      expect(context.currentDraftObject, isNull);
      expect(context.currentScene.objects.isEmpty, isTrue);
    });
  });
}

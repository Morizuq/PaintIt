import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/features/canvas_engine/domain/commands/command_history.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

class _MockToolContext implements CanvasToolContext {
  CanvasScene _scene;
  CanvasObject? draft;
  final CommandHistory history = CommandHistory();

  _MockToolContext(this._scene);

  @override
  CanvasScene get currentScene => _scene;

  @override
  void executeCommand(command) {
    _scene = history.execute(command, _scene);
  }

  @override
  void setDraftObject(CanvasObject? d) {
    draft = d;
  }

  @override
  void setDraftObjects(List<CanvasObject>? drafts) {
    draft = drafts?.isNotEmpty == true ? drafts!.first : null;
  }

  @override
  void setMarqueeRect(Rect? rect) {}

  @override
  void setSelectedIds(Set<String> selectedIds) {
    _scene = _scene.copyWith(selectedIds: selectedIds);
  }
}

void main() {
  group('ResizeHandle Small Bounds Clamping Tests', () {
    test('clicking inside tiny bounds returns null, preserving interior for translation', () {
      // 20x6 rectangle (such as a letter bar in an imported logo)
      const bounds = Rect.fromLTWH(100, 100, 20, 6);
      const center = Offset(110, 103);

      final handle = ResizeHandle.hitTest(
        bounds,
        center,
        14.0,
        zoomScale: 1.0,
      );

      // Must NOT claim corner resize handle when clicking inside small bounds
      expect(handle, isNull);
    });

    test('clicking outside corner within tolerance successfully grabs corner handle', () {
      const bounds = Rect.fromLTWH(100, 100, 20, 6);
      // Click 5px outside top-left corner
      const outsideTopLeft = Offset(95, 95);

      final handle = ResizeHandle.hitTest(
        bounds,
        outsideTopLeft,
        14.0,
        zoomScale: 1.0,
      );

      expect(handle, equals(ResizeHandle.topLeft));
    });
  });

  group('SelectTool Small Shape Grabbing Tests', () {
    late PathObject smallBar;
    late CanvasScene scene;
    late _MockToolContext context;

    setUp(() {
      // Small 25x6 path object with 4 anchors (representing a letter piece like in the Tesla E)
      final path = Path()
        ..moveTo(100, 100)
        ..lineTo(125, 100)
        ..lineTo(125, 106)
        ..lineTo(100, 106)
        ..close();

      smallBar = PathObject(
        id: 'bar_1',
        position: const Offset(100, 100),
        path: path,
        commands: [
          PathCommand.moveTo(100, 100),
          PathCommand.lineTo(125, 100),
          PathCommand.lineTo(125, 106),
          PathCommand.lineTo(100, 106),
          PathCommand.close(),
        ],
      );

      scene = CanvasScene(
        objects: [smallBar],
        selectedIds: {smallBar.id},
        viewport: const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      context = _MockToolContext(scene);
    });

    test('clicking on small selected shape moves it without reshaping or resizing', () {
      final selectTool = SelectTool();
      const clickPoint = Offset(112.5, 103.0); // Exact center of the 25x6 bar

      // Pointer Down
      selectTool.onPointerDown(clickPoint, context);

      // Must NOT be resizing, rotating, or deforming nodes
      expect(selectTool.activeHandle, isNull);
      expect(selectTool.activeNode, isNull);
      expect(selectTool.isRotating, isFalse);

      // Pointer Move by (30, 20)
      const movePoint = Offset(142.5, 123.0);
      selectTool.onPointerMove(movePoint, context);

      expect(context.draft, isNotNull);
      // The draft moved by +30, +20
      expect(context.draft!.position, equals(const Offset(130, 120)));

      // Pointer Up commits the move
      selectTool.onPointerUp(movePoint, context);

      final finalObj = context.currentScene.objects.first;
      expect(finalObj.position, equals(const Offset(130, 120)));
      expect(finalObj.bounds.width, equals(smallBar.bounds.width));
      expect(finalObj.bounds.height, equals(smallBar.bounds.height));
    });
  });
}

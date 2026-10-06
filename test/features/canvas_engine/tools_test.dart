import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/move_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/commands/update_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/tools/arc_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/circle_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/line_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/rectangle_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';

class MockToolContext implements CanvasToolContext {
  @override
  CanvasScene currentScene;
  CanvasCommand? lastExecutedCommand;
  CanvasObject? currentDraftObject;
  Set<String> lastSelectedIds = {};

  List<CanvasObject>? currentDraftObjects;
  Rect? currentMarqueeRect;

  MockToolContext({required this.currentScene});

  @override
  void executeCommand(CanvasCommand command) {
    lastExecutedCommand = command;
    currentScene = command.execute(currentScene);
  }

  @override
  void setDraftObject(CanvasObject? draft) {
    currentDraftObject = draft;
    currentDraftObjects = draft != null ? [draft] : null;
  }

  @override
  void setDraftObjects(List<CanvasObject>? drafts) {
    currentDraftObjects = drafts;
    currentDraftObject = drafts?.isNotEmpty == true ? drafts!.first : null;
  }

  @override
  void setMarqueeRect(Rect? rect) {
    currentMarqueeRect = rect;
  }

  @override
  void setSelectedIds(Set<String> selectedIds) {
    lastSelectedIds = selectedIds;
    currentScene = currentScene.copyWith(selectedIds: selectedIds);
  }
}

void main() {
  group('SelectTool', () {
    late RectangleObject rect1;
    late CircleObject circle1;
    late CanvasScene initialScene;

    setUp(() {
      rect1 = RectangleObject(
        id: 'r1',
        position: const Offset(10, 10),
        size: const Size(100, 100),
        paintConfig: const PaintConfig(paintingStyle: PaintingStyle.fill),
      );
      circle1 = CircleObject(
        id: 'c1',
        position: const Offset(300, 300),
        radius: 50,
      );
      initialScene = CanvasScene(objects: [rect1, circle1]);
    });

    test('clicking an unselected object selects it', () {
      final context = MockToolContext(currentScene: initialScene);
      final tool = SelectTool();

      tool.onPointerDown(const Offset(50, 50), context);
      expect(context.currentScene.selectedIds, {'r1'});
    });

    test('clicking empty canvas clears selection', () {
      final sceneWithSelection = initialScene.copyWith(selectedIds: {'r1'});
      final context = MockToolContext(currentScene: sceneWithSelection);
      final tool = SelectTool();

      tool.onPointerDown(const Offset(500, 500), context);
      expect(context.currentScene.selectedIds, isEmpty);
    });

    test('dragging a selected object dispatches MoveObjectsCommand', () {
      final context = MockToolContext(currentScene: initialScene);
      final tool = SelectTool();

      // Click on rect1
      tool.onPointerDown(const Offset(50, 50), context);
      expect(context.currentScene.selectedIds, {'r1'});

      // Drag by (30, 20)
      tool.onPointerMove(const Offset(80, 70), context);
      tool.onPointerUp(const Offset(80, 70), context);

      expect(context.lastExecutedCommand, isA<MoveObjectsCommand>());
      final movedRect = context.currentScene.objects.firstWhere((o) => o.id == 'r1');
      expect(movedRect.position, const Offset(40, 30));
    });

    test('micro-jitter without significant movement does not dispatch MoveObjectsCommand', () {
      final context = MockToolContext(currentScene: initialScene);
      final tool = SelectTool();

      tool.onPointerDown(const Offset(50, 50), context);
      tool.onPointerMove(const Offset(50.5, 50.5), context); // < 1.5px
      tool.onPointerUp(const Offset(50.5, 50.5), context);

      expect(context.lastExecutedCommand, isNull);
    });

    test('onCancel resets drag without dispatching MoveObjectsCommand', () {
      final context = MockToolContext(currentScene: initialScene);
      final tool = SelectTool();

      tool.onPointerDown(const Offset(50, 50), context);
      tool.onPointerMove(const Offset(100, 100), context);
      tool.onCancel(context);

      expect(context.lastExecutedCommand, isNull);
      final unchangedRect = context.currentScene.objects.firstWhere((o) => o.id == 'r1');
      expect(unchangedRect.position, const Offset(10, 10));
    });

    test('dragging corner handle dispatches UpdateObjectCommand with resized object', () {
      final sceneWithSelected = initialScene.copyWith(selectedIds: {'r1'});
      final context = MockToolContext(currentScene: sceneWithSelected);
      final tool = SelectTool();

      // rect1 bounds: (10, 10) to (110, 110)
      // Click near bottomRight corner (110, 110)
      tool.onPointerDown(const Offset(110, 110), context);

      // Drag to (160, 160)
      tool.onPointerMove(const Offset(160, 160), context);
      expect(context.currentDraftObject, isNotNull);

      tool.onPointerUp(const Offset(160, 160), context);

      expect(context.lastExecutedCommand, isA<UpdateObjectCommand>());
      final resizedRect =
          context.currentScene.objects.firstWhere((o) => o.id == 'r1') as RectangleObject;
      expect(resizedRect.size.width, 150.0);
      expect(resizedRect.size.height, 150.0);
    });

    test('dragging one of multiple selected objects moves ALL selected objects simultaneously', () {
      final multiSelectedScene = initialScene.copyWith(selectedIds: {'r1', 'c1'});
      final context = MockToolContext(currentScene: multiSelectedScene);
      final tool = SelectTool();

      // Click on rect1 (r1 is at 10,10, circle c1 is at 300,300)
      tool.onPointerDown(const Offset(50, 50), context);
      expect(context.currentScene.selectedIds, {'r1', 'c1'});

      // Drag by delta (40, 30)
      tool.onPointerMove(const Offset(90, 80), context);

      // Verify drafts were generated for BOTH objects
      expect(context.currentDraftObjects?.length, 2);
      final draftR1 = context.currentDraftObjects!.firstWhere((o) => o.id == 'r1');
      final draftC1 = context.currentDraftObjects!.firstWhere((o) => o.id == 'c1');
      expect(draftR1.position, const Offset(50, 40)); // 10+40, 10+30
      expect(draftC1.position, const Offset(340, 330)); // 300+40, 300+30

      // Pointer up commits MoveObjectsCommand for both
      tool.onPointerUp(const Offset(90, 80), context);
      expect(context.lastExecutedCommand, isA<MoveObjectsCommand>());
      final movedR1 = context.currentScene.objects.firstWhere((o) => o.id == 'r1');
      final movedC1 = context.currentScene.objects.firstWhere((o) => o.id == 'c1');
      expect(movedR1.position, const Offset(50, 40));
      expect(movedC1.position, const Offset(340, 330));
    });

    test('dragging on empty canvas activates marquee selection enclosing objects', () {
      final context = MockToolContext(currentScene: initialScene);
      final tool = SelectTool();

      // Drag marquee from (0, 0) to (150, 150), which fully encloses rect1 (10,10 to 110,110)
      tool.onPointerDown(const Offset(0, 0), context);
      tool.onPointerMove(const Offset(150, 150), context);

      expect(context.currentMarqueeRect, const Rect.fromLTRB(0, 0, 150, 150));
      expect(context.currentScene.selectedIds, contains('r1'));
      expect(context.currentScene.selectedIds, isNot(contains('c1')));

      // Release marquee
      tool.onPointerUp(const Offset(150, 150), context);
      expect(context.currentMarqueeRect, isNull);
      expect(context.currentScene.selectedIds, {'r1'});
    });
  });

  group('RectangleTool', () {
    test('creates draft on pointer down/move and commits AddObjectCommand on pointer up', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = RectangleTool();

      // Drag from bottom-right to top-left to test coordinate normalization
      tool.onPointerDown(const Offset(100, 100), context);
      expect(context.currentDraftObject, isNotNull);

      tool.onPointerMove(const Offset(20, 30), context);
      final draft = context.currentDraftObject as RectangleObject;
      expect(draft.position, const Offset(20, 30));
      expect(draft.size, const Size(80, 70));

      tool.onPointerUp(const Offset(20, 30), context);
      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isA<AddObjectCommand>());
      expect(context.currentScene.objects.length, 1);

      final created = context.currentScene.objects.first as RectangleObject;
      expect(created.position, const Offset(20, 30));
      expect(created.size, const Size(80, 70));
      expect(context.currentScene.selectedIds, {created.id});
    });

    test('discards micro-clicks under 3px', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = RectangleTool();

      tool.onPointerDown(const Offset(10, 10), context);
      tool.onPointerMove(const Offset(11, 11), context);
      tool.onPointerUp(const Offset(11, 11), context);

      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isNull);
      expect(context.currentScene.objects, isEmpty);
    });
  });

  group('CircleTool', () {
    test('creates draft on pointer down/move and commits AddObjectCommand on pointer up', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = CircleTool();

      tool.onPointerDown(const Offset(50, 50), context);
      expect(context.currentDraftObject, isNotNull);

      // Drag 30 units right -> radius = 30
      tool.onPointerMove(const Offset(80, 50), context);
      final draft = context.currentDraftObject as CircleObject;
      expect(draft.position, const Offset(50, 50));
      expect(draft.radius, 30.0);

      tool.onPointerUp(const Offset(80, 50), context);
      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isA<AddObjectCommand>());
      expect(context.currentScene.objects.length, 1);

      final created = context.currentScene.objects.first as CircleObject;
      expect(created.position, const Offset(50, 50));
      expect(created.radius, 30.0);
      expect(context.currentScene.selectedIds, {created.id});
    });

    test('discards micro-clicks with radius under 3px', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = CircleTool();

      tool.onPointerDown(const Offset(10, 10), context);
      tool.onPointerMove(const Offset(11, 10), context);
      tool.onPointerUp(const Offset(11, 10), context);

      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isNull);
      expect(context.currentScene.objects, isEmpty);
    });
  });

  group('LineTool', () {
    test('creates LineObject on drag and commits on pointer up', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = LineTool();

      tool.onPointerDown(const Offset(10, 20), context);
      expect(context.currentDraftObject, isNotNull);

      tool.onPointerMove(const Offset(100, 80), context);
      final draft = context.currentDraftObject as LineObject;
      expect(draft.position, const Offset(10, 20));
      expect(draft.end, const Offset(100, 80));

      tool.onPointerUp(const Offset(100, 80), context);
      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isA<AddObjectCommand>());
      expect(context.currentScene.objects.length, 1);

      final created = context.currentScene.objects.first as LineObject;
      expect(created.position, const Offset(10, 20));
      expect(created.end, const Offset(100, 80));
      expect(context.currentScene.selectedIds, {created.id});
    });

    test('discards micro-drags under 3px', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = LineTool();

      tool.onPointerDown(const Offset(10, 10), context);
      tool.onPointerMove(const Offset(11, 11), context);
      tool.onPointerUp(const Offset(11, 11), context);

      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isNull);
      expect(context.currentScene.objects, isEmpty);
    });
  });

  group('ArcTool', () {
    test('creates ArcObject on drag and commits on pointer up', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = ArcTool();

      tool.onPointerDown(const Offset(20, 20), context);
      expect(context.currentDraftObject, isNotNull);

      tool.onPointerMove(const Offset(120, 100), context);
      final draft = context.currentDraftObject as ArcObject;
      expect(draft.position, const Offset(20, 20));
      expect(draft.size, const Size(100, 80));

      tool.onPointerUp(const Offset(120, 100), context);
      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isA<AddObjectCommand>());
      expect(context.currentScene.objects.length, 1);

      final created = context.currentScene.objects.first as ArcObject;
      expect(created.position, const Offset(20, 20));
      expect(created.size, const Size(100, 80));
      expect(context.currentScene.selectedIds, {created.id});
    });

    test('discards micro-drags under 3px', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = ArcTool();

      tool.onPointerDown(const Offset(10, 10), context);
      tool.onPointerMove(const Offset(11, 11), context);
      tool.onPointerUp(const Offset(11, 11), context);

      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isNull);
      expect(context.currentScene.objects, isEmpty);
    });
  });
}

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:paintit/features/canvas_engine/domain/commands/command_history.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/curve_morph_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool_context.dart';
import 'package:paintit/features/canvas_engine/domain/tools/path_edit_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

class _FakeToolContext implements CanvasToolContext {
  CanvasScene _scene;
  CanvasObject? draft;
  final CommandHistory history = CommandHistory();

  _FakeToolContext(this._scene);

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
  group('PathNodeEngine Domain Tests', () {
    late PathObject ellipsePath;

    setUp(() {
      const arc = ArcObject(
        id: 'test_arc',
        position: Offset(100, 100),
        size: Size(200, 100),
        startAngle: 0.0,
        sweepAngle: 2 * math.pi,
      );
      ellipsePath = CurveMorphEngine.convertArcToPath(arc);
    });

    test('extractNodes extracts 4 perimeter anchor points and 8 Bézier control handles for 360 ellipse', () {
      final nodes = PathNodeEngine.extractNodes(ellipsePath);
      expect(nodes.isNotEmpty, isTrue);

      final anchors = nodes.where((n) => n.isAnchor).toList();
      final controls = nodes.where((n) => !n.isAnchor).toList();

      expect(anchors.length, equals(5)); // 1 moveTo + 4 cubicTo end anchors
      expect(controls.length, equals(8)); // 2 per cubic segment
    });

    test('hitTestNode accurately hits anchor within tolerance radius', () {
      final nodes = PathNodeEngine.extractNodes(ellipsePath);
      final firstAnchor = nodes.firstWhere((n) => n.isAnchor);

      // Hit exactly on point
      final hitDirect = PathNodeEngine.hitTestNode(nodes, firstAnchor.position, 10.0);
      expect(hitDirect, isNotNull);
      expect(hitDirect!.position, equals(firstAnchor.position));

      // Hit near point within 5px
      final hitNear = PathNodeEngine.hitTestNode(
        nodes,
        firstAnchor.position + const Offset(3, 3),
        10.0,
      );
      expect(hitNear, isNotNull);
      expect(hitNear!.position, equals(firstAnchor.position));

      // Miss point beyond 10px
      final hitMiss = PathNodeEngine.hitTestNode(
        nodes,
        firstAnchor.position + const Offset(50, 50),
        10.0,
      );
      expect(hitMiss, isNull);
    });

    test('updateNodePosition translates vertex and recalculates valid Path', () {
      final nodes = PathNodeEngine.extractNodes(ellipsePath);
      final topAnchor = nodes
          .where((n) => n.isAnchor)
          .reduce((a, b) => a.position.dy < b.position.dy ? a : b);

      final Offset newPos = topAnchor.position + const Offset(0, 40); // Pull downwards
      final morphed = PathNodeEngine.updateNodePosition(
        ellipsePath,
        topAnchor,
        newPos,
        moveAssociatedHandles: true,
      );

      expect(morphed.id, equals(ellipsePath.id));
      expect(morphed.commands, isNotNull);

      // New nodes should reflect updated position
      final updatedNodes = PathNodeEngine.extractNodes(morphed);
      final updatedTop = updatedNodes
          .where((n) => n.isAnchor)
          .reduce((a, b) => a.position.dy < b.position.dy ? a : b);

      expect((updatedTop.position.dy - newPos.dy).abs() < 1.0, isTrue);
    });

    test('deformTopApex creates indented apple/heart dip', () {
      final morphed = PathNodeEngine.deformTopApex(ellipsePath, 35.0);
      expect(morphed.id, equals(ellipsePath.id));

      final originalTopY = ellipsePath.bounds.top;
      // After dipping top vertex downwards by 35px, the top vertex moved down
      final updatedNodes = PathNodeEngine.extractNodes(morphed);
      final topAnchor = updatedNodes
          .where((n) => n.isAnchor)
          .reduce((a, b) => a.position.dy < b.position.dy ? a : b);

      expect(topAnchor.position.dy, greaterThan(originalTopY));
    });
  });

  group('Interactive Tool Vector Node Dragging Tests', () {
    late PathObject ellipsePath;
    late CanvasScene scene;
    late _FakeToolContext context;

    setUp(() {
      const arc = ArcObject(
        id: 'arc_1',
        position: Offset(100, 100),
        size: Size(200, 100),
        startAngle: 0.0,
        sweepAngle: 2 * math.pi,
      );
      ellipsePath = CurveMorphEngine.convertArcToPath(arc);
      scene = CanvasScene(
        objects: [ellipsePath],
        selectedIds: {ellipsePath.id},
        viewport: const CanvasViewport(position: Offset.zero, zoomScale: 1.0),
      );
      context = _FakeToolContext(scene);
    });

    test('SelectTool directly drags an anchor node on a selected PathObject and updates scene', () {
      final selectTool = SelectTool();
      final nodes = PathNodeEngine.extractNodes(ellipsePath);
      final topAnchor = nodes
          .where((n) => n.isAnchor)
          .reduce((a, b) => a.position.dy < b.position.dy ? a : b);

      // 1. Click top anchor
      selectTool.onPointerDown(topAnchor.position, context);

      // 2. Drag downwards by 30px
      final targetPoint = topAnchor.position + const Offset(0, 30);
      selectTool.onPointerMove(targetPoint, context);

      expect(context.draft, isNotNull);
      expect(context.draft is PathObject, isTrue);

      // 3. Pointer up commits UpdateObjectCommand
      selectTool.onPointerUp(targetPoint, context);

      final updatedObj = context.currentScene.objects.first as PathObject;
      final updatedNodes = PathNodeEngine.extractNodes(updatedObj);
      final updatedTop = updatedNodes
          .where((n) => n.isAnchor)
          .reduce((a, b) => a.position.dy < b.position.dy ? a : b);

      expect((updatedTop.position.dy - targetPoint.dy).abs() < 1.0, isTrue);
    });

    test('PathEditTool provides dedicated vector editing and commits on pointer up', () {
      final editTool = PathEditTool(targetObjectId: ellipsePath.id);
      final nodes = PathNodeEngine.extractNodes(ellipsePath);
      final rightAnchor = nodes
          .where((n) => n.isAnchor)
          .reduce((a, b) => a.position.dx > b.position.dx ? a : b);

      // 1. Click right anchor
      editTool.onPointerDown(rightAnchor.position, context);
      expect(editTool.activeNode, isNotNull);

      // 2. Drag right anchor outward by 40px
      final newRight = rightAnchor.position + const Offset(40, 0);
      editTool.onPointerMove(newRight, context);
      expect(context.draft, isNotNull);

      // 3. Commit
      editTool.onPointerUp(newRight, context);

      final updatedObj = context.currentScene.objects.first as PathObject;
      expect(updatedObj.bounds.width, greaterThan(ellipsePath.bounds.width));
    });
  });
}

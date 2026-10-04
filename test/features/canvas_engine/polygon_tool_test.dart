import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/commands/add_object_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/tools/polygon_tool.dart';
import 'tools_test.dart'; // Reuses MockToolContext

void main() {
  group('PolygonTool', () {
    test('creates draft path as vertices are added and closed', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = PolygonTool();

      // Click vertex 1
      tool.onPointerDown(const Offset(50, 50), context);
      expect(context.currentDraftObject, isNotNull);

      // Click vertex 2
      tool.onPointerDown(const Offset(150, 50), context);
      // Click vertex 3
      tool.onPointerDown(const Offset(100, 150), context);

      // Click near vertex 1 to snap & close
      tool.onPointerDown(const Offset(52, 51), context);

      expect(context.lastExecutedCommand, isA<AddObjectCommand>());
      final addedObj = context.currentScene.objects.first;
      expect(addedObj, isA<PathObject>());
      expect(context.currentDraftObject, isNull);
    });

    test('onCancel clears vertices and draft object', () {
      final context = MockToolContext(currentScene: const CanvasScene(objects: []));
      final tool = PolygonTool();

      tool.onPointerDown(const Offset(50, 50), context);
      tool.onPointerDown(const Offset(150, 50), context);
      expect(context.currentDraftObject, isNotNull);

      tool.onCancel(context);
      expect(context.currentDraftObject, isNull);
      expect(context.lastExecutedCommand, isNull);
    });
  });
}

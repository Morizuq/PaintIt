import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/data/mappers/canvas_scene_serializer.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

void main() {
  group('CanvasSceneSerializer Tests', () {
    test('serializes and deserializes comprehensive scene across all primitives and metadata', () {
      final pathCmds = [
        PathCommand.moveTo(10, 10),
        PathCommand.lineTo(50, 50),
        PathCommand.cubicTo(60, 60, 70, 70, 80, 80),
        PathCommand.close(),
      ];

      final originalScene = CanvasScene(
        viewport: const CanvasViewport(position: Offset(120, -45), zoomScale: 1.75),
        groups: const {
          'group_1': {'rect_1', 'circle_1'},
        },
        groupNames: const {
          'group_1': 'Header Badge',
        },
        hiddenIds: const {'line_1'},
        lockedIds: const {'arc_1'},
        objects: [
          RectangleObject(
            id: 'rect_1',
            position: const Offset(20, 30),
            size: const Size(120, 80),
            paintConfig: const PaintConfig(
              color: Color(0xFFFF5722),
              strokeWidth: 3.5,
              paintingStyle: PaintingStyle.stroke,
            ),
          ),
          const CircleObject(
            id: 'circle_1',
            position: Offset(200, 150),
            radius: 35.0,
            paintConfig: PaintConfig(
              color: Color(0xFF4CAF50),
              paintingStyle: PaintingStyle.fill,
            ),
          ),
          LineObject(
            id: 'line_1',
            position: const Offset(0, 0),
            end: const Offset(100, 100),
            paintConfig: const PaintConfig(strokeWidth: 4.0),
          ),
          const ArcObject(
            id: 'arc_1',
            position: Offset(40, 40),
            size: Size(80, 80),
            startAngle: 0.5,
            sweepAngle: 2.1,
            useCenter: true,
          ),
          PathObject(
            id: 'path_1',
            position: const Offset(15, 15),
            path: PathCommands.toPath(pathCmds),
            commands: pathCmds,
            paintConfig: const PaintConfig(strokeWidth: 1.5),
          ),
        ],
      );

      final jsonString = CanvasSceneSerializer.serialize(originalScene);
      expect(jsonString, isNotEmpty);

      final restoredScene = CanvasSceneSerializer.deserialize(jsonString);
      expect(restoredScene, isNotNull);

      // Verify viewport
      expect(restoredScene!.viewport.position, equals(const Offset(120, -45)));
      expect(restoredScene.viewport.zoomScale, equals(1.75));

      // Verify groups and names
      expect(restoredScene.groups['group_1'], equals({'rect_1', 'circle_1'}));
      expect(restoredScene.groupNames['group_1'], equals('Header Badge'));
      expect(restoredScene.hiddenIds, equals({'line_1'}));
      expect(restoredScene.lockedIds, equals({'arc_1'}));

      // Verify objects length & order
      expect(restoredScene.objects.length, equals(5));

      // 1. Rectangle
      final rect = restoredScene.objects[0] as RectangleObject;
      expect(rect.id, equals('rect_1'));
      expect(rect.position, equals(const Offset(20, 30)));
      expect(rect.size, equals(const Size(120, 80)));
      expect(rect.paintConfig.color, equals(const Color(0xFFFF5722)));
      expect(rect.paintConfig.strokeWidth, equals(3.5));

      // 2. Circle
      final circle = restoredScene.objects[1] as CircleObject;
      expect(circle.id, equals('circle_1'));
      expect(circle.position, equals(const Offset(200, 150)));
      expect(circle.radius, equals(35.0));
      expect(circle.paintConfig.color, equals(const Color(0xFF4CAF50)));
      expect(circle.paintConfig.paintingStyle, equals(PaintingStyle.fill));

      // 3. Line
      final line = restoredScene.objects[2] as LineObject;
      expect(line.id, equals('line_1'));
      expect(line.position, equals(const Offset(0, 0)));
      expect(line.end, equals(const Offset(100, 100)));

      // 4. Arc
      final arc = restoredScene.objects[3] as ArcObject;
      expect(arc.id, equals('arc_1'));
      expect(arc.startAngle, equals(0.5));
      expect(arc.sweepAngle, equals(2.1));
      expect(arc.useCenter, isTrue);

      // 5. Path
      final path = restoredScene.objects[4] as PathObject;
      expect(path.id, equals('path_1'));
      expect(path.commands?.length, equals(4));
      expect(path.commands![0].type, equals(PathCommandType.moveTo));
      expect(path.commands![0].values, equals([10.0, 10.0]));
    });

    test('gracefully handles malformed JSON without crashing', () {
      expect(CanvasSceneSerializer.deserialize(''), isNull);
      expect(CanvasSceneSerializer.deserialize('{invalid json'), isNull);
      expect(CanvasSceneSerializer.deserialize('[]'), isNull);
    });
  });
}

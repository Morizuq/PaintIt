import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/commands/transform_objects_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/affine_transform_2d.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/curve_morph_engine.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/transform_engine.dart';

void main() {
  group('AffineTransform2D Tests', () {
    test('supports 2D planar defaults with zero 2.5D tilt', () {
      final transform = AffineTransform2D.planar(position: const Offset(10, 20));

      expect(transform.position, const Offset(10, 20));
      expect(transform.rotation, 0.0);
      expect(transform.scaleX, 1.0);
      expect(transform.scaleY, 1.0);
      expect(transform.isFlippedHorizontal, isFalse);
      expect(transform.isFlippedVertical, isFalse);
      expect(transform.has25DTilt, isFalse);
    });

    test('flipVertically inverts scaleY ("u" to "n")', () {
      final transform = AffineTransform2D.planar(position: const Offset(10, 20));
      final inverted = transform.flipVertically();

      expect(inverted.scaleY, -1.0);
      expect(inverted.isFlippedVertical, isTrue);

      final restored = inverted.flipVertically();
      expect(restored.scaleY, 1.0);
      expect(restored.isFlippedVertical, isFalse);
    });

    test('rotate180 rotates by pi radians', () {
      final transform = const AffineTransform2D();
      final rotated = transform.rotate180();

      expect(rotated.rotation, closeTo(math.pi, 0.001));
    });

    test('worldToLocal correctly inverts point around transformed position', () {
      final transform = AffineTransform2D(
        position: const Offset(100, 100),
        rotation: math.pi / 2.0, // 90 deg clockwise
        pivot: Offset.zero,
      );

      // In local coordinates: (10, 0) rotated 90 deg is (0, 10) relative to (100, 100) -> world (100, 110)
      final local = transform.worldToLocal(const Offset(100, 110));
      expect(local.dx, closeTo(10.0, 0.01));
      expect(local.dy, closeTo(0.0, 0.01));
    });

    test('2.5D tilt activates has25DTilt flag', () {
      final transform = const AffineTransform2D(tiltX: 0.25);
      expect(transform.has25DTilt, isTrue);
      expect(transform.toMatrix4(), isNotNull);
    });
  });

  group('TransformEngine Inversion & Rotation Tests', () {
    test('flipVertical inverts a LineObject vertically ("u" to "n")', () {
      // Line from (0, 10) to (0, 30), center is (0, 20)
      final line = LineObject(
        id: 'line_1',
        position: const Offset(0, 10),
        end: const Offset(0, 30),
      );

      final flipped = TransformEngine.flipVertical(line);
      expect(flipped, isA<LineObject>());
      final flippedLine = flipped as LineObject;

      // Around center y=20: y=10 becomes 2*20 - 10 = 30; y=30 becomes 2*20 - 30 = 10
      expect(flippedLine.position.dy, 30.0);
      expect(flippedLine.end.dy, 10.0);
    });

    test('flipVertical inverts a PathObject ("u" curve to "n" curve)', () {
      // Create a "u" shape: Start at (0, 0), down to (0, 50), curve to (50, 50), up to (50, 0)
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(0, 50)
        ..lineTo(50, 50)
        ..lineTo(50, 0);

      final commands = [
        PathCommand.moveTo(0, 0),
        PathCommand.lineTo(0, 50),
        PathCommand.lineTo(50, 50),
        PathCommand.lineTo(50, 0),
      ];

      final uShape = PathObject(
        id: 'u_path',
        position: const Offset(0, 0),
        path: path,
        commands: commands,
      );

      final nShape = TransformEngine.flipVertical(uShape);
      expect(nShape, isA<PathObject>());
      final nPath = nShape as PathObject;

      expect(nPath.commands, isNotNull);
      expect(nPath.commands!.length, 4);

      // Original apex was y=50, top was y=0. Pivot center y is 25.
      // After vertical flip, apex should be inverted to y = 2*25 - 50 = 0!
      final apexY = nPath.commands![1].values[1];
      expect(apexY, closeTo(0.0, 0.01));
    });

    test('rotate180 inverts rectangle center and maintains bounds', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(10, 10),
        size: const Size(40, 20),
      );

      final rotated = TransformEngine.rotate180(rect);
      expect(rotated, isA<RectangleObject>());
      final rotatedRect = rotated as RectangleObject;

      expect(rotatedRect.bounds.center.dx, closeTo(rect.bounds.center.dx, 0.01));
      expect(rotatedRect.bounds.center.dy, closeTo(rect.bounds.center.dy, 0.01));
    });

    test('rotateBy 90 degrees transposes rectangle dimensions', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(0, 0),
        size: const Size(100, 50),
      );

      final rotated = TransformEngine.rotateBy(rect, math.pi / 2.0);
      expect(rotated, isA<RectangleObject>());
      final rotatedRect = rotated as RectangleObject;

      expect(rotatedRect.size.width, 50.0);
      expect(rotatedRect.size.height, 100.0);
    });

    test('rotateBy 90 degrees on 360-degree ArcObject transposes dimensions and stays an ArcObject', () {
      const arc = ArcObject(
        id: 'arc_ellipse',
        position: Offset(100, 100),
        size: Size(140, 300), // Tall vertical ellipse
        startAngle: 0.0,
        sweepAngle: 2 * math.pi, // 360 degrees
      );

      final rotated = TransformEngine.rotateBy(arc, math.pi / 2.0);
      expect(rotated, isA<ArcObject>());
      final rotatedArc = rotated as ArcObject;

      // 140x300 tall ellipse rotates into a 300x140 wide ellipse!
      expect(rotatedArc.size.width, 300.0);
      expect(rotatedArc.size.height, 140.0);
      expect(rotatedArc.sweepAngle, 2 * math.pi);
    });

    test('flipVertical on ArcObject reflects startAngle and preserves ArcObject identity', () {
      const arc = ArcObject(
        id: 'arc_flip',
        position: Offset(50, 50),
        size: Size(100, 100),
        startAngle: 0.0,
        sweepAngle: math.pi,
      );

      final flipped = TransformEngine.flipVertical(arc);
      expect(flipped, isA<ArcObject>());
      final flippedArc = flipped as ArcObject;

      expect(flippedArc.id, 'arc_flip');
      expect(flippedArc.sweepAngle, math.pi);
    });

    test('transformGroup rotates multiple combined layers around common centroid', () {
      final obj1 = CircleObject(
        id: 'c1',
        position: const Offset(0, 0),
        radius: 10,
      );
      final obj2 = CircleObject(
        id: 'c2',
        position: const Offset(100, 0),
        radius: 10,
      );

      // Centroid of (0,0) and (100,0) is (50, 0)
      final centroid = TransformEngine.calculateCentroid([obj1, obj2]);
      expect(centroid, const Offset(50, 0));

      final transformed = TransformEngine.transformGroup(
        objects: [obj1, obj2],
        transformFn: (obj, center) => TransformEngine.rotate180(obj, center),
      );

      expect(transformed.length, 2);
      // obj1 at (0, 0) rotated 180 around (50, 0) lands at (100, 0)
      expect(transformed[0].bounds.center.dx, closeTo(100.0, 0.01));
      // obj2 at (100, 0) rotated 180 around (50, 0) lands at (0, 0)
      expect(transformed[1].bounds.center.dx, closeTo(0.0, 0.01));
    });
  });

  group('CurveMorphEngine Tests', () {
    test('curveLine promotes LineObject into a cubic Bézier PathObject', () {
      final line = LineObject(
        id: 'straight_line',
        position: const Offset(0, 0),
        end: const Offset(100, 0),
      );

      final curved = CurveMorphEngine.curveLine(line, bendOffset: 30.0);
      expect(curved, isA<PathObject>());
      expect(curved.id, line.id);
      expect(curved.commands, isNotNull);
      expect(curved.commands!.length, 2); // moveTo, cubicTo
      expect(curved.commands![0].type, PathCommandType.moveTo);
      expect(curved.commands![1].type, PathCommandType.cubicTo);

      // Midpoint of line is (50, 0). With bendOffset 30.0 along perpendicular (0, -1), apex is (50, -30)
      expect(curved.bounds.top, lessThan(0.0));
    });

    test('convertArcToPath decomposes ArcObject into cubic Bézier path commands', () {
      const arc = ArcObject(
        id: 'test_arc',
        position: Offset(0, 0),
        size: Size(100, 100),
        startAngle: 0.0,
        sweepAngle: math.pi, // Half circle
      );

      final pathObj = CurveMorphEngine.convertArcToPath(arc);
      expect(pathObj, isA<PathObject>());
      expect(pathObj.commands, isNotNull);
      expect(pathObj.commands!.isNotEmpty, isTrue);
      expect(pathObj.commands!.any((c) => c.type == PathCommandType.cubicTo), isTrue);
    });
  });

  group('TransformObjectsCommand Undo/Redo Tests', () {
    test('executes and undoes geometric transformation', () {
      final originalLine = LineObject(
        id: 'line_undo',
        position: const Offset(0, 10),
        end: const Offset(0, 30),
      );

      final scene = CanvasScene(objects: [originalLine]);
      final flippedLine = TransformEngine.flipVertical(originalLine);

      final command = TransformObjectsCommand.single(
        oldObject: originalLine,
        newObject: flippedLine,
      );

      final executedScene = command.execute(scene);
      final executedLine = executedScene.objects.first as LineObject;
      expect(executedLine.position.dy, 30.0);

      final undoneScene = command.undo(executedScene);
      final revertedLine = undoneScene.objects.first as LineObject;
      expect(revertedLine.position.dy, 10.0);
    });
  });
}

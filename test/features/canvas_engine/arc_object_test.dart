import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';
import 'package:paintit/features/canvas_engine/domain/models/shape_resizer.dart';

void main() {
  group('ArcObject', () {
    test('bounds calculates inflated bounding box correctly', () {
      const arc = ArcObject(
        id: 'arc1',
        position: Offset(50, 50),
        size: Size(100, 100),
        startAngle: 0,
        sweepAngle: math.pi,
        paintConfig: PaintConfig(
          strokeWidth: 4.0,
          paintingStyle: PaintingStyle.stroke,
        ),
      );

      final bounds = arc.bounds;
      expect(bounds.left, 48.0);
      expect(bounds.top, 48.0);
      expect(bounds.right, 152.0);
      expect(bounds.bottom, 152.0);
    });

    test('hitTest detects point on arc perimeter and rejects distant points', () {
      const arc = ArcObject(
        id: 'arc1',
        position: Offset(0, 0),
        size: Size(100, 100),
        startAngle: 0.0,
        sweepAngle: math.pi,
        useCenter: false,
        paintConfig: PaintConfig(
          strokeWidth: 2.0,
          paintingStyle: PaintingStyle.stroke,
        ),
      );

      // Point at (100, 50) is start of arc (angle 0 on circle centered at (50, 50), radius 50)
      expect(arc.hitTest(const Offset(100, 50)), isTrue);

      // Point at (50, 100) is bottom of arc (angle pi/2 on circle centered at (50, 50), radius 50)
      expect(arc.hitTest(const Offset(50, 100)), isTrue);

      // Point at (50, 0) is top (outside sweep 0 to pi)
      expect(arc.hitTest(const Offset(50, 0)), isFalse);

      // Distant point outside bounding box
      expect(arc.hitTest(const Offset(200, 200)), isFalse);
    });

    test('hitTest detects interior when useCenter is true', () {
      const arc = ArcObject(
        id: 'pie1',
        position: Offset(0, 0),
        size: Size(100, 100),
        startAngle: 0.0,
        sweepAngle: math.pi,
        useCenter: true,
        paintConfig: PaintConfig(
          paintingStyle: PaintingStyle.fill,
        ),
      );

      // Interior of semicircle wedge
      expect(arc.hitTest(const Offset(50, 70)), isTrue);
      // Center apex
      expect(arc.hitTest(const Offset(50, 50)), isTrue);
    });

    test('toDartCode generates valid canvas.drawArc code snippet', () {
      const arc = ArcObject(
        id: 'arc_test',
        position: Offset(10, 20),
        size: Size(80, 60),
        startAngle: 0.0,
        sweepAngle: 3.142,
        useCenter: false,
      );

      final code = arc.toDartCode();
      expect(code, contains('canvas.drawArc('));
      expect(code, contains('const Rect.fromLTWH(10.0, 20.0, 80.0, 60.0)'));
      expect(code, contains('3.142'));
      expect(code, contains('false'));
    });

    test('ShapeResizer correctly resizes ArcObject', () {
      const arc = ArcObject(
        id: 'arc1',
        position: Offset(10, 10),
        size: Size(50, 50),
      );

      final resized = ShapeResizer.resize(
        original: arc,
        handle: ResizeHandle.bottomRight,
        currentPoint: const Offset(100, 80),
      ) as ArcObject;

      expect(resized.position, const Offset(10, 10));
      expect(resized.size.width, 90.0);
      expect(resized.size.height, 70.0);
      expect(resized.sweepAngle, arc.sweepAngle);
    });
  });

  group('LineObject exact hitTest', () {
    test('accurately detects points along diagonal line and rejects false positives', () {
      final line = LineObject(
        id: 'line1',
        position: const Offset(0, 0),
        end: const Offset(100, 100),
        paintConfig: const PaintConfig(strokeWidth: 2.0),
      );

      // Midpoint on line
      expect(line.hitTest(const Offset(50, 50)), isTrue);

      // Quarter-point on line
      expect(line.hitTest(const Offset(25, 25)), isTrue);

      // Point on bounding box corner (100, 0) is far from the diagonal line -> must be FALSE!
      expect(line.hitTest(const Offset(100, 0)), isFalse);
      expect(line.hitTest(const Offset(0, 100)), isFalse);

      // Point near the line within 3px tolerance
      expect(line.hitTest(const Offset(52, 50)), isTrue);

      // Point 20px away from the diagonal line
      expect(line.hitTest(const Offset(70, 50)), isFalse);
    });
  });
}

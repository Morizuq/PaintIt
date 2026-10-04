import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RectangleObject', () {
    test('hitTest detects fill correctly with tolerance', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(100, 100),
        size: const Size(200, 100),
        paintConfig: const PaintConfig(
          paintingStyle: PaintingStyle.fill,
        ),
      );

      // Inside point
      expect(rect.hitTest(const Offset(150, 150)), isTrue);
      // Top-left boundary
      expect(rect.hitTest(const Offset(100, 100)), isTrue);
      // Just outside within tolerance (tolerance = 4.0)
      expect(rect.hitTest(const Offset(98, 100)), isTrue);
      // Far outside
      expect(rect.hitTest(const Offset(50, 50)), isFalse);
    });

    test('hitTest detects stroke perimeter correctly', () {
      final rect = RectangleObject(
        id: 'rect_2',
        position: const Offset(100, 100),
        size: const Size(200, 100),
        paintConfig: const PaintConfig(
          strokeWidth: 4.0,
          paintingStyle: PaintingStyle.stroke,
        ),
      );

      // On the stroke edge (top edge is y=100, stroke is 4px wide, band is 2px + 4px tol = 6px)
      expect(rect.hitTest(const Offset(150, 100)), isTrue);
      expect(rect.hitTest(const Offset(150, 105)), isTrue);

      // Deep in the hollow interior (e.g. center: 200, 150 -> distance to edges is 50px)
      expect(rect.hitTest(const Offset(200, 150)), isFalse);

      // Outside near corner (100, 100) -> (97, 97) is distance ~4.24, within strokeHalf(2) + tol(4) = 6
      expect(rect.hitTest(const Offset(97, 97)), isTrue);

      // Far outside corner
      expect(rect.hitTest(const Offset(50, 50)), isFalse);
    });

    test('copyWithPosition and copyWith preserve immutability', () {
      final rect = RectangleObject(
        id: 'rect_3',
        position: const Offset(10, 20),
        size: const Size(30, 40),
      );

      final moved = rect.copyWithPosition(const Offset(50, 60));
      expect(moved.position, const Offset(50, 60));
      expect((moved as RectangleObject).size, const Size(30, 40));
      expect(moved.id, 'rect_3');
    });

    test('toDartCode generates valid dart canvas snippet', () {
      final rect = RectangleObject(
        id: 'rect_4',
        position: const Offset(10, 20),
        size: const Size(30, 40),
      );

      final dartCode = rect.toDartCode();
      expect(dartCode, contains('canvas.drawRect'));
      expect(dartCode, contains('Rect.fromLTWH(10.0, 20.0, 30.0, 40.0)'));
    });
  });
}

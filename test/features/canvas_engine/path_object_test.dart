import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PathObject', () {
    test('hitTest detects stroked path contours with tolerance', () {
      final path = Path()
        ..moveTo(10, 10)
        ..lineTo(100, 10);

      final pathObject = PathObject(
        id: 'path_1',
        position: const Offset(10, 10),
        path: path,
        paintConfig: const PaintConfig(
          strokeWidth: 4.0,
          paintingStyle: PaintingStyle.stroke,
        ),
      );

      // Directly on the line
      expect(pathObject.hitTest(const Offset(50, 10)), isTrue);
      // Within stroke band (half-width 2.0 + tolerance 4.0 = 6.0)
      expect(pathObject.hitTest(const Offset(50, 15)), isTrue);
      // Outside stroke band
      expect(pathObject.hitTest(const Offset(50, 25)), isFalse);
      // Far outside bounding box
      expect(pathObject.hitTest(const Offset(200, 200)), isFalse);
    });

    test('hitTest detects filled closed path correctly', () {
      final triangle = Path()
        ..moveTo(0, 0)
        ..lineTo(100, 0)
        ..lineTo(50, 100)
        ..close();

      final pathObject = PathObject(
        id: 'path_2',
        position: Offset.zero,
        path: triangle,
        paintConfig: const PaintConfig(
          paintingStyle: PaintingStyle.fill,
        ),
      );

      // Inside triangle
      expect(pathObject.hitTest(const Offset(50, 30)), isTrue);
      // Far outside
      expect(pathObject.hitTest(const Offset(150, 150)), isFalse);
    });

    test('copyWithPosition translates the path correctly', () {
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(50, 50);

      final pathObject = PathObject(
        id: 'path_3',
        position: Offset.zero,
        path: path,
      );

      final moved = pathObject.copyWithPosition(const Offset(100, 100)) as PathObject;
      expect(moved.position, const Offset(100, 100));
      // Moved path should hit at (125, 125) and not at (25, 25)
      expect(moved.hitTest(const Offset(125, 125)), isTrue);
      expect(moved.hitTest(const Offset(25, 25)), isFalse);
    });

    test('toDartCode generates valid executable dart path snippet', () {
      final path = Path()
        ..moveTo(10, 20)
        ..lineTo(30, 40)
        ..close();

      final pathObject = PathObject(
        id: 'path_4',
        position: const Offset(10, 20),
        path: path,
      );

      final dartCode = pathObject.toDartCode();
      expect(dartCode, contains('final path = Path()'));
      expect(dartCode, contains('..moveTo('));
      expect(dartCode, contains('..lineTo('));
      expect(dartCode, contains('canvas.drawPath(path, paint);'));
    });
  });
}

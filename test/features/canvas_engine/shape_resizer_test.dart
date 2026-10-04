import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/resize_handle.dart';
import 'package:paintit/features/canvas_engine/domain/models/shape_resizer.dart';

void main() {
  group('ResizeHandle', () {
    const rect = Rect.fromLTWH(100, 100, 200, 100);

    test('getCorner returns accurate corner coordinates', () {
      expect(ResizeHandle.topLeft.getCorner(rect), const Offset(100, 100));
      expect(ResizeHandle.topRight.getCorner(rect), const Offset(300, 100));
      expect(ResizeHandle.bottomLeft.getCorner(rect), const Offset(100, 200));
      expect(ResizeHandle.bottomRight.getCorner(rect), const Offset(300, 200));
    });

    test('getAnchor returns opposite fixed corner', () {
      expect(ResizeHandle.topLeft.getAnchor(rect), const Offset(300, 200));
      expect(ResizeHandle.topRight.getAnchor(rect), const Offset(100, 200));
      expect(ResizeHandle.bottomLeft.getAnchor(rect), const Offset(300, 100));
      expect(ResizeHandle.bottomRight.getAnchor(rect), const Offset(100, 100));
    });

    test('hitTest detects handle within tolerance', () {
      expect(
        ResizeHandle.hitTest(rect, const Offset(102, 98), 8.0),
        ResizeHandle.topLeft,
      );
      expect(
        ResizeHandle.hitTest(rect, const Offset(298, 202), 8.0),
        ResizeHandle.bottomRight,
      );
      expect(
        ResizeHandle.hitTest(rect, const Offset(200, 150), 8.0),
        isNull,
      );
    });
  });

  group('ShapeResizer', () {
    test('resizes RectangleObject anchored to opposite corner', () {
      final rect = RectangleObject(
        id: 'rect_1',
        position: const Offset(100, 100),
        size: const Size(200, 100),
      );

      // Drag bottomRight from (300, 200) to (400, 300)
      final resized = ShapeResizer.resize(
        original: rect,
        handle: ResizeHandle.bottomRight,
        currentPoint: const Offset(400, 300),
      ) as RectangleObject;

      expect(resized.position, const Offset(100, 100));
      expect(resized.size, const Size(300, 200));
    });

    test('resizes CircleObject smoothly', () {
      final circle = const CircleObject(
        id: 'circle_1',
        position: Offset(100, 100),
        radius: 50.0,
      );

      // Drag bottomRight handle
      final resized = ShapeResizer.resize(
        original: circle,
        handle: ResizeHandle.bottomRight,
        currentPoint: const Offset(250, 250),
      ) as CircleObject;

      expect(resized.radius > 50.0, isTrue);
    });
  });
}

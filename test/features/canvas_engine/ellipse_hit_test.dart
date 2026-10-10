import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';

void main() {
  group('Ellipse & Topmost Layer Hit Testing Tests', () {
    test('tapping inside stroked 360-degree ellipse selects ellipse over background circle', () {
      // Background: filled red circle centered at (200, 200), radius 150
      const circle = CircleObject(
        id: 'circle_bg',
        position: Offset(200, 200),
        radius: 150,
        paintConfig: PaintConfig(
          color: Colors.red,
          paintingStyle: PaintingStyle.fill,
        ),
      );

      // Foreground: stroked green ellipse centered at (200, 200), size (100, 300)
      const ellipse = ArcObject(
        id: 'ellipse_fg',
        position: Offset(150, 50),
        size: Size(100, 300),
        startAngle: 0.0,
        sweepAngle: 2 * math.pi,
        useCenter: false,
        paintConfig: PaintConfig(
          color: Colors.green,
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 2.0,
        ),
      );

      final scene = CanvasScene(
        objects: [circle, ellipse], // ellipse on top (index 1), circle below (index 0)
        selectedIds: {},
      );

      // 1. Tapping exactly at the center of the ellipse must pick the ellipse
      final pickedCenter = scene.findTopmostObjectAt(const Offset(200, 200));
      expect(pickedCenter?.id, equals('ellipse_fg'));

      // 2. Tapping on the stroke perimeter must pick the ellipse
      final pickedPerimeter = scene.findTopmostObjectAt(const Offset(250, 200));
      expect(pickedPerimeter?.id, equals('ellipse_fg'));

      // 3. Tapping midway between center and perimeter must pick the ellipse
      final pickedInterior = scene.findTopmostObjectAt(const Offset(225, 200));
      expect(pickedInterior?.id, equals('ellipse_fg'));

      // 4. Tapping outside the ellipse but still inside the red circle must pick the circle
      final pickedOutsideEllipse = scene.findTopmostObjectAt(const Offset(100, 200));
      expect(pickedOutsideEllipse?.id, equals('circle_bg'));
    });

    test('tapping inside closed stroked PathObject selects path over background circle', () {
      // Background: filled red circle
      const circle = CircleObject(
        id: 'circle_bg',
        position: Offset(200, 200),
        radius: 150,
        paintConfig: PaintConfig(
          color: Colors.red,
          paintingStyle: PaintingStyle.fill,
        ),
      );

      // Foreground: closed oval path
      final ovalPath = Path()
        ..addOval(const Rect.fromLTWH(150, 50, 100, 300));

      final pathObj = PathObject(
        id: 'path_fg',
        position: const Offset(150, 50),
        path: ovalPath,
        paintConfig: const PaintConfig(
          color: Colors.green,
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 2.0,
        ),
      );

      final scene = CanvasScene(
        objects: [circle, pathObj],
        selectedIds: {},
      );

      final pickedCenter = scene.findTopmostObjectAt(const Offset(200, 200));
      expect(pickedCenter?.id, equals('path_fg'));
    });
  });
}

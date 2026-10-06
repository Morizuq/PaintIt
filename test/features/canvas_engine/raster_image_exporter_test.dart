import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/raster_image_exporter.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RasterImageExporter', () {
    test('exports empty scene as valid blank PNG byte stream', () async {
      const scene = CanvasScene(objects: []);
      final Uint8List bytes = await RasterImageExporter.exportToPng(
        scene: scene,
      );

      expect(bytes.isNotEmpty, isTrue);
      // Verify PNG header magic numbers: 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A
      expect(bytes.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    });

    test('exports populated scene with primitives to valid PNG bytes', () async {
      final rect = RectangleObject(
        id: 'box',
        position: const Offset(10, 10),
        size: const Size(100, 100),
        paintConfig: const PaintConfig(
          color: Color(0xFFB9FF66),
          paintingStyle: PaintingStyle.fill,
        ),
      );

      final circle = CircleObject(
        id: 'dot',
        position: const Offset(60, 60),
        radius: 30,
        paintConfig: const PaintConfig(
          color: Colors.black,
          paintingStyle: PaintingStyle.stroke,
          strokeWidth: 4.0,
        ),
      );

      final scene = CanvasScene(objects: [rect, circle]);
      final Uint8List bytes = await RasterImageExporter.exportToPng(
        scene: scene,
        config: const RasterExportConfig(
          pixelRatio: 2.0,
          backgroundColor: Colors.white,
          padding: 8.0,
        ),
      );

      expect(bytes.isNotEmpty, isTrue);
      expect(bytes.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    });

    test('exports only targetObjects when specified', () async {
      final rect1 = RectangleObject(
        id: 'box1',
        position: const Offset(10, 10),
        size: const Size(50, 50),
      );
      final rect2 = RectangleObject(
        id: 'box2',
        position: const Offset(200, 200),
        size: const Size(50, 50),
      );

      final scene = CanvasScene(objects: [rect1, rect2]);
      final Uint8List bytes = await RasterImageExporter.exportToPng(
        scene: scene,
        targetObjects: [rect1],
      );

      expect(bytes.isNotEmpty, isTrue);
      expect(bytes.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    });
  });
}

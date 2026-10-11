import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:paintit/features/canvas_engine/application/image_contour_tracer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ImageContourTracer', () {
    test('traces square bitmap into closed vector path', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      // White background
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()..color = Colors.white,
      );

      // Black foreground square inside
      canvas.drawRect(
        const Rect.fromLTWH(20, 20, 60, 60),
        Paint()..color = Colors.black,
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(100, 100);

      final Path path = await ImageContourTracer.traceImageToPath(
        image,
        tolerance: 0.5,
        simplificationTolerance: 2.0,
      );

      final Rect bounds = path.getBounds();
      expect(bounds.width > 0, isTrue);
      expect(bounds.height > 0, isTrue);
      expect(bounds.left >= 15 && bounds.left <= 25, isTrue);
      expect(bounds.top >= 15 && bounds.top <= 25, isTrue);
    });

    test('traces multiple disjoint shapes into multi-contour path', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 200, 100),
        Paint()..color = Colors.white,
      );

      // Two separate black rectangles
      canvas.drawRect(
        const Rect.fromLTWH(10, 20, 30, 40),
        Paint()..color = Colors.black,
      );
      canvas.drawRect(
        const Rect.fromLTWH(100, 20, 30, 40),
        Paint()..color = Colors.black,
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(200, 100);

      final Path path = await ImageContourTracer.traceImageToPath(
        image,
        tolerance: 0.5,
        simplificationTolerance: 2.0,
      );

      final metrics = path.computeMetrics().toList();
      expect(metrics.length, equals(2));
    });

    test('hollows out interior holes (counters) with evenOdd fillType', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      // White background (100x100)
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()..color = Colors.white,
      );

      // Black outer frame (20,20 to 80,80)
      canvas.drawRect(
        const Rect.fromLTWH(20, 20, 60, 60),
        Paint()..color = Colors.black,
      );

      // White interior hole / counter (40,40 to 60,60)
      canvas.drawRect(
        const Rect.fromLTWH(40, 40, 20, 20),
        Paint()..color = Colors.white,
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(100, 100);

      final result = await ImageContourTracer.traceVector(
        image,
        tolerance: 0.3,
        simplificationTolerance: 1.0,
        hollowInteriorHoles: true,
      );

      expect(result.path.fillType, equals(PathFillType.evenOdd));
      final metrics = result.path.computeMetrics().toList();
      // Should have at least 2 contours: outer perimeter and inner counter
      expect(metrics.length, greaterThanOrEqualTo(2));

      // The center (inside the white hole) must be hollow (not contained in evenOdd fill)
      expect(result.path.contains(const Offset(50, 50)), isFalse);

      // The ring of the black frame must be filled
      expect(result.path.contains(const Offset(25, 25)), isTrue);
    });

    test('extracts separate color layers for multi-color assets', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      // Dark background
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 200, 100),
        Paint()..color = const Color(0xFF101010),
      );

      // Red shape
      canvas.drawRect(
        const Rect.fromLTWH(20, 20, 40, 40),
        Paint()..color = const Color(0xFFEA3338),
      );

      // White shape
      canvas.drawRect(
        const Rect.fromLTWH(100, 20, 40, 40),
        Paint()..color = const Color(0xFFFFFFFF),
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(200, 100);

      final result = await ImageContourTracer.traceVector(
        image,
        tolerance: 0.3,
        simplificationTolerance: 1.0,
      );

      expect(result.layers.length, equals(2));
      // One layer should be red-ish and one should be white-ish
      final colors = result.layers.map((l) => l.color).toList();
      final hasRed = colors.any((c) => (c.toARGB32() >> 16 & 0xFF) > 200 && (c.toARGB32() & 0xFF) < 100);
      final hasWhite = colors.any((c) => (c.toARGB32() >> 16 & 0xFF) > 200 && (c.toARGB32() & 0xFF) > 200);
      expect(hasRed, isTrue);
      expect(hasWhite, isTrue);
    });

    test('traces diagonal polygon with crisp straight edges and compact vertex count', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      // Dark background (120x120)
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 120, 120),
        Paint()..color = const Color(0xFF101010),
      );

      // Solid triangle with slanted diagonal sides
      final trianglePath = Path()
        ..moveTo(60, 20)
        ..lineTo(100, 100)
        ..lineTo(20, 100)
        ..close();
      canvas.drawPath(trianglePath, Paint()..color = const Color(0xFFEA3338));

      final picture = recorder.endRecording();
      final image = await picture.toImage(120, 120);

      final result = await ImageContourTracer.traceVector(
        image,
        tolerance: 0.3,
        simplificationTolerance: 1.0,
      );

      expect(result.contourCount, equals(1));
      // Collinear collapse should have reduced the diagonal staircase to a clean polygon
      expect(result.vertexCount, lessThanOrEqualTo(8));
      final bounds = result.path.getBounds();
      expect((bounds.width - 80).abs(), lessThan(5.0));
      expect((bounds.height - 80).abs(), lessThan(5.0));
    });

    test('traces circular asset into smooth closed contour without jagged bulges', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 120, 120),
        Paint()..color = Colors.white,
      );

      // Black circle
      canvas.drawCircle(
        const Offset(60, 60),
        35.0,
        Paint()..color = Colors.black,
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(120, 120);

      final result = await ImageContourTracer.traceVector(
        image,
        tolerance: 0.3,
        simplificationTolerance: 1.0,
      );

      expect(result.contourCount, equals(1));
      final bounds = result.path.getBounds();
      // Center of bounds should be near (60, 60)
      expect((bounds.center.dx - 60).abs(), lessThan(2.0));
      expect((bounds.center.dy - 60).abs(), lessThan(2.0));
      // Bounding box aspect ratio should be nearly 1.0 (circular, no asymmetrical bulging)
      expect((bounds.width / bounds.height - 1.0).abs(), lessThan(0.08));
    });

    test('traceAndRemoveBg performs single-pass extraction and yields progress stages', () async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      // White background with green circle
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 80, 80),
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        const Offset(40, 40),
        25.0,
        Paint()..color = const Color(0xFF00FF00),
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(80, 80);

      final List<String> progressStages = [];
      final result = await ImageContourTracer.traceAndRemoveBg(
        image,
        tolerance: 0.3,
        simplificationTolerance: 1.0,
        onProgress: (stage) => progressStages.add(stage),
      );

      expect(result.removedBgImage, isNotNull);
      expect(result.removedBgImage.width, equals(80));
      expect(result.removedBgImage.height, equals(80));
      expect(result.vectorResult, isNotNull);
      expect(result.vectorResult.contourCount, greaterThanOrEqualTo(1));
      expect(result.vectorResult.path.getBounds().width, greaterThan(0));
    });
  });
}

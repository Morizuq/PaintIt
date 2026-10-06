import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Configuration options for raster image generation.
@immutable
class RasterExportConfig {
  /// Target scale factor (1.0 = standard, 2.0 = retina HD, 4.0 = ultra HD / print).
  final double pixelRatio;

  /// Optional background color. When null, the export has a transparent alpha channel.
  final Color? backgroundColor;

  /// Padding around the outermost vector content in world coordinates.
  final double padding;

  const RasterExportConfig({
    this.pixelRatio = 2.0,
    this.backgroundColor,
    this.padding = 16.0,
  }) : assert(pixelRatio > 0.0, 'pixelRatio must be positive');
}

/// Headless GPU-accelerated rasterization engine for converting [CanvasScene]
/// and vector selections into compressed PNG image bytes.
class RasterImageExporter {
  const RasterImageExporter._();

  /// Renders [scene] or [targetObjects] into compressed PNG bytes.
  ///
  /// Executes entirely client-side using Flutter's native [ui.PictureRecorder].
  static Future<Uint8List> exportToPng({
    required CanvasScene scene,
    List<CanvasObject>? targetObjects,
    RasterExportConfig config = const RasterExportConfig(),
  }) async {
    final List<CanvasObject> objects = targetObjects ?? scene.objects;
    if (objects.isEmpty) {
      return _renderBlankPng(config);
    }

    // 1. Calculate bounding rect of the target objects
    Rect bounds = objects.first.bounds;
    for (final obj in objects.skip(1)) {
      bounds = bounds.expandToInclude(obj.bounds);
    }

    final double pad = config.padding;
    final Rect paddedBounds = bounds.inflate(pad);

    final double exportWidth = paddedBounds.width * config.pixelRatio;
    final double exportHeight = paddedBounds.height * config.pixelRatio;

    // Safety checks against zero or degenerate dimensions with an upper safety ceiling
    final int targetWidthPx = math.min(
      8192,
      math.max(1, exportWidth.ceil()),
    );
    final int targetHeightPx = math.min(
      8192,
      math.max(1, exportHeight.ceil()),
    );

    // 2. Offscreen recording
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);

    // Apply scaling and world coordinate translation
    canvas.scale(config.pixelRatio, config.pixelRatio);
    canvas.translate(-paddedBounds.left, -paddedBounds.top);

    // Optional background fill
    if (config.backgroundColor != null) {
      final Paint bgPaint = Paint()..color = config.backgroundColor!;
      canvas.drawRect(paddedBounds, bgPaint);
    }

    // 3. Render all vector objects via domain polymorphic dispatch
    for (final obj in objects) {
      obj.render(canvas, obj.paintConfig);
    }

    // 4. Capture Picture and rasterize to PNG byte stream
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(targetWidthPx, targetHeightPx);

    final ByteData? byteData = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );

    if (byteData == null) {
      throw StateError('Failed to encode raster image to PNG format.');
    }

    return byteData.buffer.asUint8List();
  }

  static Future<Uint8List> _renderBlankPng(RasterExportConfig config) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    if (config.backgroundColor != null) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()..color = config.backgroundColor!,
      );
    }
    final ui.Image img = await recorder.endRecording().toImage(100, 100);
    final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
}

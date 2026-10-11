import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/material.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';

/// Raster → vector tracer for flat-colour artwork (logos, icons, lettering).
///
/// Pipeline (all tuned on a 468×188 px logo screenshot):
///
/// 1. **Palette** – flat (non-antialiased) pixels are clustered into a small
///    palette: background + N solid colours. Edge pixels are *not* used, so the
///    colours stay pure (no washed-out averages).
/// 2. **Supersample + label** – the image is bilinearly upscaled (up to 4×) and
///    every pixel is labelled. Antialiased ramp pixels are resolved along the
///    "background → colour" line, so the edge lands at the true 50 % point and
///    gray ramp pixels can never leak into an unrelated colour layer.
/// 3. **Marching squares** on a lightly blurred label mask, with the *same*
///    field used for inside/outside classification and edge interpolation.
///    Segments are linked through shared edge ids, so contours always close.
/// 4. **Corner detection + cubic Bézier fitting** (Schneider). Real corners
///    stay sharp, curves become a handful of cubics, straight runs become lines.
/// 5. Output is an explicit [PathCommand] list (exact, exportable) plus a Path.
///
/// Heavy work runs through [compute] on native platforms and cooperative
/// frame-yielding on web platforms, so the UI isolate is never blocked.

/// An independently extracted colour layer.
class TracedColorLayer {
  final Path path;
  final Color color;
  final int contourCount;
  final int vertexCount;
  final List<PathCommand> commands;

  const TracedColorLayer({
    required this.path,
    required this.color,
    required this.contourCount,
    required this.vertexCount,
    this.commands = const [],
  });
}

class TracedVectorResult {
  final Path path;
  final Color dominantColor;
  final Size sourceSize;
  final int contourCount;
  final int vertexCount;
  final List<TracedColorLayer> layers;

  /// Exact commands of every layer, concatenated (use for bounds / export).
  final List<PathCommand> commands;

  const TracedVectorResult({
    required this.path,
    required this.dominantColor,
    required this.sourceSize,
    required this.contourCount,
    required this.vertexCount,
    this.layers = const [],
    this.commands = const [],
  });
}

/// Unified result containing both the transparent background image and vector result.
class TraceAndRemoveBgResult {
  final ui.Image removedBgImage;
  final TracedVectorResult vectorResult;

  const TraceAndRemoveBgResult({
    required this.removedBgImage,
    required this.vectorResult,
  });
}

class ImageContourTracer {
  const ImageContourTracer._();

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Single-pass extraction that computes both background removal and vector
  /// tracing without duplicating palette extraction, classification, or image copies.
  ///
  /// On native platforms, heavy computation runs entirely within a background
  /// isolate via [compute]. On web platforms, cooperative micro-yielding allows
  /// the UI thread and loading indicators to animate smoothly without freezing.
  static Future<TraceAndRemoveBgResult> traceAndRemoveBg(
    ui.Image image, {
    double tolerance = 0.30,
    double simplificationTolerance = 0.25,
    double cornerDegrees = 35.0,
    bool invert = false,
    bool hollowInteriorHoles = true,
    Rect? cropRect,
    void Function(String stage)? onProgress,
  }) async {
    final ui.Image workImage = cropRect != null
        ? await _cropImage(image, cropRect)
        : image;

    final ByteData? byteData = await workImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    final Size size = Size(
      workImage.width.toDouble(),
      workImage.height.toDouble(),
    );
    if (byteData == null) {
      return TraceAndRemoveBgResult(
        removedBgImage: workImage,
        vectorResult: TracedVectorResult(
          path: Path(),
          dominantColor: const Color(0xFFEA3338),
          sourceSize: size,
          contourCount: 0,
          vertexCount: 0,
        ),
      );
    }

    final _CombinedTraceArgs args = _CombinedTraceArgs(
      px: byteData.buffer.asUint8List(),
      w: workImage.width,
      h: workImage.height,
      tolerance: tolerance,
      fitTolerance: math.max(0.02, simplificationTolerance),
      cornerDegrees: cornerDegrees,
      invert: invert,
      hollow: hollowInteriorHoles,
    );

    final _CombinedTraceRaw raw = kIsWeb
        ? await _combinedTraceCoreWeb(args, onProgress: onProgress)
        : await compute(_combinedTraceCore, args);

    final ui.ImmutableBuffer buf =
        await ui.ImmutableBuffer.fromUint8List(raw.removedBgBytes);
    final ui.ImageDescriptor desc = ui.ImageDescriptor.raw(
      buf,
      width: workImage.width,
      height: workImage.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final ui.Codec codec = await desc.instantiateCodec();
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ui.Image removedBgImage = frame.image;

    final List<TracedColorLayer> layers = [
      for (final _RawLayer l in raw.rawTrace.layers)
        TracedColorLayer(
          path: PathCommands.toPath(l.commands),
          color: Color(l.argb),
          contourCount: l.contours,
          vertexCount: l.vertices,
          commands: l.commands,
        ),
    ];

    TracedVectorResult vectorResult;
    if (layers.isEmpty) {
      vectorResult = TracedVectorResult(
        path: Path(),
        dominantColor: Color(raw.rawTrace.dominantArgb),
        sourceSize: size,
        contourCount: 0,
        vertexCount: 0,
      );
    } else {
      final List<PathCommand> allCommands = [
        for (final TracedColorLayer l in layers) ...l.commands,
      ];
      final Path combined = Path()..fillType = PathFillType.evenOdd;
      for (final TracedColorLayer l in layers) {
        combined.addPath(l.path, Offset.zero);
      }
      vectorResult = TracedVectorResult(
        path: combined,
        dominantColor: Color(raw.rawTrace.dominantArgb),
        sourceSize: size,
        contourCount: layers.fold(0, (a, l) => a + l.contourCount),
        vertexCount: layers.fold(0, (a, l) => a + l.vertexCount),
        layers: layers.length > 1 ? layers : const [],
        commands: allCommands,
      );
    }

    return TraceAndRemoveBgResult(
      removedBgImage: removedBgImage,
      vectorResult: vectorResult,
    );
  }

  /// [tolerance]: how far apart (fraction of max RGB distance) two colours must
  /// be to count as different palette entries. Higher = more colours merge
  /// into the background / each other.
  ///
  /// [simplificationTolerance]: max curve-fit error in SOURCE pixels.
  /// 0.25 is a good default now that contours are sub-pixel accurate
  /// (the old default of 1.0 px was ~12 % of a letter stroke).
  static Future<TracedVectorResult> traceVector(
    ui.Image image, {
    double tolerance = 0.30,
    double simplificationTolerance = 0.25,
    double cornerDegrees = 35.0,
    bool invert = false,
    bool hollowInteriorHoles = true,
    Rect? cropRect,
  }) async {
    final ui.Image workImage = cropRect != null
        ? await _cropImage(image, cropRect)
        : image;

    final ByteData? byteData = await workImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    final Size size = Size(
      workImage.width.toDouble(),
      workImage.height.toDouble(),
    );
    if (byteData == null) {
      return TracedVectorResult(
        path: Path(),
        dominantColor: const Color(0xFFEA3338),
        sourceSize: size,
        contourCount: 0,
        vertexCount: 0,
      );
    }

    final _RawTrace raw = kIsWeb
        ? (await _combinedTraceCoreWeb(
            _CombinedTraceArgs(
              px: byteData.buffer.asUint8List(),
              w: workImage.width,
              h: workImage.height,
              tolerance: tolerance,
              fitTolerance: math.max(0.02, simplificationTolerance),
              cornerDegrees: cornerDegrees,
              invert: invert,
              hollow: hollowInteriorHoles,
            ),
          )).rawTrace
        : await compute(
            _traceCore,
            _TraceArgs(
              px: byteData.buffer.asUint8List(),
              w: workImage.width,
              h: workImage.height,
              tolerance: tolerance,
              fitTolerance: math.max(0.02, simplificationTolerance),
              cornerDegrees: cornerDegrees,
              invert: invert,
              hollow: hollowInteriorHoles,
            ),
          );

    final List<TracedColorLayer> layers = [
      for (final _RawLayer l in raw.layers)
        TracedColorLayer(
          path: PathCommands.toPath(l.commands),
          color: Color(l.argb),
          contourCount: l.contours,
          vertexCount: l.vertices,
          commands: l.commands,
        ),
    ];

    if (layers.isEmpty) {
      return TracedVectorResult(
        path: Path(),
        dominantColor: Color(raw.dominantArgb),
        sourceSize: size,
        contourCount: 0,
        vertexCount: 0,
      );
    }

    final List<PathCommand> allCommands = [
      for (final TracedColorLayer l in layers) ...l.commands,
    ];
    final Path combined = Path()..fillType = PathFillType.evenOdd;
    for (final TracedColorLayer l in layers) {
      combined.addPath(l.path, Offset.zero);
    }

    return TracedVectorResult(
      path: combined,
      dominantColor: Color(raw.dominantArgb),
      sourceSize: size,
      contourCount: layers.fold(0, (a, l) => a + l.contourCount),
      vertexCount: layers.fold(0, (a, l) => a + l.vertexCount),
      layers: layers.length > 1 ? layers : const [],
      commands: allCommands,
    );
  }

  /// Backwards-compatible wrapper.
  static Future<Path> traceImageToPath(
    ui.Image image, {
    double tolerance = 0.30,
    double simplificationTolerance = 0.25,
    bool invert = false,
    bool hollowInteriorHoles = true,
    Rect? cropRect,
  }) async {
    final result = await traceVector(
      image,
      tolerance: tolerance,
      simplificationTolerance: simplificationTolerance,
      invert: invert,
      hollowInteriorHoles: hollowInteriorHoles,
      cropRect: cropRect,
    );
    return result.path;
  }

  /// Image with the background made transparent (preview only, native res).
  static Future<ui.Image> buildRemovedBgImage(
    ui.Image image, {
    double tolerance = 0.30,
    bool invert = false,
    bool hollowInteriorHoles = true,
    Rect? cropRect,
  }) async {
    final ui.Image workImage = cropRect != null
        ? await _cropImage(image, cropRect)
        : image;

    final ByteData? byteData = await workImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (byteData == null) return workImage;

    final int w = workImage.width;
    final int h = workImage.height;
    final Uint8List px = byteData.buffer.asUint8List();

    final Uint8List out = kIsWeb
        ? _removeBgCore(
            _RemoveBgArgs(
              px: px,
              w: w,
              h: h,
              tolerance: tolerance,
              invert: invert,
              hollow: hollowInteriorHoles,
            ),
          )
        : await compute(
            _removeBgCore,
            _RemoveBgArgs(
              px: px,
              w: w,
              h: h,
              tolerance: tolerance,
              invert: invert,
              hollow: hollowInteriorHoles,
            ),
          );

    final ui.ImmutableBuffer buf = await ui.ImmutableBuffer.fromUint8List(out);
    final ui.ImageDescriptor desc = ui.ImageDescriptor.raw(
      buf,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final ui.Codec codec = await desc.instantiateCodec();
    final ui.FrameInfo frame = await codec.getNextFrame();
    return frame.image;
  }

  static Future<ui.Image> _cropImage(ui.Image image, Rect cropRect) async {
    final int w = image.width;
    final int h = image.height;
    final int x0 = _ci((cropRect.left * w).round(), 0, w);
    final int y0 = _ci((cropRect.top * h).round(), 0, h);
    final int x1 = _ci((cropRect.right * w).round(), 0, w);
    final int y1 = _ci((cropRect.bottom * h).round(), 0, h);
    final int cw = _ci(x1 - x0, 1, w);
    final int ch = _ci(y1 - y0, 1, h);

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(x0.toDouble(), y0.toDouble(), cw.toDouble(), ch.toDouble()),
      Rect.fromLTWH(0, 0, cw.toDouble(), ch.toDouble()),
      Paint(),
    );
    return recorder.endRecording().toImage(cw, ch);
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Isolate payloads
// ═════════════════════════════════════════════════════════════════════════════

class _TraceArgs {
  final Uint8List px;
  final int w;
  final int h;
  final double tolerance;
  final double fitTolerance;
  final double cornerDegrees;
  final bool invert;
  final bool hollow;

  const _TraceArgs({
    required this.px,
    required this.w,
    required this.h,
    required this.tolerance,
    required this.fitTolerance,
    required this.cornerDegrees,
    required this.invert,
    required this.hollow,
  });
}

class _RawLayer {
  final int argb;
  final List<PathCommand> commands;
  final int contours;
  final int vertices;
  const _RawLayer(this.argb, this.commands, this.contours, this.vertices);
}

class _RawTrace {
  final int dominantArgb;
  final List<_RawLayer> layers;
  const _RawTrace(this.dominantArgb, this.layers);
}

class _RemoveBgArgs {
  final Uint8List px;
  final int w;
  final int h;
  final double tolerance;
  final bool invert;
  final bool hollow;

  const _RemoveBgArgs({
    required this.px,
    required this.w,
    required this.h,
    required this.tolerance,
    required this.invert,
    required this.hollow,
  });
}

class _CombinedTraceArgs {
  final Uint8List px;
  final int w;
  final int h;
  final double tolerance;
  final double fitTolerance;
  final double cornerDegrees;
  final bool invert;
  final bool hollow;

  const _CombinedTraceArgs({
    required this.px,
    required this.w,
    required this.h,
    required this.tolerance,
    required this.fitTolerance,
    required this.cornerDegrees,
    required this.invert,
    required this.hollow,
  });
}

class _CombinedTraceRaw {
  final Uint8List removedBgBytes;
  final _RawTrace rawTrace;

  const _CombinedTraceRaw({
    required this.removedBgBytes,
    required this.rawTrace,
  });
}

Uint8List _buildRemovedBgBytes(
  Uint8List px,
  int w,
  int h,
  _Palette pal,
  double radius,
  bool hasAlpha,
  bool invert,
  bool hollow,
) {
  if (pal.fg.isEmpty) return px;
  final Uint8List labels = _classify(
    px,
    w,
    h,
    1,
    pal,
    radius,
    hasAlpha,
  );
  if (!invert && !hollow) _fillInterior(labels, w, h);

  final Uint8List out = Uint8List(w * h * 4);
  for (int i = 0; i < w * h; i++) {
    final bool fg = invert ? labels[i] == 0 : labels[i] != 0;
    if (fg) {
      out[i * 4] = px[i * 4];
      out[i * 4 + 1] = px[i * 4 + 1];
      out[i * 4 + 2] = px[i * 4 + 2];
      out[i * 4 + 3] = 255;
    }
  }
  return out;
}

Uint8List _removeBgCore(_RemoveBgArgs args) {
  final int w = args.w;
  final int h = args.h;
  final Uint8List px = args.px;
  final bool hasAlpha = _hasAlpha(px, w * h);
  final _Palette pal = _buildPalette(px, w, h, args.tolerance, hasAlpha);
  return _buildRemovedBgBytes(
    px,
    w,
    h,
    pal,
    args.tolerance * 441.67 * 0.5,
    hasAlpha,
    args.invert,
    args.hollow,
  );
}

_CombinedTraceRaw _combinedTraceCore(_CombinedTraceArgs a) {
  final int w = a.w;
  final int h = a.h;
  final Uint8List px = a.px;

  final bool hasAlpha = _hasAlpha(px, w * h);
  final _Palette pal = _buildPalette(px, w, h, a.tolerance, hasAlpha);
  if (pal.fg.isEmpty) {
    return _CombinedTraceRaw(
      removedBgBytes: px,
      rawTrace: const _RawTrace(0xFFEA3338, []),
    );
  }

  // 1. Build removed-bg image bytes at 1x native resolution
  final Uint8List removedBgBytes = _buildRemovedBgBytes(
    px,
    w,
    h,
    pal,
    a.tolerance * 441.67 * 0.5,
    hasAlpha,
    a.invert,
    a.hollow,
  );

  // 2. Build vector trace at supersampled subpixel resolution
  final int S = math.min(4, math.max(1, (1600 / math.max(w, h)).ceil()));
  final int W = w * S;
  final int H = h * S;

  final Uint8List labels = _classify(
    px,
    w,
    h,
    S,
    pal,
    a.tolerance * 441.67 * 0.5,
    hasAlpha,
  );

  final List<int> targets = [];
  final List<int> colors = [];
  if (a.invert) {
    targets.add(0);
    colors.add(_argb(pal.bg ?? const <double>[0, 0, 0]));
  } else {
    if (!a.hollow) _fillInterior(labels, W, H);
    for (int k = 1; k <= pal.fg.length; k++) {
      targets.add(k);
      colors.add(_argb(pal.fg[k - 1]));
    }
  }

  final List<_RawLayer> layers = [];
  for (int li = 0; li < targets.length; li++) {
    final List<List<Offset>> loops = _extractLoops(
      labels,
      W,
      H,
      targets[li],
      S,
    );
    final List<PathCommand> cmds = [];
    int contours = 0;
    int vertices = 0;
    for (final List<Offset> loop in loops) {
      if (loop.length < 8) continue;
      if (_area(loop) < 1.5) continue;
      final (List<PathCommand> c, int anchors) = _fitContour(
        loop,
        a.fitTolerance,
        a.cornerDegrees,
        0.7,
      );
      if (c.isEmpty) continue;
      cmds.addAll(c);
      contours++;
      vertices += anchors;
    }
    if (contours > 0) {
      layers.add(_RawLayer(colors[li], cmds, contours, vertices));
    }
  }

  final _RawTrace rawTrace = _RawTrace(
    a.invert ? colors.first : _argb(pal.fg.first),
    layers,
  );

  return _CombinedTraceRaw(
    removedBgBytes: removedBgBytes,
    rawTrace: rawTrace,
  );
}

Future<_CombinedTraceRaw> _combinedTraceCoreWeb(
  _CombinedTraceArgs a, {
  void Function(String stage)? onProgress,
}) async {
  onProgress?.call('Analyzing colors & background…');
  await Future<void>.delayed(Duration.zero);

  final int w = a.w;
  final int h = a.h;
  final Uint8List px = a.px;

  final bool hasAlpha = _hasAlpha(px, w * h);
  final _Palette pal = _buildPalette(px, w, h, a.tolerance, hasAlpha);
  if (pal.fg.isEmpty) {
    return _CombinedTraceRaw(
      removedBgBytes: px,
      rawTrace: const _RawTrace(0xFFEA3338, []),
    );
  }

  final Uint8List removedBgBytes = _buildRemovedBgBytes(
    px,
    w,
    h,
    pal,
    a.tolerance * 441.67 * 0.5,
    hasAlpha,
    a.invert,
    a.hollow,
  );

  onProgress?.call('Tracing vector contours…');
  await Future<void>.delayed(Duration.zero);

  final int S = math.min(4, math.max(1, (1600 / math.max(w, h)).ceil()));
  final int W = w * S;
  final int H = h * S;

  final Uint8List labels = await _classifyAsyncWeb(
    px,
    w,
    h,
    S,
    pal,
    a.tolerance * 441.67 * 0.5,
    hasAlpha,
  );

  final List<int> targets = [];
  final List<int> colors = [];
  if (a.invert) {
    targets.add(0);
    colors.add(_argb(pal.bg ?? const <double>[0, 0, 0]));
  } else {
    if (!a.hollow) _fillInterior(labels, W, H);
    for (int k = 1; k <= pal.fg.length; k++) {
      targets.add(k);
      colors.add(_argb(pal.fg[k - 1]));
    }
  }

  onProgress?.call('Fitting Bézier curves…');
  await Future<void>.delayed(Duration.zero);

  final List<_RawLayer> layers = [];
  for (int li = 0; li < targets.length; li++) {
    final List<List<Offset>> loops = _extractLoops(
      labels,
      W,
      H,
      targets[li],
      S,
    );
    final List<PathCommand> cmds = [];
    int contours = 0;
    int vertices = 0;
    for (int i = 0; i < loops.length; i++) {
      if (i > 0 && i % 4 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final List<Offset> loop = loops[i];
      if (loop.length < 8) continue;
      if (_area(loop) < 1.5) continue;
      final (List<PathCommand> c, int anchors) = _fitContour(
        loop,
        a.fitTolerance,
        a.cornerDegrees,
        0.7,
      );
      if (c.isEmpty) continue;
      cmds.addAll(c);
      contours++;
      vertices += anchors;
    }
    if (contours > 0) {
      layers.add(_RawLayer(colors[li], cmds, contours, vertices));
    }
  }

  final _RawTrace rawTrace = _RawTrace(
    a.invert ? colors.first : _argb(pal.fg.first),
    layers,
  );

  return _CombinedTraceRaw(
    removedBgBytes: removedBgBytes,
    rawTrace: rawTrace,
  );
}

Future<Uint8List> _classifyAsyncWeb(
  Uint8List px,
  int w,
  int h,
  int S,
  _Palette pal,
  double radius,
  bool hasAlpha,
) async {
  final int W = w * S;
  final int H = h * S;
  final Uint8List labels = Uint8List(W * H);
  if (pal.fg.isEmpty) return labels;

  final Int32List x0s = Int32List(W);
  final Int32List x1s = Int32List(W);
  final Float32List fxs = Float32List(W);
  for (int X = 0; X < W; X++) {
    final double sx = (X + 0.5) / S - 0.5;
    final int x0 = sx.floor();
    fxs[X] = sx - x0;
    x0s[X] = _ci(x0, 0, w - 1);
    x1s[X] = _ci(x0 + 1, 0, w - 1);
  }

  for (int Y = 0; Y < H; Y++) {
    if (Y > 0 && Y % 64 == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    final double sy = (Y + 0.5) / S - 0.5;
    final int y0 = sy.floor();
    final double fy = sy - y0;
    final int row0 = _ci(y0, 0, h - 1) * w;
    final int row1 = _ci(y0 + 1, 0, h - 1) * w;

    for (int X = 0; X < W; X++) {
      final double fx = fxs[X];
      final double w00 = (1 - fx) * (1 - fy);
      final double w10 = fx * (1 - fy);
      final double w01 = (1 - fx) * fy;
      final double w11 = fx * fy;
      final int o00 = (row0 + x0s[X]) * 4;
      final int o10 = (row0 + x1s[X]) * 4;
      final int o01 = (row1 + x0s[X]) * 4;
      final int o11 = (row1 + x1s[X]) * 4;

      double r, g, b;
      if (hasAlpha) {
        final double a00 = px[o00 + 3] * w00;
        final double a10 = px[o10 + 3] * w10;
        final double a01 = px[o01 + 3] * w01;
        final double a11 = px[o11 + 3] * w11;
        final double aSum = a00 + a10 + a01 + a11;
        if (aSum <= 128) continue;
        r =
            (px[o00] * a00 + px[o10] * a10 + px[o01] * a01 + px[o11] * a11) /
            aSum;
        g =
            (px[o00 + 1] * a00 +
                px[o10 + 1] * a10 +
                px[o01 + 1] * a01 +
                px[o11 + 1] * a11) /
            aSum;
        b =
            (px[o00 + 2] * a00 +
                px[o10 + 2] * a10 +
                px[o01 + 2] * a01 +
                px[o11 + 2] * a11) /
            aSum;
      } else {
        r = px[o00] * w00 + px[o10] * w10 + px[o01] * w01 + px[o11] * w11;
        g =
            px[o00 + 1] * w00 +
            px[o10 + 1] * w10 +
            px[o01 + 1] * w01 +
            px[o11 + 1] * w11;
        b =
            px[o00 + 2] * w00 +
            px[o10 + 2] * w10 +
            px[o01 + 2] * w01 +
            px[o11 + 2] * w11;
      }

      int best = 0;
      double bestD = double.infinity;
      if (pal.bg != null) {
        final double dr = r - pal.bg![0];
        final double dg = g - pal.bg![1];
        final double db = b - pal.bg![2];
        bestD = dr * dr + dg * dg + db * db;
      }
      for (int k = 0; k < pal.fg.length; k++) {
        final double dr = r - pal.fg[k][0];
        final double dg = g - pal.fg[k][1];
        final double db = b - pal.fg[k][2];
        final double d = dr * dr + dg * dg + db * db;
        if (d < bestD) {
          bestD = d;
          best = k + 1;
        }
      }
      labels[Y * W + X] = best;
    }
  }
  return labels;
}

// ═════════════════════════════════════════════════════════════════════════════
// Core (top-level so it can run in a background isolate)
// ═════════════════════════════════════════════════════════════════════════════

_RawTrace _traceCore(_TraceArgs a) {
  final int w = a.w;
  final int h = a.h;
  final Uint8List px = a.px;

  final bool hasAlpha = _hasAlpha(px, w * h);
  final _Palette pal = _buildPalette(px, w, h, a.tolerance, hasAlpha);
  if (pal.fg.isEmpty) return const _RawTrace(0xFFEA3338, []);

  // Supersample small images so edges are located to ~1/4 px.
  final int S = math.min(4, math.max(1, (1600 / math.max(w, h)).ceil()));
  final int W = w * S;
  final int H = h * S;

  final Uint8List labels = _classify(
    px,
    w,
    h,
    S,
    pal,
    a.tolerance * 441.67 * 0.5,
    hasAlpha,
  );

  final List<int> targets = [];
  final List<int> colors = [];
  if (a.invert) {
    targets.add(0);
    colors.add(_argb(pal.bg ?? const <double>[0, 0, 0]));
  } else {
    if (!a.hollow) _fillInterior(labels, W, H);
    for (int k = 1; k <= pal.fg.length; k++) {
      targets.add(k);
      colors.add(_argb(pal.fg[k - 1]));
    }
  }

  final List<_RawLayer> layers = [];
  for (int li = 0; li < targets.length; li++) {
    final List<List<Offset>> loops = _extractLoops(
      labels,
      W,
      H,
      targets[li],
      S,
    );
    final List<PathCommand> cmds = [];
    int contours = 0;
    int vertices = 0;
    for (final List<Offset> loop in loops) {
      if (loop.length < 8) continue;
      if (_area(loop) < 1.5) continue; // despeckle (source px²)
      final (List<PathCommand> c, int anchors) = _fitContour(
        loop,
        a.fitTolerance,
        a.cornerDegrees,
        0.7,
      );
      if (c.isEmpty) continue;
      cmds.addAll(c);
      contours++;
      vertices += anchors;
    }
    if (contours > 0) {
      layers.add(_RawLayer(colors[li], cmds, contours, vertices));
    }
  }

  return _RawTrace(a.invert ? colors.first : _argb(pal.fg.first), layers);
}

int _ci(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

int _c8(double v) => v.isNaN ? 0 : _ci(v.round(), 0, 255);

int _argb(List<double> c) =>
    0xFF000000 | (_c8(c[0]) << 16) | (_c8(c[1]) << 8) | _c8(c[2]);

bool _hasAlpha(Uint8List px, int total) {
  int semi = 0;
  final int step = math.max(1, total ~/ 1000);
  for (int i = 0; i < total; i += step) {
    if (px[i * 4 + 3] < 250) semi++;
  }
  return semi > (total / step * 0.05);
}

// ── Palette ──────────────────────────────────────────────────────────────────

class _Palette {
  /// Background colour (null for images that carry real transparency).
  final List<double>? bg;
  final List<List<double>> fg;

  /// Per fg colour: [vx, vy, vz, vv] where v = fg - bg and vv = |v|².
  final List<List<double>> vec;

  _Palette(this.bg, this.fg) : vec = _paletteVectors(bg, fg);
}

List<List<double>> _paletteVectors(List<double>? bg, List<List<double>> fg) {
  return [
    for (final List<double> c in fg)
      if (bg == null)
        const <double>[0, 0, 0, 1]
      else
        <double>[
          c[0] - bg[0],
          c[1] - bg[1],
          c[2] - bg[2],
          math.max(
            1.0,
            (c[0] - bg[0]) * (c[0] - bg[0]) +
                (c[1] - bg[1]) * (c[1] - bg[1]) +
                (c[2] - bg[2]) * (c[2] - bg[2]),
          ),
        ],
  ];
}

_Palette _buildPalette(
  Uint8List px,
  int w,
  int h,
  double tolerance,
  bool hasAlpha,
) {
  final List<double>? bg = hasAlpha ? null : _borderMedian(px, w, h);
  final double radius = tolerance * 441.67 * 0.5;

  List<List<double>> fg = _cluster(px, w, h, bg, radius, true);
  if (fg.isEmpty) fg = _cluster(px, w, h, bg, radius, false);
  return _Palette(bg, fg);
}

/// Median (not mean) so a stray edge strip can't pollute the background colour.
List<double> _borderMedian(Uint8List px, int w, int h) {
  final List<int> rs = [], gs = [], bs = [];
  void add(int x, int y) {
    final int o = (y * w + x) * 4;
    rs.add(px[o]);
    gs.add(px[o + 1]);
    bs.add(px[o + 2]);
  }

  final int bw = math.max(1, math.min(2, math.min(w, h) ~/ 4));
  for (int i = 0; i < bw; i++) {
    for (int x = 0; x < w; x++) {
      add(x, i);
      add(x, h - 1 - i);
    }
  }
  for (int y = bw; y < h - bw; y++) {
    for (int i = 0; i < bw; i++) {
      add(i, y);
      add(w - 1 - i, y);
    }
  }
  rs.sort();
  gs.sort();
  bs.sort();
  final int m = rs.length ~/ 2;
  return <double>[rs[m].toDouble(), gs[m].toDouble(), bs[m].toDouble()];
}

bool _isFlat(Uint8List px, int w, int i) {
  final int o = i * 4;
  for (final int d in <int>[-4, 4, -4 * w, 4 * w]) {
    final int n = o + d;
    if (px[n + 3] <= 128) return false;
    final int dr = px[o] - px[n];
    final int dg = px[o + 1] - px[n + 1];
    final int db = px[o + 2] - px[n + 2];
    if (dr * dr + dg * dg + db * db > 324) return false; // 18²
  }
  return true;
}

List<List<double>> _cluster(
  Uint8List px,
  int w,
  int h,
  List<double>? bg,
  double radius,
  bool requireFlat,
) {
  // each: [sumR, sumG, sumB, count]
  final List<List<double>> cl = [];
  final int stride = math.max(1, (w * h) ~/ 40000);
  int total = 0;

  for (int y = 1; y < h - 1; y++) {
    for (int x = 1; x < w - 1; x++) {
      final int i = y * w + x;
      if (i % stride != 0) continue;
      final int o = i * 4;
      if (px[o + 3] <= 128) continue;
      if (requireFlat && !_isFlat(px, w, i)) continue;

      final double r = px[o].toDouble();
      final double g = px[o + 1].toDouble();
      final double b = px[o + 2].toDouble();

      if (bg != null) {
        final double dr = r - bg[0], dg = g - bg[1], db = b - bg[2];
        if (math.sqrt(dr * dr + dg * dg + db * db) <= radius) continue;
      }

      int best = -1;
      double bestD = radius;
      for (int c = 0; c < cl.length; c++) {
        final double n = cl[c][3];
        final double dr = r - cl[c][0] / n;
        final double dg = g - cl[c][1] / n;
        final double db = b - cl[c][2] / n;
        final double d = math.sqrt(dr * dr + dg * dg + db * db);
        if (d < bestD) {
          bestD = d;
          best = c;
        }
      }
      if (best >= 0) {
        cl[best][0] += r;
        cl[best][1] += g;
        cl[best][2] += b;
        cl[best][3] += 1;
        total++;
      } else if (cl.length < 8) {
        cl.add(<double>[r, g, b, 1]);
        total++;
      }
    }
  }
  if (total == 0) return const [];

  final List<List<double>> kept = [
    for (final List<double> c in cl)
      if (c[3] / total >= 0.015) c,
  ]..sort((a, b) => b[3].compareTo(a[3]));

  return [
    for (final List<double> c in kept.take(6))
      <double>[c[0] / c[3], c[1] / c[3], c[2] / c[3]],
  ];
}

// ── Supersampled labelling ───────────────────────────────────────────────────

/// Returns one label per upscaled pixel: 0 = background, k = fg colour k-1.
Uint8List _classify(
  Uint8List px,
  int w,
  int h,
  int S,
  _Palette pal,
  double radius,
  bool hasAlpha,
) {
  final int W = w * S;
  final int H = h * S;
  final Uint8List labels = Uint8List(W * H);
  if (pal.fg.isEmpty) return labels;

  final Int32List x0s = Int32List(W);
  final Int32List x1s = Int32List(W);
  final Float32List fxs = Float32List(W);
  for (int X = 0; X < W; X++) {
    final double sx = (X + 0.5) / S - 0.5;
    final int x0 = sx.floor();
    fxs[X] = sx - x0;
    x0s[X] = _ci(x0, 0, w - 1);
    x1s[X] = _ci(x0 + 1, 0, w - 1);
  }

  for (int Y = 0; Y < H; Y++) {
    final double sy = (Y + 0.5) / S - 0.5;
    final int y0 = sy.floor();
    final double fy = sy - y0;
    final int row0 = _ci(y0, 0, h - 1) * w;
    final int row1 = _ci(y0 + 1, 0, h - 1) * w;

    for (int X = 0; X < W; X++) {
      final double fx = fxs[X];
      final double w00 = (1 - fx) * (1 - fy);
      final double w10 = fx * (1 - fy);
      final double w01 = (1 - fx) * fy;
      final double w11 = fx * fy;
      final int o00 = (row0 + x0s[X]) * 4;
      final int o10 = (row0 + x1s[X]) * 4;
      final int o01 = (row1 + x0s[X]) * 4;
      final int o11 = (row1 + x1s[X]) * 4;

      double r, g, b;
      if (hasAlpha) {
        final double a00 = px[o00 + 3] * w00;
        final double a10 = px[o10 + 3] * w10;
        final double a01 = px[o01 + 3] * w01;
        final double a11 = px[o11 + 3] * w11;
        final double aSum = a00 + a10 + a01 + a11;
        if (aSum <= 128) continue; // label stays 0 (transparent)
        r =
            (px[o00] * a00 + px[o10] * a10 + px[o01] * a01 + px[o11] * a11) /
            aSum;
        g =
            (px[o00 + 1] * a00 +
                px[o10 + 1] * a10 +
                px[o01 + 1] * a01 +
                px[o11 + 1] * a11) /
            aSum;
        b =
            (px[o00 + 2] * a00 +
                px[o10 + 2] * a10 +
                px[o01 + 2] * a01 +
                px[o11 + 2] * a11) /
            aSum;
      } else {
        r = px[o00] * w00 + px[o10] * w10 + px[o01] * w01 + px[o11] * w11;
        g =
            px[o00 + 1] * w00 +
            px[o10 + 1] * w10 +
            px[o01 + 1] * w01 +
            px[o11 + 1] * w11;
        b =
            px[o00 + 2] * w00 +
            px[o10 + 2] * w10 +
            px[o01 + 2] * w01 +
            px[o11 + 2] * w11;
      }
      labels[Y * W + X] = _pick(r, g, b, pal, radius, hasAlpha);
    }
  }
  return labels;
}

int _pick(
  double r,
  double g,
  double b,
  _Palette pal,
  double radius,
  bool hasAlpha,
) {
  final List<double>? bg = pal.bg;

  // Transparent-background images: only choose among the foreground colours.
  if (bg == null) {
    int nk = 1;
    double nd = double.infinity;
    for (int k = 0; k < pal.fg.length; k++) {
      final List<double> c = pal.fg[k];
      final double dr = r - c[0], dg = g - c[1], db = b - c[2];
      final double d = dr * dr + dg * dg + db * db;
      if (d < nd) {
        nd = d;
        nk = k + 1;
      }
    }
    return nk;
  }

  // Resolve along the bg → colour line. A gray ramp pixel between a dark
  // background and white text lies ON that line, so it can't be mistaken for red.
  int bestK = 0;
  double bestD = double.infinity;
  double bestT = 0;
  for (int k = 0; k < pal.fg.length; k++) {
    final List<double> v = pal.vec[k];
    double t =
        ((r - bg[0]) * v[0] + (g - bg[1]) * v[1] + (b - bg[2]) * v[2]) / v[3];
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    final double dr = r - (bg[0] + t * v[0]);
    final double dg = g - (bg[1] + t * v[1]);
    final double db = b - (bg[2] + t * v[2]);
    final double d = math.sqrt(dr * dr + dg * dg + db * db);
    if (d < bestD) {
      bestD = d;
      bestK = k;
      bestT = t;
    }
  }
  if (bestD <= radius) return bestT >= 0.5 ? bestK + 1 : 0;

  // Not on any ramp (e.g. two fg colours touching): plain nearest colour.
  double nd =
      (r - bg[0]) * (r - bg[0]) +
      (g - bg[1]) * (g - bg[1]) +
      (b - bg[2]) * (b - bg[2]);
  int nk = 0;
  for (int k = 0; k < pal.fg.length; k++) {
    final List<double> c = pal.fg[k];
    final double d =
        (r - c[0]) * (r - c[0]) +
        (g - c[1]) * (g - c[1]) +
        (b - c[2]) * (b - c[2]);
    if (d < nd) {
      nd = d;
      nk = k + 1;
    }
  }
  return nk;
}

/// "Fill interior" mode: background-labelled pixels NOT connected to the image
/// border (letter counters etc.) take the label of the nearest fg pixel on
/// their left.
void _fillInterior(Uint8List labels, int W, int H) {
  final int total = W * H;
  final Uint8List reached = Uint8List(total);
  final Int32List q = Int32List(total);
  int head = 0, tail = 0;

  void seed(int i) {
    if (labels[i] == 0 && reached[i] == 0) {
      reached[i] = 1;
      q[tail++] = i;
    }
  }

  for (int x = 0; x < W; x++) {
    seed(x);
    seed((H - 1) * W + x);
  }
  for (int y = 0; y < H; y++) {
    seed(y * W);
    seed(y * W + W - 1);
  }
  while (head < tail) {
    final int i = q[head++];
    final int x = i % W;
    final int y = i ~/ W;
    if (x > 0) seed(i - 1);
    if (x < W - 1) seed(i + 1);
    if (y > 0) seed(i - W);
    if (y < H - 1) seed(i + W);
  }

  for (int y = 0; y < H; y++) {
    int last = 0;
    for (int x = 0; x < W; x++) {
      final int i = y * W + x;
      if (labels[i] != 0) {
        last = labels[i];
      } else if (reached[i] == 0) {
        labels[i] = last == 0 ? 1 : last;
      }
    }
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Marching squares (segments linked through shared edge ids)
// ═════════════════════════════════════════════════════════════════════════════

// Sides: 0 = N, 1 = E, 2 = S, 3 = W. Pairs are (from, to) with the foreground
// on the left of the direction of travel. Cases 5 and 10 are saddles.
const List<List<int>> _segTable = [
  [], // 0
  [2, 3], // 1
  [1, 2], // 2
  [1, 3], // 3
  [0, 1], // 4
  [], // 5 (saddle)
  [0, 2], // 6
  [0, 3], // 7
  [3, 0], // 8
  [2, 0], // 9
  [], // 10 (saddle)
  [1, 0], // 11
  [3, 1], // 12
  [2, 1], // 13
  [3, 2], // 14
  [], // 15
];

/// Closed contours of `labels == target`, in SOURCE pixel coordinates.
List<List<Offset>> _extractLoops(
  Uint8List labels,
  int W,
  int H,
  int target,
  int S,
) {
  final int pw = W + 2;
  final int ph = H + 2;

  // 3x3 binomial blur (separable) of the binary mask, zero-padded by 1 sample so
  // every contour closes.
  final Float32List tmp = Float32List(W * H);
  for (int y = 0; y < H; y++) {
    final int row = y * W;
    for (int x = 0; x < W; x++) {
      final int xl = x > 0 ? x - 1 : 0;
      final int xr = x < W - 1 ? x + 1 : W - 1;
      tmp[row + x] =
          (labels[row + xl] == target ? 1.0 : 0.0) +
          2.0 * (labels[row + x] == target ? 1.0 : 0.0) +
          (labels[row + xr] == target ? 1.0 : 0.0);
    }
  }
  final Float32List f = Float32List(pw * ph);
  for (int y = 0; y < H; y++) {
    final int yu = (y > 0 ? y - 1 : 0) * W;
    final int yd = (y < H - 1 ? y + 1 : H - 1) * W;
    final int yc = y * W;
    for (int x = 0; x < W; x++) {
      f[(y + 1) * pw + x + 1] =
          (tmp[yu + x] + 2.0 * tmp[yc + x] + tmp[yd + x]) / 16.0;
    }
  }

  final int off = pw * ph;
  int sideId(int side, int x, int y) {
    switch (side) {
      case 0:
        return y * pw + x;
      case 1:
        return off + y * pw + x + 1;
      case 2:
        return (y + 1) * pw + x;
      default:
        return off + y * pw + x;
    }
  }

  final Map<int, int> next = <int, int>{};
  for (int cy = 0; cy < ph - 1; cy++) {
    for (int cx = 0; cx < pw - 1; cx++) {
      final double tl = f[cy * pw + cx];
      final double tr = f[cy * pw + cx + 1];
      final double bl = f[(cy + 1) * pw + cx];
      final double br = f[(cy + 1) * pw + cx + 1];
      final int idx =
          (tl >= 0.5 ? 8 : 0) |
          (tr >= 0.5 ? 4 : 0) |
          (br >= 0.5 ? 2 : 0) |
          (bl >= 0.5 ? 1 : 0);
      if (idx == 0 || idx == 15) continue;

      List<int> segs;
      if (idx == 5 || idx == 10) {
        final bool connected = (tl + tr + br + bl) / 4.0 >= 0.5;
        if (idx == 5) {
          segs = connected ? const [2, 1, 3, 0] : const [2, 3, 0, 1];
        } else {
          segs = connected ? const [1, 0, 3, 2] : const [3, 0, 1, 2];
        }
      } else {
        segs = _segTable[idx];
      }
      for (int s = 0; s + 1 < segs.length; s += 2) {
        next[sideId(segs[s], cx, cy)] = sideId(segs[s + 1], cx, cy);
      }
    }
  }

  Offset pos(int e) {
    if (e < off) {
      final int y = e ~/ pw;
      final int x = e % pw;
      final double fa = f[y * pw + x];
      final double fb = f[y * pw + x + 1];
      final double t = (0.5 - fa) / (fb - fa);
      return Offset((x + t - 0.5) / S, (y - 0.5) / S);
    }
    final int ee = e - off;
    final int y = ee ~/ pw;
    final int x = ee % pw;
    final double fa = f[y * pw + x];
    final double fb = f[(y + 1) * pw + x];
    final double t = (0.5 - fa) / (fb - fa);
    return Offset((x - 0.5) / S, (y + t - 0.5) / S);
  }

  final List<List<Offset>> loops = [];
  final Set<int> visited = <int>{};
  for (final int start in next.keys.toList()) {
    if (visited.contains(start)) continue;
    final List<Offset> loop = [];
    int e = start;
    while (!visited.contains(e)) {
      final int? nx = next[e];
      if (nx == null) break;
      visited.add(e);
      loop.add(pos(e));
      e = nx;
    }
    if (loop.length >= 4) loops.add(loop);
  }
  return loops;
}

double _area(List<Offset> p) {
  double s = 0;
  for (int i = 0; i < p.length; i++) {
    final Offset a = p[i];
    final Offset b = p[(i + 1) % p.length];
    s += a.dx * b.dy - b.dx * a.dy;
  }
  return s.abs() / 2.0;
}

// ═════════════════════════════════════════════════════════════════════════════
// Corner detection + Bézier fitting
// ═════════════════════════════════════════════════════════════════════════════

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

Offset _unit(Offset v) {
  final double d = v.distance;
  return d > 1e-9 ? v / d : Offset.zero;
}

(List<int>, int) _findCorners(List<Offset> P, double degThresh, double arm) {
  final int n = P.length;
  double per = 0;
  for (int i = 0; i < n; i++) {
    per += (P[(i + 1) % n] - P[i]).distance;
  }
  int k = math.max(2, (arm / (per / n)).round());
  k = math.min(k, n ~/ 4);

  final List<double> ang = List<double>.filled(n, 0);
  final List<bool> cand = List<bool>.filled(n, false);
  for (int i = 0; i < n; i++) {
    final Offset v1 = P[i] - P[(i - k + n) % n];
    final Offset v2 = P[(i + k) % n] - P[i];
    final double a = v1.distance;
    final double b = v2.distance;
    if (a < 1e-9 || b < 1e-9) continue;
    final double c = math.max(-1.0, math.min(1.0, _dot(v1, v2) / (a * b)));
    ang[i] = math.acos(c) * 180 / math.pi;
    cand[i] = ang[i] >= degThresh;
  }

  final List<int> corners = [];
  if (!cand.contains(true)) return (corners, k);
  if (!cand.contains(false)) {
    int bi = 0;
    for (int i = 1; i < n; i++) {
      if (ang[i] > ang[bi]) bi = i;
    }
    return ([bi], k);
  }

  int start = 0;
  while (cand[start]) {
    start++;
  }
  int i = 0;
  while (i < n) {
    final int j = (start + i) % n;
    if (cand[j]) {
      double best = -1;
      int bi = j;
      while (i < n && cand[(start + i) % n]) {
        final int jj = (start + i) % n;
        if (ang[jj] > best) {
          best = ang[jj];
          bi = jj;
        }
        i++;
      }
      corners.add(bi);
    } else {
      i++;
    }
  }
  corners.sort();
  return (corners, k);
}

/// Light smoothing along the contour, frozen around corners.
List<Offset> _smoothClosed(
  List<Offset> pts,
  List<int> corners,
  int k,
  int passes,
) {
  final int n = pts.length;
  final List<bool> keep = List<bool>.filled(n, false);
  for (final int c in corners) {
    for (int j = -2 * k; j <= 2 * k; j++) {
      keep[(c + j + n * 4) % n] = true;
    }
  }
  List<Offset> cur = List.of(pts);
  for (int p = 0; p < passes; p++) {
    final List<Offset> nxt = List.of(cur);
    for (int i = 0; i < n; i++) {
      if (keep[i]) continue;
      nxt[i] = (cur[(i - 1 + n) % n] + cur[i] * 2.0 + cur[(i + 1) % n]) / 4.0;
    }
    cur = nxt;
  }
  return cur;
}

bool _isLine(List<Offset> d, double tol) {
  final Offset a = d.first;
  final Offset ab = d.last - a;
  final double len = ab.distance;
  if (len < 1e-9) return false;
  for (final Offset p in d) {
    final double dist =
        (ab.dx * (p.dy - a.dy) - ab.dy * (p.dx - a.dx)).abs() / len;
    if (dist > tol) return false;
  }
  return true;
}

(List<PathCommand>, int) _fitContour(
  List<Offset> raw,
  double err,
  double cornerDeg,
  double arm,
) {
  final int n = raw.length;
  final (List<int> found, int k) = _findCorners(raw, cornerDeg, arm);
  final List<Offset> P = _smoothClosed(raw, found, k, 3);

  // Anchors: real corners (sharp) or artificial split points (smooth tangent).
  final List<int> anchors = [];
  final List<bool> isCorner = [];
  if (found.isEmpty) {
    anchors.addAll([0, n ~/ 2]);
    isCorner.addAll([false, false]);
  } else if (found.length == 1) {
    anchors.addAll([found[0], (found[0] + n ~/ 2) % n]);
    isCorner.addAll([true, false]);
  } else {
    anchors.addAll(found);
    isCorner.addAll(List<bool>.filled(found.length, true));
  }

  final List<PathCommand> cmds = [
    PathCommand.moveTo(P[anchors.first].dx, P[anchors.first].dy),
  ];

  for (int ci = 0; ci < anchors.length; ci++) {
    final int ni = (ci + 1) % anchors.length;
    final int s = anchors[ci];
    final int e = anchors[ni];
    int len = (e - s) % n;
    if (len == 0) len = n;

    final List<Offset> d = [for (int j = 0; j <= len; j++) P[(s + j) % n]];
    final Offset end = d.last;

    if (d.length < 3 || _isLine(d, err)) {
      cmds.add(PathCommand.lineTo(end.dx, end.dy));
      continue;
    }

    final int kk = math.min(k, d.length - 1);
    final Offset t1 = isCorner[ci]
        ? _unit(d[kk] - d.first)
        : _unit(P[(s + k) % n] - P[(s - k + n) % n]);
    final Offset t2 = isCorner[ni]
        ? _unit(d[d.length - 1 - kk] - d.last)
        : _unit(P[(e - k + n) % n] - P[(e + k) % n]);

    final List<List<Offset>> curves = [];
    _fitCubic(d, t1, t2, err, curves);
    for (final List<Offset> c in curves) {
      if ((c[0] - c[1]).distance < 1e-4 && (c[2] - c[3]).distance < 1e-4) {
        cmds.add(PathCommand.lineTo(c[3].dx, c[3].dy));
      } else {
        cmds.add(
          PathCommand.cubicTo(
            c[1].dx,
            c[1].dy,
            c[2].dx,
            c[2].dy,
            c[3].dx,
            c[3].dy,
          ),
        );
      }
    }
  }
  cmds.add(PathCommand.close());
  return (cmds, anchors.length);
}

// ── Schneider cubic Bézier fitting ("An Algorithm for Automatically Fitting
//    Digitized Curves", Graphics Gems I) ────────────────────────────────────

Offset _bez(List<Offset> c, double t) {
  final double s = 1 - t;
  return c[0] * (s * s * s) +
      c[1] * (3 * s * s * t) +
      c[2] * (3 * s * t * t) +
      c[3] * (t * t * t);
}

List<double> _chord(List<Offset> d) {
  final List<double> u = List<double>.filled(d.length, 0);
  for (int i = 1; i < d.length; i++) {
    u[i] = u[i - 1] + (d[i] - d[i - 1]).distance;
  }
  final double total = u.last;
  for (int i = 0; i < u.length; i++) {
    u[i] = total > 0 ? u[i] / total : i / (u.length - 1);
  }
  return u;
}

List<Offset> _genBezier(List<Offset> d, List<double> u, Offset t1, Offset t2) {
  double c00 = 0, c01 = 0, c11 = 0, x0 = 0, x1 = 0;
  final Offset first = d.first;
  final Offset last = d.last;
  for (int i = 0; i < d.length; i++) {
    final double t = u[i];
    final double s = 1 - t;
    final double b0 = s * s * s;
    final double b1 = 3 * t * s * s;
    final double b2 = 3 * t * t * s;
    final double b3 = t * t * t;
    final Offset a1 = t1 * b1;
    final Offset a2 = t2 * b2;
    c00 += _dot(a1, a1);
    c01 += _dot(a1, a2);
    c11 += _dot(a2, a2);
    final Offset tmp = d[i] - (first * (b0 + b1) + last * (b2 + b3));
    x0 += _dot(a1, tmp);
    x1 += _dot(a2, tmp);
  }
  final double det = c00 * c11 - c01 * c01;
  final double seg = (first - last).distance;
  double al = 0, ar = 0;
  if (det.abs() > 1e-12) {
    al = (x0 * c11 - x1 * c01) / det;
    ar = (c00 * x1 - c01 * x0) / det;
  }
  final double eps = 1e-6 * seg;
  if (al < eps || ar < eps) {
    al = seg / 3.0;
    ar = seg / 3.0;
  }
  return [first, first + t1 * al, last + t2 * ar, last];
}

(double, int) _maxErr(List<Offset> d, List<Offset> c, List<double> u) {
  double m = 0;
  int s = d.length ~/ 2;
  for (int i = 1; i < d.length - 1; i++) {
    final double e = (_bez(c, u[i]) - d[i]).distance;
    if (e >= m) {
      m = e;
      s = i;
    }
  }
  return (m, s);
}

List<double> _reparam(List<Offset> d, List<double> u, List<Offset> c) {
  final List<Offset> d1 = [for (int j = 0; j < 3; j++) (c[j + 1] - c[j]) * 3.0];
  final List<Offset> d2 = [
    for (int j = 0; j < 2; j++) (d1[j + 1] - d1[j]) * 2.0,
  ];
  final List<double> out = List<double>.filled(d.length, 0);
  for (int i = 0; i < d.length; i++) {
    final double t = u[i];
    final double s = 1 - t;
    final Offset diff = _bez(c, t) - d[i];
    final Offset q1 = d1[0] * (s * s) + d1[1] * (2 * s * t) + d1[2] * (t * t);
    final Offset q2 = d2[0] * s + d2[1] * t;
    final double num = _dot(diff, q1);
    final double den = _dot(q1, q1) + _dot(diff, q2);
    final double nt = den.abs() < 1e-12 ? t : t - num / den;
    out[i] = math.max(0.0, math.min(1.0, nt));
  }
  return out;
}

void _fitCubic(
  List<Offset> d,
  Offset t1,
  Offset t2,
  double err,
  List<List<Offset>> out,
) {
  final int n = d.length;
  if (n <= 2 || _isLine(d, math.max(err * 1.5, 0.45))) {
    out.add([d.first, d.first, d.last, d.last]);
    return;
  }

  List<double> u = _chord(d);
  List<Offset> c = _genBezier(d, u, t1, t2);
  var (double m, int s) = _maxErr(d, c, u);
  if (m < err) {
    out.add(c);
    return;
  }
  if (m < err * 2) {
    for (int it = 0; it < 4; it++) {
      u = _reparam(d, u, c);
      c = _genBezier(d, u, t1, t2);
      (m, s) = _maxErr(d, c, u);
      if (m < err) {
        out.add(c);
        return;
      }
    }
  }

  // Split at the worst point; tangent measured a few samples wide so contour
  // noise doesn't turn into a kink.
  final int a = math.max(0, s - 3);
  final int b = math.min(n - 1, s + 3);
  final Offset tc = _unit(d[a] - d[b]);
  _fitCubic(d.sublist(0, s + 1), t1, tc, err, out);
  _fitCubic(d.sublist(s), -tc, t2, err, out);
}

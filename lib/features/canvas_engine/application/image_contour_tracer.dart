import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Raster-to-vector tracer that converts a [ui.Image] into a single-contour
/// [Path] suitable for Flutter [CustomPainter] and Dart code generation.
///
/// ## Masking strategy — "Remove Background" (BFS edge flood fill)
///
/// Mimics how tools like remove.bg, Figma, and iOS Photos isolate subjects:
///
/// 1. **Threshold pass** — any pixel whose RGB distance from the border-averaged
///    background color is below `tolerance` is marked as a *candidate background*
///    pixel.
/// 2. **BFS flood fill** — starting from every border pixel, a breadth-first
///    walk propagates through candidate-background pixels. Only pixels
///    *reachable from the image edge* through a chain of similar-colored pixels
///    are classified as background. Interior pixels with the same color as the
///    background are **not** removed — they're inside the subject.
/// 3. The resulting binary foreground mask feeds the Marching Squares contour
///    walk and RDP simplification.
///
/// ### Why this is better than simple luminance/distance thresholding
/// A logo like ◆ on a white background has white-ish pixels near its edges.
/// A distance-only threshold would remove those edge pixels and also any
/// white fill inside the shape. The BFS approach only removes the *connected*
/// outer white — interior whites are preserved.
/// Represents an independently extracted color layer from a multi-color graphic or logo.
class TracedColorLayer {
  final Path path;
  final Color color;
  final int contourCount;
  final int vertexCount;

  const TracedColorLayer({
    required this.path,
    required this.color,
    required this.contourCount,
    required this.vertexCount,
  });
}

/// Container for the extracted vector shape and its visual metadata.
class TracedVectorResult {
  final Path path;
  final Color dominantColor;
  final Size sourceSize;
  final int contourCount;
  final int vertexCount;
  final List<TracedColorLayer> layers;

  const TracedVectorResult({
    required this.path,
    required this.dominantColor,
    required this.sourceSize,
    required this.contourCount,
    required this.vertexCount,
    this.layers = const [],
  });
}

class ImageContourTracer {
  const ImageContourTracer._();

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Traces [image] into a [TracedVectorResult] containing the closed [Path],
  /// the extracted dominant foreground color, and geometric complexity stats.
  static Future<TracedVectorResult> traceVector(
    ui.Image image, {
    double tolerance = 0.30,
    double simplificationTolerance = 1.0,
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
    if (byteData == null) {
      return TracedVectorResult(
        path: Path(),
        dominantColor: const Color(0xFFEA3338),
        sourceSize: Size(
          workImage.width.toDouble(),
          workImage.height.toDouble(),
        ),
        contourCount: 0,
        vertexCount: 0,
      );
    }

    final int w = workImage.width;
    final int h = workImage.height;
    final Uint8List px = byteData.buffer.asUint8List();

    final List<bool> mask = _buildMask(
      px,
      w,
      h,
      tolerance,
      invert,
      hollowInteriorHoles: hollowInteriorHoles,
    );
    final Color dominantColor = _extractDominantColor(px, mask, w * h);
    final List<List<Offset>> contours = _marchingSquaresContours(mask, w, h);
    if (contours.isEmpty) {
      return TracedVectorResult(
        path: Path(),
        dominantColor: dominantColor,
        sourceSize: Size(w.toDouble(), h.toDouble()),
        contourCount: 0,
        vertexCount: 0,
      );
    }

    final Path path = Path()..fillType = PathFillType.evenOdd;
    int validContours = 0;
    int totalVertices = 0;

    for (final List<Offset> contour in contours) {
      final List<Offset> simplified = _simplifyRdp(
        contour,
        simplificationTolerance,
      );
      if (simplified.length < 3) continue;

      _appendSmoothContour(path, simplified);
      validContours++;
      totalVertices += simplified.length;
    }

    final List<Color> clusters = _detectColorClusters(px, mask, w * h);
    final List<TracedColorLayer> layers = [];

    if (clusters.length > 1) {
      for (final Color clusterColor in clusters) {
        final int targetR = (clusterColor.toARGB32() >> 16) & 0xFF;
        final int targetG = (clusterColor.toARGB32() >> 8) & 0xFF;
        final int targetB = clusterColor.toARGB32() & 0xFF;

        final List<bool> clusterMask = List<bool>.generate(w * h, (i) {
          if (!mask[i]) return false;
          final int o = i * 4;
          final double dr = (px[o] - targetR).toDouble();
          final double dg = (px[o + 1] - targetG).toDouble();
          final double db = (px[o + 2] - targetB).toDouble();
          return math.sqrt(dr * dr + dg * dg + db * db) <= 85.0;
        });

        final List<List<Offset>> clusterContours = _marchingSquaresContours(
          clusterMask,
          w,
          h,
        );
        if (clusterContours.isEmpty) continue;

        final Path layerPath = Path()..fillType = PathFillType.evenOdd;
        int layerContours = 0;
        int layerVertices = 0;

        for (final List<Offset> contour in clusterContours) {
          final List<Offset> simplified = _simplifyRdp(
            contour,
            simplificationTolerance,
          );
          if (simplified.length < 3) continue;

          _appendSmoothContour(layerPath, simplified);
          layerContours++;
          layerVertices += simplified.length;
        }

        if (layerContours > 0) {
          layers.add(TracedColorLayer(
            path: layerPath,
            color: clusterColor,
            contourCount: layerContours,
            vertexCount: layerVertices,
          ));
        }
      }
    }

    return TracedVectorResult(
      path: validContours > 0 ? path : Path(),
      dominantColor: dominantColor,
      sourceSize: Size(w.toDouble(), h.toDouble()),
      contourCount: validContours,
      vertexCount: totalVertices,
      layers: layers,
    );
  }

  /// Traces [image] into a closed [Path]. Backwards-compatible convenience wrapper.
  static Future<Path> traceImageToPath(
    ui.Image image, {
    double tolerance = 0.30,
    double simplificationTolerance = 1.0,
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

  /// Returns a [ui.Image] with the background made transparent, mimicking
  /// the output of remove.bg. Useful for showing a "removed background"
  /// preview before the path is traced.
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
    final List<bool> mask = _buildMask(
      px,
      w,
      h,
      tolerance,
      invert,
      hollowInteriorHoles: hollowInteriorHoles,
    );

    // Build a new RGBA buffer with background pixels set to fully transparent
    final Uint8List out = Uint8List(w * h * 4);
    for (int i = 0; i < w * h; i++) {
      if (mask[i]) {
        // Foreground — copy original pixel
        out[i * 4] = px[i * 4];
        out[i * 4 + 1] = px[i * 4 + 1];
        out[i * 4 + 2] = px[i * 4 + 2];
        out[i * 4 + 3] = px[i * 4 + 3];
      }
      // Background — stays 0x00000000 (transparent)
    }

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

  // ── Crop helper ───────────────────────────────────────────────────────────

  /// Crops [image] to [cropRect] (normalised 0…1 coordinates).
  static Future<ui.Image> _cropImage(ui.Image image, Rect cropRect) async {
    final int w = image.width;
    final int h = image.height;

    final int x0 = (cropRect.left * w).round().clamp(0, w);
    final int y0 = (cropRect.top * h).round().clamp(0, h);
    final int x1 = (cropRect.right * w).round().clamp(0, w);
    final int y1 = (cropRect.bottom * h).round().clamp(0, h);

    final int cw = (x1 - x0).clamp(1, w);
    final int ch = (y1 - y0).clamp(1, h);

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

  // ── Mask builder — BFS edge flood fill ───────────────────────────────────

  static List<bool> _buildMask(
    Uint8List px,
    int w,
    int h,
    double tolerance,
    bool invert, {
    bool hollowInteriorHoles = true,
  }) {
    final int total = w * h;

    // Fast path: image has meaningful transparency → use alpha directly
    if (_hasAlpha(px, total)) {
      return List<bool>.generate(total, (i) {
        final bool opaque = px[i * 4 + 3] > 128;
        return invert ? !opaque : opaque;
      });
    }

    // ── Pass 1: threshold mask ────────────────────────────────────────────
    // Any pixel whose RGB distance from the border average is < cutoff is a
    // *candidate* background pixel.
    final _RGB bg = _sampleBorderBackground(px, w, h);
    final double cutoff = tolerance * 441.67; // max Euclidean RGB distance

    final List<bool> candidateBg = List<bool>.generate(total, (i) {
      final int o = i * 4;
      if (px[o + 3] < 32) return true; // transparent → treat as background
      final double dr = (px[o] - bg.r).toDouble();
      final double dg = (px[o + 1] - bg.g).toDouble();
      final double db = (px[o + 2] - bg.b).toDouble();
      return math.sqrt(dr * dr + dg * dg + db * db) <= cutoff;
    });

    if (hollowInteriorHoles) {
      // Direct color keying: any pixel matching the background color is treated as
      // background. Interior holes (such as counters inside 'A', 'D', 'O', 'P') are
      // hollowed out instead of trapped by edge flood-fill.
      return List<bool>.generate(total, (i) {
        final bool fg = !candidateBg[i];
        return invert ? !fg : fg;
      });
    }

    // ── Pass 2: BFS flood fill from all 4 edges ──────────────────────────
    // Only candidate-background pixels reachable from the image border are
    // actually classified as background. Interior holes are preserved.
    final List<bool> reachedFromEdge = List<bool>.filled(total, false);
    final Queue<int> queue = Queue<int>();

    void seed(int idx) {
      if (candidateBg[idx] && !reachedFromEdge[idx]) {
        reachedFromEdge[idx] = true;
        queue.add(idx);
      }
    }

    // Seed all 4 edges
    for (int x = 0; x < w; x++) {
      seed(x); // top row
      seed((h - 1) * w + x); // bottom row
    }
    for (int y = 1; y < h - 1; y++) {
      seed(y * w); // left column
      seed(y * w + w - 1); // right column
    }

    // 4-connected BFS
    while (queue.isNotEmpty) {
      final int i = queue.removeFirst();
      final int x = i % w;
      final int y = i ~/ w;
      for (final (int, int) d in [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
        final int nx = x + d.$1;
        final int ny = y + d.$2;
        if (nx >= 0 && nx < w && ny >= 0 && ny < h) {
          final int ni = ny * w + nx;
          if (candidateBg[ni] && !reachedFromEdge[ni]) {
            reachedFromEdge[ni] = true;
            queue.add(ni);
          }
        }
      }
    }

    // Foreground = not reachable from the edge as background
    return List<bool>.generate(total, (i) {
      final bool fg = !reachedFromEdge[i];
      return invert ? !fg : fg;
    });
  }

  static bool _hasAlpha(Uint8List px, int total) {
    int semiCount = 0;
    final int step = math.max(1, total ~/ 1000);
    for (int i = 0; i < total; i += step) {
      if (px[i * 4 + 3] < 250) {
        semiCount++;
      }
    }
    return semiCount > (total / step * 0.05);
  }

  /// Extracts the dominant foreground color from the masked pixels.
  static Color _extractDominantColor(Uint8List px, List<bool> mask, int total) {
    int rSum = 0, gSum = 0, bSum = 0, count = 0;
    final int step = math.max(1, total ~/ 5000);

    for (int i = 0; i < total; i += step) {
      if (mask[i]) {
        final int o = i * 4;
        final int a = px[o + 3];
        if (a > 64) {
          rSum += px[o];
          gSum += px[o + 1];
          bSum += px[o + 2];
          count++;
        }
      }
    }

    if (count == 0) return const Color(0xFFEA3338);
    return Color.fromARGB(255, rSum ~/ count, gSum ~/ count, bSum ~/ count);
  }

  /// Groups foreground pixels into distinct chromatic clusters (e.g. White text vs Red logo).
  static List<Color> _detectColorClusters(
    Uint8List px,
    List<bool> mask,
    int total,
  ) {
    final List<({int r, int g, int b, int count})> clusters = [];
    final int step = math.max(1, total ~/ 4000);

    for (int i = 0; i < total; i += step) {
      if (!mask[i]) continue;
      final int o = i * 4;
      if (px[o + 3] < 64) continue;
      final int r = px[o];
      final int g = px[o + 1];
      final int b = px[o + 2];

      int bestIdx = -1;
      double bestDist = 65.0; // Color cluster merge radius
      for (int c = 0; c < clusters.length; c++) {
        final cl = clusters[c];
        final double dr = (r - cl.r / cl.count).toDouble();
        final double dg = (g - cl.g / cl.count).toDouble();
        final double db = (b - cl.b / cl.count).toDouble();
        final double dist = math.sqrt(dr * dr + dg * dg + db * db);
        if (dist < bestDist) {
          bestDist = dist;
          bestIdx = c;
        }
      }

      if (bestIdx >= 0) {
        final cl = clusters[bestIdx];
        clusters[bestIdx] = (
          r: cl.r + r,
          g: cl.g + g,
          b: cl.b + b,
          count: cl.count + 1,
        );
      } else if (clusters.length < 5) {
        clusters.add((r: r, g: g, b: b, count: 1));
      }
    }

    int totalSamples = 0;
    for (final cl in clusters) {
      totalSamples += cl.count;
    }
    if (totalSamples == 0) return const [];

    // Filter clusters that represent at least 7% of foreground pixels
    final List<Color> result = [];
    for (final cl in clusters) {
      if (cl.count / totalSamples >= 0.07) {
        result.add(Color.fromARGB(
          255,
          cl.r ~/ cl.count,
          cl.g ~/ cl.count,
          cl.b ~/ cl.count,
        ));
      }
    }
    return result;
  }

  /// Averages the RGB of the outermost 2-pixel border to estimate background.
  static _RGB _sampleBorderBackground(Uint8List px, int w, int h) {
    int r = 0, g = 0, b = 0, n = 0;

    void add(int x, int y) {
      final int o = (y * w + x) * 4;
      r += px[o];
      g += px[o + 1];
      b += px[o + 2];
      n++;
    }

    final int bw = math.min(2, math.min(w, h) ~/ 4).clamp(1, 2);
    for (int i = 0; i < bw; i++) {
      for (int x = 0; x < w; x++) {
        add(x, i);
      }
      for (int x = 0; x < w; x++) {
        add(x, h - 1 - i);
      }
    }
    for (int y = bw; y < h - bw; y++) {
      for (int i = 0; i < bw; i++) {
        add(i, y);
        add(w - 1 - i, y);
      }
    }

    if (n == 0) return const _RGB(0, 0, 0);
    return _RGB(r ~/ n, g ~/ n, b ~/ n);
  }

  // ── Marching Squares contour tracer ─────────────────────────────────────

  static bool _px(List<bool> mask, int w, int h, int x, int y) {
    if (x < 0 || x >= w || y < 0 || y >= h) return false;
    return mask[y * w + x];
  }

  static List<List<Offset>> _marchingSquaresContours(
    List<bool> mask,
    int w,
    int h,
  ) {
    final List<List<Offset>> contours = [];
    final Set<int> visitedEdges = <int>{};
    final int maxStepsPerContour = (w + 1) * (h + 1) * 2;

    for (int cy = 0; cy < h; cy++) {
      for (int cx = 0; cx < w; cx++) {
        final int idx = _cellIndex(mask, w, h, cx, cy);
        if (idx <= 0 || idx >= 15) continue;

        final (Offset _, int initialDir) = _marchStep(
          idx,
          cx.toDouble(),
          cy.toDouble(),
          -1,
        );
        if (initialDir == -1) continue;

        final int startEdgeKey = (cy * w + cx) * 4 + initialDir;
        if (visitedEdges.contains(startEdgeKey)) continue;

        final List<Offset> contour = [];
        int curX = cx;
        int curY = cy;
        int prevDir = -1;

        for (int step = 0; step < maxStepsPerContour; step++) {
          final int cellIdx = _cellIndex(mask, w, h, curX, curY);
          final (Offset pt, int dir) = _marchStep(
            cellIdx,
            curX.toDouble(),
            curY.toDouble(),
            prevDir,
          );

          if (dir == -1) break;

          final int edgeKey = (curY * w + curX) * 4 + dir;
          if (visitedEdges.contains(edgeKey)) {
            break;
          }
          visitedEdges.add(edgeKey);

          contour.add(pt);
          prevDir = dir;

          switch (dir) {
            case 0:
              curY--;
              break;
            case 1:
              curX++;
              break;
            case 2:
              curY++;
              break;
            case 3:
              curX--;
              break;
          }

          if (curX == cx && curY == cy && contour.length > 2) break;
          if (curX < 0 || curX >= w || curY < 0 || curY >= h) break;
        }

        if (contour.length >= 4) {
          contours.add(contour);
        }
      }
    }

    return contours;
  }

  static int _cellIndex(List<bool> mask, int w, int h, int cx, int cy) {
    final bool tl = _px(mask, w, h, cx, cy);
    final bool tr = _px(mask, w, h, cx + 1, cy);
    final bool bl = _px(mask, w, h, cx, cy + 1);
    final bool br = _px(mask, w, h, cx + 1, cy + 1);
    return (tl ? 8 : 0) | (tr ? 4 : 0) | (br ? 2 : 0) | (bl ? 1 : 0);
  }

  static (Offset, int) _marchStep(int idx, double x, double y, int prev) {
    final Offset n = Offset(x + 0.5, y);
    final Offset s = Offset(x + 0.5, y + 1);
    final Offset w = Offset(x, y + 0.5);
    final Offset e = Offset(x + 1, y + 0.5);

    switch (idx) {
      case 1:
        return (w, 3);
      case 2:
        return (s, 2);
      case 3:
        return (w, 3);
      case 4:
        return (e, 1);
      case 5:
        return prev == 0
            ? (e, 1)
            : (prev == 1 ? (n, 0) : (prev == 2 ? (w, 3) : (s, 2)));
      case 6:
        return (s, 2);
      case 7:
        return (w, 3);
      case 8:
        return (n, 0);
      case 9:
        return (n, 0);
      case 10:
        return prev == 0
            ? (w, 3)
            : (prev == 1 ? (s, 2) : (prev == 2 ? (e, 1) : (n, 0)));
      case 11:
        return (n, 0);
      case 12:
        return (e, 1);
      case 13:
        return (e, 1);
      case 14:
        return (s, 2);
      default:
        return (Offset(x, y), -1);
    }
  }

  // ── Corner-Aware Curve Smoothing ─────────────────────────────────────────

  /// Appends a closed contour to [path] using corner-aware cubic curve smoothing.
  ///
  /// Sharp geometric corners (turning angle > 45°, e.g. letter corners, polygon vertices,
  /// rectangular stems) are preserved as crisp straight lines (`lineTo`). Gentle curves
  /// (turning angle <= 45°, e.g. letter arcs in 'S', 'D', 'O') are interpolated with
  /// C1-continuous Catmull-Rom cubic Béziers (`cubicTo`).
  static void _appendSmoothContour(Path path, List<Offset> rawPts) {
    if (rawPts.length < 3) return;

    // 1. Remove consecutive near-duplicate points (< 0.5px apart)
    final List<Offset> pts = [];
    for (final pt in rawPts) {
      if (pts.isEmpty || (pt - pts.last).distance > 0.5) {
        pts.add(pt);
      }
    }
    // Remove closing duplicate if present
    if (pts.length > 1 && (pts.last - pts.first).distance < 0.5) {
      pts.removeLast();
    }
    final int n = pts.length;
    if (n < 3) return;

    // 2. Classify each vertex as sharp or smooth
    final List<bool> isSharp = List<bool>.filled(n, false);
    for (int i = 0; i < n; i++) {
      final Offset prev = pts[(i - 1 + n) % n];
      final Offset curr = pts[i];
      final Offset next = pts[(i + 1) % n];

      final Offset u = curr - prev;
      final Offset v = next - curr;
      final double du = u.distance;
      final double dv = v.distance;

      if (du < 0.001 || dv < 0.001) {
        isSharp[i] = true;
        continue;
      }

      final double dot = u.dx * v.dx + u.dy * v.dy;
      final double cosTheta = dot / (du * dv);

      // Turning angle > ~45 degrees or long edge with angle > ~35 degrees
      if (cosTheta < 0.707 || ((du > 10 || dv > 10) && cosTheta < 0.82)) {
        isSharp[i] = true;
      }
    }

    // 3. Draw contour
    path.moveTo(pts[0].dx, pts[0].dy);

    for (int i = 0; i < n; i++) {
      final int nextIdx = (i + 1) % n;
      final Offset p0 = pts[(i - 1 + n) % n];
      final Offset p1 = pts[i];
      final Offset p2 = pts[nextIdx];
      final Offset p3 = pts[(i + 2) % n];

      final bool sharp1 = isSharp[i];
      final bool sharp2 = isSharp[nextIdx];

      if (sharp1 && sharp2) {
        // Both endpoints are sharp corners: draw crisp straight line
        // Typographic stem regularization: snap near-orthogonal edges to exact axes
        // to eliminate discrete pixel-grid staircase jitter on letter stems and crossbars.
        final double dx = (p2.dx - p1.dx).abs();
        final double dy = (p2.dy - p1.dy).abs();
        Offset target = p2;
        if (dx <= 1.2 && dy >= 2.5) {
          target = Offset(p1.dx, p2.dy);
        } else if (dy <= 1.2 && dx >= 2.5) {
          target = Offset(p2.dx, p1.dy);
        }
        path.lineTo(target.dx, target.dy);
      } else {
        // At least one endpoint is smooth: fit cubic Bézier
        final Offset t1 = sharp1 ? (p2 - p1) : (p2 - p0) * 0.5;
        final Offset t2 = sharp2 ? (p2 - p1) : (p3 - p1) * 0.5;

        final double segDist = (p2 - p1).distance;
        final double d02 = (p2 - p0).distance;
        final double d13 = (p3 - p1).distance;
        final double scale1 = math.min(
          1.0,
          d02 > 0.001 ? segDist / d02 * 1.5 : 1.0,
        );
        final double scale2 = math.min(
          1.0,
          d13 > 0.001 ? segDist / d13 * 1.5 : 1.0,
        );

        final Offset c1 = p1 + t1 * (scale1 / 3.0);
        final Offset c2 = p2 - t2 * (scale2 / 3.0);

        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
      }
    }

    path.close();
  }

  // ── Ramer-Douglas-Peucker ────────────────────────────────────────────────

  static List<Offset> _simplifyRdp(List<Offset> pts, double epsilon) {
    if (pts.length < 3 || epsilon <= 0) return pts;

    double maxDist = 0;
    int idx = 0;
    final Offset first = pts.first;
    final Offset last = pts.last;

    for (int i = 1; i < pts.length - 1; i++) {
      final double d = _perpDist(pts[i], first, last);
      if (d > maxDist) {
        maxDist = d;
        idx = i;
      }
    }

    if (maxDist > epsilon) {
      final List<Offset> left = _simplifyRdp(pts.sublist(0, idx + 1), epsilon);
      final List<Offset> right = _simplifyRdp(pts.sublist(idx), epsilon);
      return [...left.sublist(0, left.length - 1), ...right];
    }
    return [first, last];
  }

  static double _perpDist(Offset p, Offset a, Offset b) {
    final double dx = b.dx - a.dx;
    final double dy = b.dy - a.dy;
    final double lenSq = dx * dx + dy * dy;
    if (lenSq == 0) return (p - a).distance;
    final double num = ((p.dx - a.dx) * dy - (p.dy - a.dy) * dx).abs();
    return num / math.sqrt(lenSq);
  }
}

// ── Value type ───────────────────────────────────────────────────────────────

class _RGB {
  final int r, g, b;
  const _RGB(this.r, this.g, this.b);
}

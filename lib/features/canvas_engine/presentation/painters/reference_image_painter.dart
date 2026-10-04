import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/reference_image.dart';

/// Renders a semi-transparent reference bitmap underlay directly on the canvas
/// for manual tracing or visual verification.
class ReferenceImagePainter extends CustomPainter {
  final ReferenceImage? referenceImage;
  final CanvasViewport viewport;

  const ReferenceImagePainter({
    required this.referenceImage,
    required this.viewport,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (referenceImage == null || !referenceImage!.isVisible) return;

    final ref = referenceImage!;
    canvas.save();
    canvas.translate(viewport.position.dx, viewport.position.dy);
    canvas.scale(viewport.zoomScale);

    final Paint paint = Paint()
      ..color = Colors.white.withValues(alpha: ref.opacity)
      ..filterQuality = FilterQuality.medium;

    final Rect src = Rect.fromLTWH(
      0,
      0,
      ref.image.width.toDouble(),
      ref.image.height.toDouble(),
    );

    final Rect dst = Rect.fromLTWH(
      ref.position.dx,
      ref.position.dy,
      ref.size.width,
      ref.size.height,
    );

    canvas.drawImageRect(ref.image, src, dst, paint);

    // Subtle outline around reference image
    final Paint borderPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 / viewport.zoomScale;
    canvas.drawRect(dst, borderPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(ReferenceImagePainter oldDelegate) {
    return oldDelegate.referenceImage != referenceImage ||
        oldDelegate.viewport != viewport;
  }
}

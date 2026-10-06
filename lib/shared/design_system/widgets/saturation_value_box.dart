import 'package:flutter/material.dart';

/// Interactive 2D canvas rendering a Saturation-Value color spectrum for a given Hue.
///
/// X-axis: Saturation (0.0 to 1.0)
/// Y-axis: Value / Brightness (1.0 at top down to 0.0 at bottom)
class SaturationValueBox extends StatelessWidget {
  final double hue;
  final double saturation;
  final double value;
  final void Function(double saturation, double value) onChanged;

  const SaturationValueBox({
    super.key,
    required this.hue,
    required this.saturation,
    required this.value,
    required this.onChanged,
  });

  void _handleGesture(Offset localPos, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final double s = (localPos.dx / size.width).clamp(0.0, 1.0);
    final double v = (1.0 - (localPos.dy / size.height)).clamp(0.0, 1.0);
    onChanged(s, v);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final Size size = Size(constraints.maxWidth, constraints.maxHeight);
        final double thumbX = (saturation * size.width).clamp(0.0, size.width);
        final double thumbY = ((1.0 - value) * size.height).clamp(
          0.0,
          size.height,
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (details) => _handleGesture(details.localPosition, size),
          onPanUpdate: (details) => _handleGesture(details.localPosition, size),
          child: CustomPaint(
            size: size,
            painter: _SaturationValuePainter(
              hue: hue,
              thumbX: thumbX,
              thumbY: thumbY,
            ),
          ),
        );
      },
    );
  }
}

class _SaturationValuePainter extends CustomPainter {
  final double hue;
  final double thumbX;
  final double thumbY;

  const _SaturationValuePainter({
    required this.hue,
    required this.thumbX,
    required this.thumbY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Horizontal White -> Pure Hue gradient
    final pureHueColor = HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor();
    final horizontalPaint = Paint()
      ..shader = LinearGradient(
        colors: [const Color(0xFFFFFFFF), pureHueColor],
      ).createShader(rect);
    canvas.drawRect(rect, horizontalPaint);

    // 2. Vertical Transparent -> Pure Black gradient
    final verticalPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Color(0xFF000000)],
      ).createShader(rect);
    canvas.drawRect(rect, verticalPaint);

    // 3. Circular Thumb Indicator with high-contrast dual ring
    final Offset thumbCenter = Offset(thumbX, thumbY);
    // Outer shadow ring
    canvas.drawCircle(
      thumbCenter,
      7.0,
      Paint()
        ..color = const Color(0x66000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );
    // Crisp white ring
    canvas.drawCircle(
      thumbCenter,
      6.0,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _SaturationValuePainter oldDelegate) =>
      oldDelegate.hue != hue ||
      oldDelegate.thumbX != thumbX ||
      oldDelegate.thumbY != thumbY;
}

import 'package:flutter/material.dart';

/// Vertical slider with custom gradient background and horizontal thumb indicator.
class VerticalColorSlider extends StatelessWidget {
  final double value; // 0.0 to 1.0
  final ValueChanged<double> onChanged;
  final Gradient gradient;
  final Widget? background;
  final double width;
  final double borderRadius;

  const VerticalColorSlider({
    super.key,
    required this.value,
    required this.onChanged,
    required this.gradient,
    this.background,
    this.width = 18.0,
    this.borderRadius = 6.0,
  });

  void _handleGesture(Offset localPos, Size size) {
    if (size.height <= 0) return;
    final double v = (localPos.dy / size.height).clamp(0.0, 1.0);
    onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double height = constraints.maxHeight;
        final double thumbY = (value * height).clamp(0.0, height);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (details) =>
              _handleGesture(details.localPosition, Size(width, height)),
          onPanUpdate: (details) =>
              _handleGesture(details.localPosition, Size(width, height)),
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: const Color(0x33808080),
                width: 1.0,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(borderRadius - 1),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ?background,
                  Container(
                    decoration: BoxDecoration(gradient: gradient),
                  ),
                  CustomPaint(
                    painter: _VerticalSliderThumbPainter(thumbY: thumbY),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VerticalSliderThumbPainter extends CustomPainter {
  final double thumbY;

  const _VerticalSliderThumbPainter({required this.thumbY});

  @override
  void paint(Canvas canvas, Size size) {
    const double thumbHeight = 4.0;
    final double top = (thumbY - (thumbHeight / 2)).clamp(
      0.0,
      size.height - thumbHeight,
    );
    final rect = Rect.fromLTWH(0.5, top, size.width - 1.0, thumbHeight);

    // Dark outer shadow border
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.inflate(0.5),
        const Radius.circular(2.0),
      ),
      Paint()
        ..color = const Color(0x99000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Crisp white thumb indicator
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _VerticalSliderThumbPainter oldDelegate) =>
      oldDelegate.thumbY != thumbY;
}

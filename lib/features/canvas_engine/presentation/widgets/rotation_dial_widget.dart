import 'dart:math' as math;
import 'package:flutter/material.dart';

/// An interactive, minimalist circular angle dial (compass / radial segment wheel)
/// that displays a swept sector and draggable needle for intuitive,
/// arbitrary-angle rotations (including diagonal 45°, 135°, arbitrary degrees).
class RotationDialWidget extends StatefulWidget {
  final double currentAngleDegrees;
  final ValueChanged<double> onAngleChanged;
  final VoidCallback? onAngleChangeStart;
  final ValueChanged<double>? onAngleChangeEnd;
  final double size;
  final Color accentColor;

  const RotationDialWidget({
    super.key,
    this.currentAngleDegrees = 0.0,
    required this.onAngleChanged,
    this.onAngleChangeStart,
    this.onAngleChangeEnd,
    this.size = 112.0,
    this.accentColor = const Color(0xFFB9FF66),
  });

  @override
  State<RotationDialWidget> createState() => _RotationDialWidgetState();
}

class _RotationDialWidgetState extends State<RotationDialWidget> {
  late double _angleDegrees;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _angleDegrees = _normalizeDegrees(widget.currentAngleDegrees);
  }

  @override
  void didUpdateWidget(RotationDialWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging &&
        oldWidget.currentAngleDegrees != widget.currentAngleDegrees) {
      _angleDegrees = _normalizeDegrees(widget.currentAngleDegrees);
    }
  }

  double _normalizeDegrees(double deg) {
    double norm = deg % 360.0;
    if (norm < 0) norm += 360.0;
    return norm;
  }

  void _handlePanStart(DragStartDetails details, Offset center) {
    _isDragging = true;
    widget.onAngleChangeStart?.call();
    _updateAngleFromOffset(details.localPosition, center);
  }

  void _handlePanUpdate(DragUpdateDetails details, Offset center) {
    _updateAngleFromOffset(details.localPosition, center);
  }

  void _handlePanEnd(DragEndDetails details) {
    _isDragging = false;
    widget.onAngleChangeEnd?.call(_angleDegrees);
  }

  void _handleTapUp(TapUpDetails details, Offset center) {
    final Offset delta = details.localPosition - center;
    final double radius = widget.size / 2.0 - 6.0;
    final double hubRadius = radius * 0.42;

    // Tapping the center hub resets to 0°
    if (delta.distance <= hubRadius) {
      _setDirectAngle(0.0);
    } else {
      _updateAngleFromOffset(details.localPosition, center);
      widget.onAngleChangeStart?.call();
      widget.onAngleChangeEnd?.call(_angleDegrees);
    }
  }

  void _updateAngleFromOffset(Offset localPos, Offset center) {
    final Offset delta = localPos - center;
    if (delta.distance < 4.0) return; // Deadzone near the exact center

    // Standard Cartesian angle: 0° is to the right (East), 90° is down (South in canvas coordinates)
    double radians = math.atan2(delta.dy, delta.dx);
    double degrees = radians * 180.0 / math.pi;
    degrees = _normalizeDegrees(degrees);

    // Magnetic snapping to key diagonal and cardinal angles (every 45 degrees)
    const double snapThreshold = 4.0;
    for (int step = 0; step < 360; step += 45) {
      if ((degrees - step).abs() <= snapThreshold ||
          (degrees - (step + 360)).abs() <= snapThreshold) {
        degrees = step.toDouble();
        break;
      }
    }

    setState(() {
      _angleDegrees = degrees;
    });
    widget.onAngleChanged(_angleDegrees);
  }

  void _setDirectAngle(double target) {
    final newAngle = _normalizeDegrees(target);
    setState(() {
      _angleDegrees = newAngle;
    });
    widget.onAngleChangeStart?.call();
    widget.onAngleChanged(newAngle);
    widget.onAngleChangeEnd?.call(newAngle);
  }

  @override
  Widget build(BuildContext context) {
    final Offset center = Offset(widget.size / 2.0, widget.size / 2.0);

    return Tooltip(
      message: 'Drag wheel to rotate • Tap center to reset 0°',
      waitDuration: const Duration(milliseconds: 700),
      child: GestureDetector(
        onPanStart: (d) => _handlePanStart(d, center),
        onPanUpdate: (d) => _handlePanUpdate(d, center),
        onPanEnd: _handlePanEnd,
        onTapUp: (d) => _handleTapUp(d, center),
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: CustomPaint(
            size: Size(widget.size, widget.size),
            painter: _DialPainter(
              angleDegrees: _angleDegrees,
              accentColor: widget.accentColor,
              isDragging: _isDragging,
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  final double angleDegrees;
  final Color accentColor;
  final bool isDragging;

  const _DialPainter({
    required this.angleDegrees,
    required this.accentColor,
    required this.isDragging,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2.0, size.height / 2.0);
    final double radius = size.width / 2.0 - 6.0;
    final double currentRad = angleDegrees * math.pi / 180.0;

    // 1. Dial Background Plate
    final Paint bgPaint = Paint()
      ..color = const Color(0xFF14161D)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    final Paint borderPaint = Paint()
      ..color = const Color(0xFF242733)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius, borderPaint);

    // 2. Swept Radial Segment (Pie Slice / Wedge)
    if (angleDegrees > 1.0) {
      final Paint segmentPaint = Paint()
        ..color = accentColor.withValues(alpha: isDragging ? 0.32 : 0.20)
        ..style = PaintingStyle.fill;

      final Path segmentPath = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: radius),
          0.0,
          currentRad,
          false,
        )
        ..close();
      canvas.drawPath(segmentPath, segmentPaint);

      final Paint arcBorderPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        0.0,
        currentRad,
        false,
        arcBorderPaint,
      );
    }

    // 3. Radial Tick Marks (every 15° minor, 45° major)
    for (int deg = 0; deg < 360; deg += 15) {
      final double rad = deg * math.pi / 180.0;
      final bool isMajor = deg % 45 == 0;
      final double tickLength = isMajor ? 6.0 : 3.0;

      final Offset outer = Offset(
        center.dx + (radius - 2.0) * math.cos(rad),
        center.dy + (radius - 2.0) * math.sin(rad),
      );
      final Offset inner = Offset(
        center.dx + (radius - 2.0 - tickLength) * math.cos(rad),
        center.dy + (radius - 2.0 - tickLength) * math.sin(rad),
      );

      final Paint tickPaint = Paint()
        ..color = isMajor
            ? (deg == 0 ? accentColor : Colors.white70)
            : Colors.white24
        ..strokeWidth = isMajor ? 1.5 : 1.0;

      canvas.drawLine(inner, outer, tickPaint);
    }

    // 4. Indicator Needle Line
    final Offset knobCenter = Offset(
      center.dx + radius * math.cos(currentRad),
      center.dy + radius * math.sin(currentRad),
    );

    final Paint needlePaint = Paint()
      ..color = accentColor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, knobCenter, needlePaint);

    // 5. Draggable Handle Knob
    final Paint knobGlow = Paint()
      ..color = accentColor.withValues(alpha: 0.4)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(knobCenter, 7.0, knobGlow);

    final Paint knobFill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(knobCenter, 4.5, knobFill);

    final Paint knobStroke = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(knobCenter, 4.5, knobStroke);

    // 6. Center Hub Display (Digital Degree Readout)
    final double hubRadius = radius * 0.42;
    final Paint hubBg = Paint()
      ..color = const Color(0xFF0F1116)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, hubRadius, hubBg);

    final Paint hubBorder = Paint()
      ..color = isDragging ? accentColor : const Color(0xFF262933)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, hubRadius, hubBorder);

    final TextPainter textPainter = TextPainter(
      text: TextSpan(
        text: '${angleDegrees.round()}°',
        style: TextStyle(
          color: isDragging ? accentColor : Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2.0,
        center.dy - textPainter.height / 2.0,
      ),
    );
  }

  @override
  bool shouldRepaint(_DialPainter oldDelegate) {
    return oldDelegate.angleDegrees != angleDegrees ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isDragging != isDragging;
  }
}

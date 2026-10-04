import 'package:flutter/material.dart';

class PaintConfig {
  final Color color;
  final double strokeWidth;
  final PaintingStyle paintingStyle;
  final StrokeCap strokeCap;
  final StrokeJoin strokeJoin;
  final double opacity;

  const PaintConfig({
    this.color = const Color(0xFFB9FF66),
    this.strokeWidth = 2.0,
    this.paintingStyle = PaintingStyle.stroke,
    this.strokeCap = StrokeCap.round,
    this.strokeJoin = StrokeJoin.round,
    this.opacity = 1.0,
  });

  PaintConfig copyWith({
    Color? color,
    double? strokeWidth,
    PaintingStyle? paintingStyle,
    StrokeCap? strokeCap,
    StrokeJoin? strokeJoin,
    double? opacity,
  }) {
    return PaintConfig(
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      paintingStyle: paintingStyle ?? this.paintingStyle,
      strokeCap: strokeCap ?? this.strokeCap,
      strokeJoin: strokeJoin ?? this.strokeJoin,
      opacity: opacity ?? this.opacity,
    );
  }

  Paint toPaint() {
    return Paint()
      ..color = color.withValues(alpha: opacity)
      ..strokeWidth = strokeWidth
      ..style = paintingStyle
      ..strokeCap = strokeCap
      ..strokeJoin = strokeJoin;
  }

  @override
  bool operator ==(Object other) {
    return other is PaintConfig &&
        other.color == color &&
        other.strokeWidth == strokeWidth &&
        other.paintingStyle == paintingStyle &&
        other.strokeCap == strokeCap &&
        other.strokeJoin == strokeJoin &&
        other.opacity == opacity;
  }

  @override
  @override
  int get hashCode => Object.hash(
    color,
    strokeWidth,
    paintingStyle,
    strokeCap,
    strokeJoin,
    opacity,
  );
}

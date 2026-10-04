import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:flutter/material.dart';

@immutable
class LineObject implements CanvasObject {
  @override
  final String id;

  @override
  final Offset position; // Start point of the line

  final Offset end;

  @override
  final PaintConfig paintConfig;

  LineObject({
    required this.id,
    required this.position,
    required this.end,
    this.paintConfig = const PaintConfig(),
  }) : assert(
         paintConfig.paintingStyle == PaintingStyle.stroke,
         'LineObject must use stroke style',
       );

  @override
  void render(Canvas canvas, PaintConfig resolvedPaint) {
    canvas.drawLine(position, end, resolvedPaint.toPaint());
  }

  @override
  Rect get bounds {
    final strokePadding = paintConfig.paintingStyle == PaintingStyle.stroke
        ? paintConfig.strokeWidth / 2
        : 0.0;
    return Rect.fromPoints(position, end).inflate(strokePadding);
  }

  @override
  bool hitTest(Offset worldPoint, {double tolerance = 4.0}) {
    final double strokeHalfWidth = paintConfig.strokeWidth / 2.0;
    final double allowedBand = strokeHalfWidth + tolerance;

    final double l2 = (end - position).distanceSquared;
    if (l2 == 0.0) {
      return (worldPoint - position).distanceSquared <= allowedBand * allowedBand;
    }

    final double t = (((worldPoint.dx - position.dx) * (end.dx - position.dx)) +
            ((worldPoint.dy - position.dy) * (end.dy - position.dy))) /
        l2;
    final double clampedT = t.clamp(0.0, 1.0);
    final Offset projection = Offset(
      position.dx + clampedT * (end.dx - position.dx),
      position.dy + clampedT * (end.dy - position.dy),
    );

    return (worldPoint - projection).distanceSquared <= allowedBand * allowedBand;
  }

  @override
  String toDartCode() {
    final buffer = StringBuffer();
    final hexColor =
        '0x${paintConfig.color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

    buffer.writeln('// Line: $id');
    buffer.writeln('final paint = Paint()');
    buffer.writeln('  ..color = Color($hexColor)');
    if (paintConfig.opacity < 1.0) {
      buffer.writeln(
        '  ..color = const Color($hexColor).withValues(alpha: ${paintConfig.opacity})',
      );
    }

    buffer.writeln(
      '  ..style = PaintingStyle.${paintConfig.paintingStyle.name}',
    );
    if (paintConfig.paintingStyle == PaintingStyle.stroke) {
      buffer.writeln('  ..strokeWidth = ${paintConfig.strokeWidth}');
      buffer.writeln('  ..strokeCap = StrokeCap.${paintConfig.strokeCap.name}');
      buffer.writeln(
        '  ..strokeJoin = StrokeJoin.${paintConfig.strokeJoin.name};',
      );
    } else {
      buffer.writeln(';');
    }
    buffer.writeln(
      'canvas.drawLine(const Offset(${position.dx.toStringAsFixed(1)}, ${position.dy.toStringAsFixed(1)}), const Offset(${end.dx.toStringAsFixed(1)}, ${end.dy.toStringAsFixed(1)}), paint);',
    );

    return buffer.toString();
  }

  @override
  CanvasObject copyWithPosition(Offset newPosition) {
    final Offset delta = newPosition - position;
    return copyWith(
      position: newPosition,
      end: end + delta,
    );
  }

  @override
  CanvasObject copyWithPaintConfig(PaintConfig newPaintConfig) {
    return copyWith(paintConfig: newPaintConfig);
  }

  LineObject copyWith({
    String? id,
    Offset? position,
    Offset? end,
    PaintConfig? paintConfig,
  }) {
    return LineObject(
      id: id ?? this.id,
      position: position ?? this.position,
      end: end ?? this.end,
      paintConfig: paintConfig ?? this.paintConfig,
    );
  }
}

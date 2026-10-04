import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:flutter/material.dart';

abstract class CanvasObject {
  String get id;
  Offset get position;
  PaintConfig get paintConfig;
  Rect get bounds;

  bool hitTest(Offset worldPoint, {double tolerance = 4.0});
  void render(Canvas canvas, PaintConfig resolvedPaint);
  String toDartCode();
  CanvasObject copyWithPosition(Offset newPosition);
  CanvasObject copyWithPaintConfig(PaintConfig newPaintConfig);
}

import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Immutable configuration for a reference lightbox image placed on the canvas
/// for manual tracing or visual comparison.
@immutable
class ReferenceImage {
  final ui.Image image;
  final Offset position;
  final Size size;
  final double opacity;
  final bool isVisible;
  final bool isLocked;

  const ReferenceImage({
    required this.image,
    required this.position,
    required this.size,
    this.opacity = 0.45,
    this.isVisible = true,
    this.isLocked = false,
  });

  ReferenceImage copyWith({
    ui.Image? image,
    Offset? position,
    Size? size,
    double? opacity,
    bool? isVisible,
    bool? isLocked,
  }) {
    return ReferenceImage(
      image: image ?? this.image,
      position: position ?? this.position,
      size: size ?? this.size,
      opacity: opacity ?? this.opacity,
      isVisible: isVisible ?? this.isVisible,
      isLocked: isLocked ?? this.isLocked,
    );
  }
}

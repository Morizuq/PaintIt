import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Immutable 2D affine transform supporting planar translation, rotation,
/// horizontal and vertical inversion (reflection), and optional 2.5D perspective tilt.
@immutable
class AffineTransform2D {
  final Offset position;
  final double rotation; // Radians [0, 2*pi)
  final double scaleX; // Negative value = Horizontal Inversion (Flip X)
  final double
  scaleY; // Negative value = Vertical Inversion (Flip Y: 'u' -> 'n')
  final Offset pivot; // Center of rotation and reflection
  final double tiltX; // Optional 2.5D perspective tilt (Pitch)
  final double tiltY; // Optional 2.5D perspective tilt (Roll)

  const AffineTransform2D({
    this.position = Offset.zero,
    this.rotation = 0.0,
    this.scaleX = 1.0,
    this.scaleY = 1.0,
    this.pivot = Offset.zero,
    this.tiltX = 0.0,
    this.tiltY = 0.0,
  });

  /// Factory for standard planar 2D transformations.
  factory AffineTransform2D.planar({
    required Offset position,
    double rotation = 0.0,
    bool flipHorizontal = false,
    bool flipVertical = false,
    Offset pivot = Offset.zero,
  }) {
    return AffineTransform2D(
      position: position,
      rotation: rotation,
      scaleX: flipHorizontal ? -1.0 : 1.0,
      scaleY: flipVertical ? -1.0 : 1.0,
      pivot: pivot,
    );
  }

  /// Whether the shape is currently mirrored along either axis.
  bool get isFlippedHorizontal => scaleX < 0.0;
  bool get isFlippedVertical => scaleY < 0.0;

  /// Whether this object has active 2.5D perspective tilt.
  bool get has25DTilt => tiltX != 0.0 || tiltY != 0.0;

  /// Inverts the shape vertically (flips across the horizontal axis, e.g. 'u' -> 'n').
  AffineTransform2D flipVertically() {
    return copyWith(scaleY: -scaleY);
  }

  /// Inverts the shape horizontally (mirrors across the vertical axis).
  AffineTransform2D flipHorizontally() {
    return copyWith(scaleX: -scaleX);
  }

  /// Rotates the shape by 180 degrees (pi radians).
  AffineTransform2D rotate180() {
    return rotateBy(math.pi);
  }

  /// Rotates the shape by [deltaRadians].
  AffineTransform2D rotateBy(double deltaRadians) {
    final double newAngle = (rotation + deltaRadians) % (2 * math.pi);
    return copyWith(rotation: newAngle < 0 ? newAngle + 2 * math.pi : newAngle);
  }

  /// Compiles this transform into Flutter's native [Matrix4].
  Matrix4 toMatrix4() {
    final Matrix4 m = Matrix4.identity();

    // 1. World translation to pivot point
    m.translateByDouble(
      position.dx + pivot.dx,
      position.dy + pivot.dy,
      0.0,
      1.0,
    );

    // 2. Optional 2.5D perspective tilt
    if (has25DTilt) {
      m.setEntry(3, 2, 0.001); // Perspective distortion factor
      if (tiltX != 0.0) m.rotateX(tiltX);
      if (tiltY != 0.0) m.rotateY(tiltY);
    }

    // 3. 2D Planar rotation (around Z-axis)
    if (rotation != 0.0) {
      m.rotateZ(rotation);
    }

    // 4. Scaling & Inversion
    if (scaleX != 1.0 || scaleY != 1.0) {
      m.scaleByDouble(scaleX, scaleY, 1.0, 1.0);
    }

    // 5. Shift back by pivot
    m.translateByDouble(-pivot.dx, -pivot.dy, 0.0, 1.0);

    return m;
  }

  /// Transforms a world pointer coordinate back into the object's local space.
  /// Handles rotation, reflection/inversion, and 2.5D perspective inversion.
  Offset worldToLocal(Offset worldPoint) {
    if (!has25DTilt && rotation == 0.0 && scaleX == 1.0 && scaleY == 1.0) {
      return worldPoint - position;
    }

    final Matrix4 matrix = toMatrix4();
    final Matrix4 inverse = Matrix4.tryInvert(matrix) ?? Matrix4.identity();
    return MatrixUtils.transformPoint(inverse, worldPoint);
  }

  /// Transforms an object local coordinate to world coordinate.
  Offset localToWorld(Offset localPoint) {
    final Matrix4 matrix = toMatrix4();
    return MatrixUtils.transformPoint(matrix, localPoint);
  }

  AffineTransform2D copyWith({
    Offset? position,
    double? rotation,
    double? scaleX,
    double? scaleY,
    Offset? pivot,
    double? tiltX,
    double? tiltY,
  }) {
    return AffineTransform2D(
      position: position ?? this.position,
      rotation: rotation ?? this.rotation,
      scaleX: scaleX ?? this.scaleX,
      scaleY: scaleY ?? this.scaleY,
      pivot: pivot ?? this.pivot,
      tiltX: tiltX ?? this.tiltX,
      tiltY: tiltY ?? this.tiltY,
    );
  }
}

import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'alignment_guide.dart';

/// Encapsulates the result of a magnetic snapping alignment calculation.
@immutable
class SnapResult {
  /// The spatial offset to add to the proposed drag delta to snap onto alignment axes.
  final Offset snappedOffset;

  /// The active smart alignment guide lines to visualize on the canvas overlay.
  final List<AlignmentGuide> guides;

  const SnapResult({
    this.snappedOffset = Offset.zero,
    this.guides = const [],
  });

  /// True if magnetic snapping snapped on either the horizontal or vertical axis.
  bool get hasSnap => snappedOffset != Offset.zero || guides.isNotEmpty;
}

/// Pure domain service calculating Figma-style magnetic snapping and smart alignment guidelines
/// between moving objects and stationary canvas geometry.
class SnapAlignmentEngine {
  const SnapAlignmentEngine._();

  /// Calculates magnetic snap offset and active alignment guidelines for [movingBounds]
  /// tested against [targetBounds].
  ///
  /// [snapThreshold] specifies the maximum world-distance within which snapping triggers.
  /// [overhang] adds subtle visual breathing room to the ends of projected guidelines.
  static SnapResult calculateSnap({
    required Rect movingBounds,
    required List<Rect> targetBounds,
    double snapThreshold = 6.0,
    double overhang = 16.0,
  }) {
    if (targetBounds.isEmpty || snapThreshold <= 0.0) {
      return const SnapResult();
    }

    // 1. Evaluate X-axis (Vertical guideline lines)
    double? bestDeltaX;
    double minDistanceX = snapThreshold + 0.001;
    double? snappedCoordX;
    AlignmentGuideType? snapTypeX;
    final List<Rect> alignedTargetsX = [];

    final movingCenterX = movingBounds.center.dx;
    final movingLeft = movingBounds.left;
    final movingRight = movingBounds.right;

    for (final target in targetBounds) {
      // Priority 1: Center-to-Center alignment
      final double centerDiff = target.center.dx - movingCenterX;
      if (centerDiff.abs() <= snapThreshold) {
        if (centerDiff.abs() < minDistanceX) {
          minDistanceX = centerDiff.abs();
          bestDeltaX = centerDiff;
          snappedCoordX = target.center.dx;
          snapTypeX = AlignmentGuideType.center;
          alignedTargetsX
            ..clear()
            ..add(target);
        } else if ((centerDiff - bestDeltaX!).abs() < 0.001) {
          alignedTargetsX.add(target);
        }
      }

      // Priority 2: Edge-to-Edge alignment (if center not strictly closer)
      if (snapTypeX != AlignmentGuideType.center) {
        final edges = <MapEntry<double, double>>[
          MapEntry(target.left - movingLeft, target.left),
          MapEntry(target.right - movingRight, target.right),
          MapEntry(target.left - movingRight, target.left),
          MapEntry(target.right - movingLeft, target.right),
        ];

        for (final entry in edges) {
          final diff = entry.key;
          final coord = entry.value;
          if (diff.abs() <= snapThreshold && diff.abs() < minDistanceX) {
            minDistanceX = diff.abs();
            bestDeltaX = diff;
            snappedCoordX = coord;
            snapTypeX = AlignmentGuideType.edge;
            alignedTargetsX
              ..clear()
              ..add(target);
          }
        }
      }
    }

    // 2. Evaluate Y-axis (Horizontal guideline lines)
    double? bestDeltaY;
    double minDistanceY = snapThreshold + 0.001;
    double? snappedCoordY;
    AlignmentGuideType? snapTypeY;
    final List<Rect> alignedTargetsY = [];

    final movingCenterY = movingBounds.center.dy;
    final movingTop = movingBounds.top;
    final movingBottom = movingBounds.bottom;

    for (final target in targetBounds) {
      // Priority 1: Center-to-Center alignment
      final double centerDiff = target.center.dy - movingCenterY;
      if (centerDiff.abs() <= snapThreshold) {
        if (centerDiff.abs() < minDistanceY) {
          minDistanceY = centerDiff.abs();
          bestDeltaY = centerDiff;
          snappedCoordY = target.center.dy;
          snapTypeY = AlignmentGuideType.center;
          alignedTargetsY
            ..clear()
            ..add(target);
        } else if ((centerDiff - bestDeltaY!).abs() < 0.001) {
          alignedTargetsY.add(target);
        }
      }

      // Priority 2: Edge-to-Edge alignment (if center not strictly closer)
      if (snapTypeY != AlignmentGuideType.center) {
        final edges = <MapEntry<double, double>>[
          MapEntry(target.top - movingTop, target.top),
          MapEntry(target.bottom - movingBottom, target.bottom),
          MapEntry(target.top - movingBottom, target.top),
          MapEntry(target.bottom - movingTop, target.bottom),
        ];

        for (final entry in edges) {
          final diff = entry.key;
          final coord = entry.value;
          if (diff.abs() <= snapThreshold && diff.abs() < minDistanceY) {
            minDistanceY = diff.abs();
            bestDeltaY = diff;
            snappedCoordY = coord;
            snapTypeY = AlignmentGuideType.edge;
            alignedTargetsY
              ..clear()
              ..add(target);
          }
        }
      }
    }

    final List<AlignmentGuide> guides = [];

    // Synthesize vertical alignment guide
    if (bestDeltaX != null && snappedCoordX != null) {
      final effectiveMovingBounds = movingBounds.shift(Offset(bestDeltaX, 0));
      double minY = effectiveMovingBounds.top;
      double maxY = effectiveMovingBounds.bottom;

      for (final target in alignedTargetsX) {
        minY = math.min(minY, target.top);
        maxY = math.max(maxY, target.bottom);
      }

      guides.add(
        AlignmentGuide(
          axis: Axis.vertical,
          coordinate: snappedCoordX,
          start: minY - overhang,
          end: maxY + overhang,
          type: snapTypeX ?? AlignmentGuideType.center,
        ),
      );
    }

    // Synthesize horizontal alignment guide
    if (bestDeltaY != null && snappedCoordY != null) {
      final effectiveMovingBounds = movingBounds.shift(Offset(0, bestDeltaY));
      double minX = effectiveMovingBounds.left;
      double maxX = effectiveMovingBounds.right;

      for (final target in alignedTargetsY) {
        minX = math.min(minX, target.left);
        maxX = math.max(maxX, target.right);
      }

      guides.add(
        AlignmentGuide(
          axis: Axis.horizontal,
          coordinate: snappedCoordY,
          start: minX - overhang,
          end: maxX + overhang,
          type: snapTypeY ?? AlignmentGuideType.center,
        ),
      );
    }

    return SnapResult(
      snappedOffset: Offset(bestDeltaX ?? 0.0, bestDeltaY ?? 0.0),
      guides: guides,
    );
  }
}

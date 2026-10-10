import 'package:flutter/material.dart';

/// Type of smart alignment guide detected.
enum AlignmentGuideType {
  /// Aligned along the center axis (horizontal or vertical midpoint).
  center,

  /// Aligned along the bounding edges (left, right, top, or bottom).
  edge,
}

/// Immutable data model representing a smart alignment guide line.
///
/// Used to project Figma-style visual alignment snap lines during object translation gestures.
@immutable
class AlignmentGuide {
  /// Whether the guide line is horizontal (constant Y) or vertical (constant X).
  final Axis axis;

  /// The world coordinate of the guide line (X if vertical, Y if horizontal).
  final double coordinate;

  /// The start coordinate along the perpendicular axis.
  final double start;

  /// The end coordinate along the perpendicular axis.
  final double end;

  /// The classification of alignment (center vs edge).
  final AlignmentGuideType type;

  const AlignmentGuide({
    required this.axis,
    required this.coordinate,
    required this.start,
    required this.end,
    this.type = AlignmentGuideType.center,
  });

  /// Whether this guide represents a center-to-center alignment.
  bool get isCenter => type == AlignmentGuideType.center;

  /// Whether this guide is a vertical line (constant X).
  bool get isVertical => axis == Axis.vertical;

  /// Whether this guide is a horizontal line (constant Y).
  bool get isHorizontal => axis == Axis.horizontal;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AlignmentGuide &&
          runtimeType == other.runtimeType &&
          axis == other.axis &&
          coordinate == other.coordinate &&
          start == other.start &&
          end == other.end &&
          type == other.type;

  @override
  int get hashCode => Object.hash(axis, coordinate, start, end, type);

  @override
  String toString() =>
      'AlignmentGuide($axis, coord: $coordinate, range: [$start, $end], type: $type)';
}

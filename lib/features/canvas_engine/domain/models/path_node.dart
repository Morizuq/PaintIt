import 'dart:ui';
import 'package:flutter/foundation.dart';

/// Semantic classification of a node along a piecewise Bézier path.
enum PathNodeType {
  /// Primary vertex through which the path strictly passes.
  anchor,

  /// First Bézier tangent control handle (affects outgoing curvature).
  controlPoint1,

  /// Second Bézier tangent control handle (affects incoming curvature).
  controlPoint2,
}

/// Represents an interactive coordinate handle on a [PathObject].
@immutable
class PathNode {
  /// The index of the [PathCommand] in [PathObject.commands] this node mutates.
  final int commandIndex;

  /// The offset into [PathCommand.values] where the (x, y) pair starts.
  /// E.g., for `moveTo` or `lineTo`: 0.
  /// For `cubicTo`: 0 for cp1, 2 for cp2, 4 for end anchor.
  final int valueIndex;

  /// Whether this is a primary vertex or a tangent control handle.
  final PathNodeType type;

  /// World-space coordinate of this handle.
  final Offset position;

  /// For control handles, the world-space coordinate of the anchor point it governs.
  /// Used to draw tangent whisker connector lines.
  final Offset? parentAnchor;

  const PathNode({
    required this.commandIndex,
    required this.valueIndex,
    required this.type,
    required this.position,
    this.parentAnchor,
  });

  bool get isAnchor => type == PathNodeType.anchor;

  PathNode copyWith({
    int? commandIndex,
    int? valueIndex,
    PathNodeType? type,
    Offset? position,
    Offset? parentAnchor,
  }) {
    return PathNode(
      commandIndex: commandIndex ?? this.commandIndex,
      valueIndex: valueIndex ?? this.valueIndex,
      type: type ?? this.type,
      position: position ?? this.position,
      parentAnchor: parentAnchor ?? this.parentAnchor,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PathNode &&
          runtimeType == other.runtimeType &&
          commandIndex == other.commandIndex &&
          valueIndex == other.valueIndex &&
          type == other.type &&
          position == other.position;

  @override
  int get hashCode => Object.hash(commandIndex, valueIndex, type, position);
}

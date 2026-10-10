import 'dart:ui';

import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_node.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';

/// Geometry engine for extracting, hit-testing, and manipulating vector nodes
/// (anchors and Bézier control handles) on a [PathObject].
class PathNodeEngine {
  PathNodeEngine._();

  /// Extracts all editable vector anchor points and Bézier control handles
  /// from the commands of a [PathObject].
  static List<PathNode> extractNodes(PathObject pathObj) {
    final commands = pathObj.commands;
    if (commands == null || commands.isEmpty) {
      return const <PathNode>[];
    }

    final List<PathNode> nodes = [];
    Offset currentAnchor = Offset.zero;

    for (int i = 0; i < commands.length; i++) {
      final cmd = commands[i];
      final List<double> v = cmd.values;

      switch (cmd.type) {
        case PathCommandType.moveTo:
          if (v.length >= 2) {
            final anchor = Offset(v[0], v[1]);
            currentAnchor = anchor;
            nodes.add(PathNode(
              commandIndex: i,
              valueIndex: 0,
              type: PathNodeType.anchor,
              position: anchor,
            ));
          }
          break;

        case PathCommandType.lineTo:
          if (v.length >= 2) {
            final anchor = Offset(v[0], v[1]);
            currentAnchor = anchor;
            nodes.add(PathNode(
              commandIndex: i,
              valueIndex: 0,
              type: PathNodeType.anchor,
              position: anchor,
            ));
          }
          break;

        case PathCommandType.cubicTo:
          if (v.length >= 6) {
            final cp1 = Offset(v[0], v[1]);
            final cp2 = Offset(v[2], v[3]);
            final endAnchor = Offset(v[4], v[5]);

            // First tangent handle relates to starting anchor
            nodes.add(PathNode(
              commandIndex: i,
              valueIndex: 0,
              type: PathNodeType.controlPoint1,
              position: cp1,
              parentAnchor: currentAnchor,
            ));

            // Second tangent handle relates to destination anchor
            nodes.add(PathNode(
              commandIndex: i,
              valueIndex: 2,
              type: PathNodeType.controlPoint2,
              position: cp2,
              parentAnchor: endAnchor,
            ));

            // Primary destination anchor
            nodes.add(PathNode(
              commandIndex: i,
              valueIndex: 4,
              type: PathNodeType.anchor,
              position: endAnchor,
            ));

            currentAnchor = endAnchor;
          }
          break;

        case PathCommandType.close:
          break;
      }
    }

    return nodes;
  }

  /// Hit-tests a world-coordinate point against a list of vector nodes.
  /// Anchor points are prioritized over control handles within hit radius.
  static PathNode? hitTestNode(
    List<PathNode> nodes,
    Offset worldPoint,
    double hitRadius,
  ) {
    final double maxDistSq = hitRadius * hitRadius;
    PathNode? closestAnchor;
    double closestAnchorDistSq = double.infinity;
    PathNode? closestControl;
    double closestControlDistSq = double.infinity;

    for (final node in nodes) {
      final double distSq = (node.position - worldPoint).distanceSquared;
      if (distSq <= maxDistSq) {
        if (node.isAnchor) {
          if (distSq < closestAnchorDistSq) {
            closestAnchorDistSq = distSq;
            closestAnchor = node;
          }
        } else {
          if (distSq < closestControlDistSq) {
            closestControlDistSq = distSq;
            closestControl = node;
          }
        }
      }
    }

    return closestAnchor ?? closestControl;
  }

  /// Creates a mutated [PathObject] with the coordinate at [node] updated to [newPosition].
  /// Accompanying control handles can optionally be translated if an anchor is moved.
  static PathObject updateNodePosition(
    PathObject pathObj,
    PathNode node,
    Offset newPosition, {
    bool moveAssociatedHandles = true,
  }) {
    final commands = pathObj.commands;
    if (commands == null || node.commandIndex >= commands.length) {
      return pathObj;
    }

    final List<PathCommand> newCommands = List.of(commands);
    final targetCmd = newCommands[node.commandIndex];
    final List<double> newValues = List.of(targetCmd.values);

    if (node.valueIndex + 1 < newValues.length) {
      final double deltaX = newPosition.dx - node.position.dx;
      final double deltaY = newPosition.dy - node.position.dy;

      newValues[node.valueIndex] = newPosition.dx;
      newValues[node.valueIndex + 1] = newPosition.dy;

      // When moving an anchor on a cubic command, move cp2 along with it to maintain tangent curvature
      if (moveAssociatedHandles &&
          node.type == PathNodeType.anchor &&
          targetCmd.type == PathCommandType.cubicTo &&
          node.valueIndex == 4) {
        newValues[2] += deltaX;
        newValues[3] += deltaY;
      }

      newCommands[node.commandIndex] = _createCommand(
        targetCmd.type,
        newValues,
      );

      // If moving an anchor, also move the outgoing control point (cp1) of the next cubic segment
      if (moveAssociatedHandles &&
          node.type == PathNodeType.anchor &&
          node.commandIndex + 1 < newCommands.length) {
        final nextCmd = newCommands[node.commandIndex + 1];
        if (nextCmd.type == PathCommandType.cubicTo) {
          final nextValues = List.of(nextCmd.values);
          nextValues[0] += deltaX;
          nextValues[1] += deltaY;
          newCommands[node.commandIndex + 1] = _createCommand(
            nextCmd.type,
            nextValues,
          );
        }
      }

      // If this is the start moveTo anchor of a closed shape, sync the closing point if it matches
      if (node.commandIndex == 0 &&
          targetCmd.type == PathCommandType.moveTo &&
          newCommands.length > 1) {
        final lastCmd = newCommands.last;
        if (lastCmd.type == PathCommandType.cubicTo &&
            (Offset(lastCmd.values[4], lastCmd.values[5]) - node.position)
                    .distance <
                1.0) {
          final lastValues = List.of(lastCmd.values);
          lastValues[4] = newPosition.dx;
          lastValues[5] = newPosition.dy;
          if (moveAssociatedHandles) {
            lastValues[2] += deltaX;
            lastValues[3] += deltaY;
          }
          newCommands[newCommands.length - 1] = _createCommand(
            lastCmd.type,
            lastValues,
          );
        }
      }
    }

    final Path newPath = PathCommands.toPath(newCommands);

    return PathObject(
      id: pathObj.id,
      position: newPath.getBounds().topLeft,
      path: newPath,
      commands: newCommands,
      paintConfig: pathObj.paintConfig,
    );
  }

  /// Deforms the uppermost apex anchor of a curved path by [deltaY],
  /// creating a heart, apple, or indented dip shape.
  static PathObject deformTopApex(PathObject pathObj, double deltaY) {
    final nodes = extractNodes(pathObj);
    if (nodes.isEmpty) return pathObj;

    final anchors = nodes.where((n) => n.isAnchor).toList();
    if (anchors.isEmpty) return pathObj;

    // Find the topmost anchor (minimum y)
    anchors.sort((a, b) => a.position.dy.compareTo(b.position.dy));
    final topAnchor = anchors.first;

    final Offset newPosition = Offset(
      topAnchor.position.dx,
      topAnchor.position.dy + deltaY,
    );

    return updateNodePosition(
      pathObj,
      topAnchor,
      newPosition,
      moveAssociatedHandles: true,
    );
  }

  static PathCommand _createCommand(
    PathCommandType type,
    List<double> values,
  ) {
    switch (type) {
      case PathCommandType.moveTo:
        return PathCommand.moveTo(values[0], values[1]);
      case PathCommandType.lineTo:
        return PathCommand.lineTo(values[0], values[1]);
      case PathCommandType.cubicTo:
        return PathCommand.cubicTo(
          values[0],
          values[1],
          values[2],
          values[3],
          values[4],
          values[5],
        );
      case PathCommandType.close:
        return PathCommand.close();
    }
  }
}

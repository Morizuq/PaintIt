import 'dart:math' as math;
import 'dart:ui';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';

/// Geometry engine responsible for decomposing compound [PathObject]s
/// into their constituent sub-paths (contours) while preserving winding rules,
/// inner cutouts (holes), and visual styling.
class PathSubpathEngine {
  const PathSubpathEngine._();

  /// Maximum number of anchor nodes displayed simultaneously in standard [SelectTool]
  /// before node rendering is suppressed to prevent overwhelming visual clutter.
  static const int kMaxSelectModeAnchorThreshold = 8;

  /// Counts the distinct sub-paths (contours) within the given [pathObj].
  static int countSubpaths(PathObject pathObj) {
    if (pathObj.commands != null && pathObj.commands!.isNotEmpty) {
      int count = 0;
      for (final cmd in pathObj.commands!) {
        if (cmd.type == PathCommandType.moveTo) {
          count++;
        }
      }
      return math.max(count, 1);
    }

    int count = 0;
    for (final _ in pathObj.path.computeMetrics()) {
      count++;
    }
    return math.max(count, 1);
  }

  /// Decomposes a compound [PathObject] into multiple independent [PathObject]s.
  ///
  /// Contours that form inner cutout holes (such as inside the letter 'A' or 'O')
  /// are geometrically paired with their parent enclosing contour, preserving hole cutouts.
  static List<PathObject> separateSubpaths(PathObject pathObj) {
    final commands = pathObj.commands;
    if (commands != null && commands.isNotEmpty) {
      return _separateFromCommands(pathObj, commands);
    }
    return _separateFromMetrics(pathObj);
  }

  /// Separates sub-paths using explicit [PathCommand] sequences.
  static List<PathObject> _separateFromCommands(
    PathObject pathObj,
    List<PathCommand> commands,
  ) {
    final List<List<PathCommand>> groups = [];
    List<PathCommand> current = [];

    for (final cmd in commands) {
      if (cmd.type == PathCommandType.moveTo && current.isNotEmpty) {
        groups.add(current);
        current = [cmd];
      } else {
        current.add(cmd);
      }
    }
    if (current.isNotEmpty) {
      groups.add(current);
    }

    if (groups.length <= 1) {
      return [pathObj];
    }

    // Determine bounding boxes for each contour
    final List<Rect> boundsList = groups.map(PathCommands.bounds).toList();

    // Group contours: if contour B is fully enclosed inside contour A,
    // they represent a compound shape with a hole (e.g., letter 'A', 'O', 'R').
    final List<List<PathCommand>> pairedGroups = [];
    final Set<int> absorbedIndices = {};

    for (int i = 0; i < groups.length; i++) {
      if (absorbedIndices.contains(i)) continue;

      final List<PathCommand> combined = List.of(groups[i]);
      final Rect outerBounds = boundsList[i];

      for (int j = 0; j < groups.length; j++) {
        if (i == j || absorbedIndices.contains(j)) continue;

        final Rect innerBounds = boundsList[j];
        // Fast rejection: if inner bounds are not strictly inside outer bounds, skip immediately
        if (innerBounds.width >= outerBounds.width ||
            innerBounds.height >= outerBounds.height ||
            innerBounds.left < outerBounds.left ||
            innerBounds.right > outerBounds.right ||
            innerBounds.top < outerBounds.top ||
            innerBounds.bottom > outerBounds.bottom) {
          continue;
        }

        // If contour j is completely within contour i and noticeably smaller,
        // it is an interior cutout (hole) of contour i.
        if (outerBounds.contains(innerBounds.center)) {
          combined.addAll(groups[j]);
          absorbedIndices.add(j);
        }
      }

      pairedGroups.add(combined);
      absorbedIndices.add(i);
    }

    final List<PathObject> result = [];
    for (int i = 0; i < pairedGroups.length; i++) {
      final cmds = pairedGroups[i];
      final Path subPath = PathCommands.toPath(
        cmds,
        fillType: PathFillType.evenOdd,
      );
      final Rect subBounds = subPath.getBounds();

      result.add(
        PathObject(
          id: '${pathObj.id}_part_${i + 1}',
          position: subBounds.topLeft,
          path: subPath,
          commands: cmds,
          paintConfig: pathObj.paintConfig,
        ),
      );
    }

    return result;
  }

  /// Fallback decomposition when explicit commands are absent by computing [PathMetrics].
  static List<PathObject> _separateFromMetrics(PathObject pathObj) {
    final PathMetrics metrics = pathObj.path.computeMetrics();
    final List<Path> subPaths = [];
    final List<Rect> boundsList = [];

    for (final metric in metrics) {
      if (metric.length <= 0) continue;
      final extracted = metric.extractPath(0, metric.length);
      if (metric.isClosed) {
        extracted.close();
      }
      subPaths.add(extracted);
      boundsList.add(extracted.getBounds());
    }

    if (subPaths.length <= 1) {
      return [pathObj];
    }

    // Pair interior cutout holes with parent enclosing contour
    final List<Path> pairedPaths = [];
    final Set<int> absorbed = {};

    for (int i = 0; i < subPaths.length; i++) {
      if (absorbed.contains(i)) continue;
      final Path combined = Path()..addPath(subPaths[i], Offset.zero);
      combined.fillType = PathFillType.evenOdd;
      final Rect outerBounds = boundsList[i];

      for (int j = 0; j < subPaths.length; j++) {
        if (i == j || absorbed.contains(j)) continue;
        final Rect innerBounds = boundsList[j];
        if (outerBounds.contains(innerBounds.center) &&
            innerBounds.width < outerBounds.width &&
            innerBounds.height < outerBounds.height) {
          combined.addPath(subPaths[j], Offset.zero);
          absorbed.add(j);
        }
      }
      pairedPaths.add(combined);
      absorbed.add(i);
    }

    final List<PathObject> result = [];
    for (int i = 0; i < pairedPaths.length; i++) {
      final sub = pairedPaths[i];
      final Rect bounds = sub.getBounds();
      final cmds = _commandsFromPath(sub);
      result.add(
        PathObject(
          id: '${pathObj.id}_part_${i + 1}',
          position: bounds.topLeft,
          path: sub,
          commands: cmds.isNotEmpty ? cmds : null,
          paintConfig: pathObj.paintConfig,
        ),
      );
    }

    return result;
  }

  static List<PathCommand> _commandsFromPath(Path path) {
    final PathMetrics metrics = path.computeMetrics();
    final List<PathCommand> commands = [];

    for (final metric in metrics) {
      final double length = metric.length;
      if (length <= 0) continue;

      const double step = 3.0;
      bool first = true;
      for (double d = 0; d < length; d += step) {
        final Tangent? t = metric.getTangentForOffset(d);
        if (t != null) {
          if (first) {
            commands.add(PathCommand.moveTo(t.position.dx, t.position.dy));
            first = false;
          } else {
            commands.add(PathCommand.lineTo(t.position.dx, t.position.dy));
          }
        }
      }
      final Tangent? endT = metric.getTangentForOffset(length);
      if (endT != null) {
        commands.add(PathCommand.lineTo(endT.position.dx, endT.position.dy));
      }
      if (metric.isClosed) {
        commands.add(PathCommand.close());
      }
    }
    return commands;
  }
}

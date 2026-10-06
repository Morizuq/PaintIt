import 'dart:ui';

import 'package:flutter/foundation.dart';

enum PathCommandType { moveTo, lineTo, cubicTo, close }

/// One explicit path instruction.
///
/// Flutter's [Path] cannot be read back as verbs (there is no `Path.toList()`),
/// so anything that has to be *exported* as code must keep its own command list.
/// Sampling a [Path] through `computeMetrics()` flattens curves and, worse,
/// skips straight over sharp corners.
///
/// values layout:
///   moveTo / lineTo : [x, y]
///   cubicTo         : [x1, y1, x2, y2, x, y]
///   close           : []
@immutable
class PathCommand {
  final PathCommandType type;
  final List<double> values;

  const PathCommand._(this.type, this.values);

  factory PathCommand.moveTo(double x, double y) =>
      PathCommand._(PathCommandType.moveTo, [x, y]);

  factory PathCommand.lineTo(double x, double y) =>
      PathCommand._(PathCommandType.lineTo, [x, y]);

  factory PathCommand.cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x,
    double y,
  ) =>
      PathCommand._(PathCommandType.cubicTo, [x1, y1, x2, y2, x, y]);

  factory PathCommand.close() =>
      const PathCommand._(PathCommandType.close, <double>[]);

  /// Returns a copy with every point run through [f] (scale / translate / ...).
  PathCommand mapPoints(Offset Function(Offset) f) {
    final List<double> out = <double>[];
    for (int i = 0; i + 1 < values.length; i += 2) {
      final Offset o = f(Offset(values[i], values[i + 1]));
      out
        ..add(o.dx)
        ..add(o.dy);
    }
    return PathCommand._(type, out);
  }
}

class PathCommands {
  PathCommands._();

  /// Builds a real Flutter [Path] from commands.
  static Path toPath(
    List<PathCommand> commands, {
    PathFillType fillType = PathFillType.evenOdd,
  }) {
    final Path path = Path()..fillType = fillType;
    for (final PathCommand c in commands) {
      final List<double> v = c.values;
      switch (c.type) {
        case PathCommandType.moveTo:
          path.moveTo(v[0], v[1]);
          break;
        case PathCommandType.lineTo:
          path.lineTo(v[0], v[1]);
          break;
        case PathCommandType.cubicTo:
          path.cubicTo(v[0], v[1], v[2], v[3], v[4], v[5]);
          break;
        case PathCommandType.close:
          path.close();
          break;
      }
    }
    return path;
  }

  /// Tight bounds (curves are flattened). `Path.getBounds()` includes Bézier
  /// control points, which makes a generated viewBox slightly too large.
  static Rect bounds(List<PathCommand> commands) {
    double minX = double.infinity, minY = double.infinity;
    double maxX = -double.infinity, maxY = -double.infinity;
    Offset cur = Offset.zero;

    void add(Offset o) {
      if (o.dx < minX) minX = o.dx;
      if (o.dy < minY) minY = o.dy;
      if (o.dx > maxX) maxX = o.dx;
      if (o.dy > maxY) maxY = o.dy;
    }

    for (final PathCommand c in commands) {
      final List<double> v = c.values;
      switch (c.type) {
        case PathCommandType.moveTo:
        case PathCommandType.lineTo:
          cur = Offset(v[0], v[1]);
          add(cur);
          break;
        case PathCommandType.cubicTo:
          final Offset p1 = Offset(v[0], v[1]);
          final Offset p2 = Offset(v[2], v[3]);
          final Offset p3 = Offset(v[4], v[5]);
          for (int i = 1; i <= 16; i++) {
            final double t = i / 16.0;
            final double s = 1 - t;
            add(
              cur * (s * s * s) +
                  p1 * (3 * s * s * t) +
                  p2 * (3 * s * t * t) +
                  p3 * (t * t * t),
            );
          }
          cur = p3;
          break;
        case PathCommandType.close:
          break;
      }
    }
    if (minX == double.infinity) return Rect.zero;
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  static String _n(double v) {
    String s = v.toStringAsFixed(2);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return (s == '-0' || s.isEmpty) ? '0' : s;
  }

  /// Emits cascade lines (`..moveTo(...)`, `..cubicTo(...)`) WITHOUT the final `;`.
  static void writeCascade(
    StringBuffer buffer,
    List<PathCommand> commands, {
    required String indent,
  }) {
    for (final PathCommand c in commands) {
      final List<String> v = c.values.map(_n).toList();
      switch (c.type) {
        case PathCommandType.moveTo:
          buffer.writeln('$indent..moveTo(${v[0]}, ${v[1]})');
          break;
        case PathCommandType.lineTo:
          buffer.writeln('$indent..lineTo(${v[0]}, ${v[1]})');
          break;
        case PathCommandType.cubicTo:
          buffer.writeln(
            '$indent..cubicTo(${v[0]}, ${v[1]}, ${v[2]}, ${v[3]}, ${v[4]}, ${v[5]})',
          );
          break;
        case PathCommandType.close:
          buffer.writeln('$indent..close()');
          break;
      }
    }
  }
}

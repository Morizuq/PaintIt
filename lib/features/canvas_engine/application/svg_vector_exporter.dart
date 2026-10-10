import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

/// Pure application service for serializing [CanvasScene] and [CanvasObject] trees
/// into standards-compliant W3C Scalable Vector Graphics (SVG 1.1 / 2.0) markup.
class SvgVectorExporter {
  const SvgVectorExporter._();

  /// Exports the given [scene] or [targetObjects] into an SVG string.
  ///
  /// If [targetObjects] is provided, only those objects are exported and the
  /// SVG `viewBox` is trimmed tightly to their collective bounds.
  static String export({
    required CanvasScene scene,
    List<CanvasObject>? targetObjects,
    bool prettyPrint = true,
  }) {
    final List<CanvasObject> objects = targetObjects ?? scene.objects;
    if (objects.isEmpty) {
      return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100"></svg>';
    }

    // 1. Calculate tight bounding box for the SVG viewBox
    Rect totalBounds = objects.first.bounds;
    for (final obj in objects.skip(1)) {
      totalBounds = totalBounds.expandToInclude(obj.bounds);
    }

    // Add minimal safety padding to prevent edge clipping on thick strokes
    const double pad = 4.0;
    final double vbX = (totalBounds.left - pad).floorToDouble();
    final double vbY = (totalBounds.top - pad).floorToDouble();
    final double vbW = (totalBounds.width + pad * 2.0).ceilToDouble();
    final double vbH = (totalBounds.height + pad * 2.0).ceilToDouble();

    final buffer = StringBuffer();
    final indent = prettyPrint ? '  ' : '';
    final newline = prettyPrint ? '\n' : '';

    buffer.write('<svg xmlns="http://www.w3.org/2000/svg" ');
    buffer.write('viewBox="$vbX $vbY $vbW $vbH" ');
    buffer.write('width="$vbW" height="$vbH">$newline');

    // 2. Serialize each canvas object (nesting persistent groups in <g> elements)
    String? currentGroupId;

    for (int i = 0; i < objects.length; i++) {
      final obj = objects[i];
      final String? objGroupId = scene.getGroupIdForObject(obj.id);

      if (objGroupId != currentGroupId) {
        if (currentGroupId != null) {
          buffer.write('$indent</g>$newline');
        }
        if (objGroupId != null) {
          final String groupName = scene.getGroupName(objGroupId);
          buffer.write('$indent<g id="$objGroupId" data-name="$groupName">$newline');
        }
        currentGroupId = objGroupId;
      }

      final String childIndent = currentGroupId != null ? '$indent$indent' : indent;
      _serializeObject(buffer, obj, childIndent, newline);
    }

    if (currentGroupId != null) {
      buffer.write('$indent</g>$newline');
    }

    buffer.write('</svg>');
    return buffer.toString();
  }

  static void _serializeObject(
    StringBuffer buffer,
    CanvasObject obj,
    String indent,
    String newline,
  ) {
    if (obj is PathObject) {
      _serializePath(buffer, obj, indent, newline);
    } else if (obj is CircleObject) {
      _serializeCircle(buffer, obj, indent, newline);
    } else if (obj is RectangleObject) {
      _serializeRectangle(buffer, obj, indent, newline);
    } else if (obj is LineObject) {
      _serializeLine(buffer, obj, indent, newline);
    } else if (obj is ArcObject) {
      _serializeArc(buffer, obj, indent, newline);
    } else {
      _serializeFallbackBounds(buffer, obj, indent, newline);
    }
  }

  static void _serializePath(
    StringBuffer buffer,
    PathObject obj,
    String indent,
    String newline,
  ) {
    final String pathData;
    if (obj.commands != null && obj.commands!.isNotEmpty) {
      pathData = _commandsToSvgPath(obj.commands!);
    } else {
      pathData = _pathToSvgPath(obj.path);
    }

    if (pathData.isEmpty) return;

    final String styleAttr = _buildStyleAttributes(obj.paintConfig);
    final String fillRule = obj.path.fillType == PathFillType.evenOdd
        ? ' fill-rule="evenodd"'
        : '';

    buffer.write(
      '$indent<path id="${_escapeXml(obj.id)}" d="$pathData"$fillRule$styleAttr />$newline',
    );
  }

  static void _serializeCircle(
    StringBuffer buffer,
    CircleObject obj,
    String indent,
    String newline,
  ) {
    final String styleAttr = _buildStyleAttributes(obj.paintConfig);
    buffer.write(
      '$indent<circle id="${_escapeXml(obj.id)}" '
      'cx="${_fmt(obj.position.dx)}" cy="${_fmt(obj.position.dy)}" '
      'r="${_fmt(obj.radius)}"$styleAttr />$newline',
    );
  }

  static void _serializeRectangle(
    StringBuffer buffer,
    RectangleObject obj,
    String indent,
    String newline,
  ) {
    final String styleAttr = _buildStyleAttributes(obj.paintConfig);
    buffer.write(
      '$indent<rect id="${_escapeXml(obj.id)}" '
      'x="${_fmt(obj.position.dx)}" y="${_fmt(obj.position.dy)}" '
      'width="${_fmt(obj.size.width)}" height="${_fmt(obj.size.height)}"$styleAttr />$newline',
    );
  }

  static void _serializeLine(
    StringBuffer buffer,
    LineObject obj,
    String indent,
    String newline,
  ) {
    final String styleAttr = _buildStyleAttributes(obj.paintConfig);
    buffer.write(
      '$indent<line id="${_escapeXml(obj.id)}" '
      'x1="${_fmt(obj.position.dx)}" y1="${_fmt(obj.position.dy)}" '
      'x2="${_fmt(obj.end.dx)}" y2="${_fmt(obj.end.dy)}"$styleAttr />$newline',
    );
  }

  static void _serializeArc(
    StringBuffer buffer,
    ArcObject obj,
    String indent,
    String newline,
  ) {
    final double rx = obj.size.width / 2.0;
    final double ry = obj.size.height / 2.0;
    final double cx = obj.position.dx + rx;
    final double cy = obj.position.dy + ry;

    final double startAngle = obj.startAngle;
    final double endAngle = obj.startAngle + obj.sweepAngle;

    final double x1 = cx + rx * math.cos(startAngle);
    final double y1 = cy + ry * math.sin(startAngle);
    final double x2 = cx + rx * math.cos(endAngle);
    final double y2 = cy + ry * math.sin(endAngle);

    final int largeArcFlag = obj.sweepAngle.abs() > math.pi ? 1 : 0;
    final int sweepFlag = obj.sweepAngle >= 0 ? 1 : 0;

    final pathData = StringBuffer();
    if (obj.useCenter) {
      pathData.write('M ${_fmt(cx)} ${_fmt(cy)} L ${_fmt(x1)} ${_fmt(y1)} ');
    } else {
      pathData.write('M ${_fmt(x1)} ${_fmt(y1)} ');
    }
    pathData.write(
      'A ${_fmt(rx)} ${_fmt(ry)} 0 $largeArcFlag $sweepFlag ${_fmt(x2)} ${_fmt(y2)}',
    );
    if (obj.useCenter) {
      pathData.write(' Z');
    }

    final String styleAttr = _buildStyleAttributes(obj.paintConfig);
    buffer.write(
      '$indent<path id="${_escapeXml(obj.id)}" d="$pathData"$styleAttr />$newline',
    );
  }

  static void _serializeFallbackBounds(
    StringBuffer buffer,
    CanvasObject obj,
    String indent,
    String newline,
  ) {
    final styleAttr = _buildStyleAttributes(obj.paintConfig);
    buffer.write(
      '$indent<rect id="${_escapeXml(obj.id)}" '
      'x="${_fmt(obj.bounds.left)}" y="${_fmt(obj.bounds.top)}" '
      'width="${_fmt(obj.bounds.width)}" height="${_fmt(obj.bounds.height)}"$styleAttr />$newline',
    );
  }

  static String _commandsToSvgPath(List<PathCommand> commands) {
    final sb = StringBuffer();
    for (final c in commands) {
      final v = c.values.map(_fmt).toList();
      switch (c.type) {
        case PathCommandType.moveTo:
          sb.write('M ${v[0]} ${v[1]} ');
          break;
        case PathCommandType.lineTo:
          sb.write('L ${v[0]} ${v[1]} ');
          break;
        case PathCommandType.cubicTo:
          sb.write('C ${v[0]} ${v[1]} ${v[2]} ${v[3]} ${v[4]} ${v[5]} ');
          break;
        case PathCommandType.close:
          sb.write('Z ');
          break;
      }
    }
    return sb.toString().trim();
  }

  static String _pathToSvgPath(Path path) {
    final sb = StringBuffer();
    final metrics = path.computeMetrics();
    const double step = 2.0;

    for (final metric in metrics) {
      if (metric.length == 0) continue;
      final start = metric.getTangentForOffset(0);
      if (start == null) continue;

      sb.write('M ${_fmt(start.position.dx)} ${_fmt(start.position.dy)} ');
      for (double d = step; d < metric.length; d += step) {
        final t = metric.getTangentForOffset(d);
        if (t != null) {
          sb.write('L ${_fmt(t.position.dx)} ${_fmt(t.position.dy)} ');
        }
      }
      final end = metric.getTangentForOffset(metric.length);
      if (end != null) {
        sb.write('L ${_fmt(end.position.dx)} ${_fmt(end.position.dy)} ');
      }
      if (metric.isClosed) {
        sb.write('Z ');
      }
    }
    return sb.toString().trim();
  }

  static String _buildStyleAttributes(PaintConfig config) {
    final sb = StringBuffer();
    final colorHex = _colorToHex(config.color);

    if (config.paintingStyle == PaintingStyle.stroke) {
      sb.write(' fill="none"');
      sb.write(' stroke="$colorHex"');
      sb.write(' stroke-width="${_fmt(config.strokeWidth)}"');
      sb.write(' stroke-linecap="${config.strokeCap.name}"');
      sb.write(' stroke-linejoin="${config.strokeJoin.name}"');
    } else {
      sb.write(' fill="$colorHex"');
      sb.write(' stroke="none"');
    }

    if (config.opacity < 1.0) {
      sb.write(' opacity="${_fmt(config.opacity)}"');
    }

    return sb.toString();
  }

  static String _colorToHex(Color c) {
    final int argb = c.toARGB32();
    final r = ((argb >> 16) & 0xFF).toRadixString(16).padLeft(2, '0');
    final g = ((argb >> 8) & 0xFF).toRadixString(16).padLeft(2, '0');
    final b = (argb & 0xFF).toRadixString(16).padLeft(2, '0');
    return '#$r$g$b'.toUpperCase();
  }

  static String _fmt(double v) {
    String s = v.toStringAsFixed(2);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return (s == '-0' || s.isEmpty) ? '0' : s;
  }

  static String _escapeXml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

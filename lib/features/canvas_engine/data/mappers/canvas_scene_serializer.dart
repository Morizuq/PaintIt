import 'dart:convert';
import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_viewport.dart';
import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';
import 'package:paintit/features/canvas_engine/domain/models/path_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

/// Pure serializer and deserializer for converting [CanvasScene]
/// and its geometric primitives to and from versioned JSON payloads.
class CanvasSceneSerializer {
  static const int currentSchemaVersion = 1;

  static String serialize(CanvasScene scene) {
    final Map<String, dynamic> root = {
      'version': currentSchemaVersion,
      'viewport': {
        'x': scene.viewport.position.dx,
        'y': scene.viewport.position.dy,
        'zoom': scene.viewport.zoomScale,
      },
      'groups': scene.groups.map((k, v) => MapEntry(k, v.toList())),
      'groupNames': scene.groupNames,
      'hiddenIds': scene.hiddenIds.toList(),
      'lockedIds': scene.lockedIds.toList(),
      'objects': scene.objects.map(_serializeObject).toList(),
    };
    return jsonEncode(root);
  }

  static CanvasScene? deserialize(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;

      final viewportMap = decoded['viewport'] as Map<String, dynamic>? ?? {};
      final viewport = CanvasViewport(
        position: Offset(
          (viewportMap['x'] as num?)?.toDouble() ?? 0.0,
          (viewportMap['y'] as num?)?.toDouble() ?? 0.0,
        ),
        zoomScale: (viewportMap['zoom'] as num?)?.toDouble() ?? 1.0,
      );

      final rawGroups = decoded['groups'] as Map<String, dynamic>? ?? {};
      final Map<String, Set<String>> groups = {};
      for (final entry in rawGroups.entries) {
        if (entry.value is List) {
          groups[entry.key] = Set<String>.from((entry.value as List).map((e) => e.toString()));
        }
      }

      final rawGroupNames = decoded['groupNames'] as Map<String, dynamic>? ?? {};
      final Map<String, String> groupNames = {};
      for (final entry in rawGroupNames.entries) {
        groupNames[entry.key] = entry.value.toString();
      }

      final hiddenIds = Set<String>.from(
        (decoded['hiddenIds'] as List? ?? []).map((e) => e.toString()),
      );
      final lockedIds = Set<String>.from(
        (decoded['lockedIds'] as List? ?? []).map((e) => e.toString()),
      );

      final objectsList = decoded['objects'] as List? ?? [];
      final List<CanvasObject> objects = [];
      for (final item in objectsList) {
        if (item is Map<String, dynamic>) {
          final obj = _deserializeObject(item);
          if (obj != null) {
            objects.add(obj);
          }
        }
      }

      return CanvasScene(
        objects: objects,
        viewport: viewport,
        groups: groups,
        groupNames: groupNames,
        hiddenIds: hiddenIds,
        lockedIds: lockedIds,
      );
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> _serializeObject(CanvasObject obj) {
    final Map<String, dynamic> map = {
      'id': obj.id,
      'paintConfig': _serializePaintConfig(obj.paintConfig),
    };

    if (obj is RectangleObject) {
      map['type'] = 'rectangle';
      map['x'] = obj.position.dx;
      map['y'] = obj.position.dy;
      map['width'] = obj.size.width;
      map['height'] = obj.size.height;
    } else if (obj is CircleObject) {
      map['type'] = 'circle';
      map['x'] = obj.position.dx;
      map['y'] = obj.position.dy;
      map['radius'] = obj.radius;
    } else if (obj is LineObject) {
      map['type'] = 'line';
      map['startX'] = obj.position.dx;
      map['startY'] = obj.position.dy;
      map['endX'] = obj.end.dx;
      map['endY'] = obj.end.dy;
    } else if (obj is ArcObject) {
      map['type'] = 'arc';
      map['x'] = obj.position.dx;
      map['y'] = obj.position.dy;
      map['width'] = obj.size.width;
      map['height'] = obj.size.height;
      map['startAngle'] = obj.startAngle;
      map['sweepAngle'] = obj.sweepAngle;
      map['useCenter'] = obj.useCenter;
    } else if (obj is PathObject) {
      map['type'] = 'path';
      map['x'] = obj.position.dx;
      map['y'] = obj.position.dy;
      map['commands'] = obj.commands?.map((c) => {
        'type': c.type.name,
        'values': c.values,
      }).toList();
    }

    return map;
  }

  static CanvasObject? _deserializeObject(Map<String, dynamic> map) {
    final String type = map['type']?.toString() ?? '';
    final String id = map['id']?.toString() ?? '';
    if (id.isEmpty) return null;

    final PaintConfig paintConfig = _deserializePaintConfig(
      map['paintConfig'] as Map<String, dynamic>?,
    );

    switch (type) {
      case 'rectangle':
        return RectangleObject(
          id: id,
          position: Offset(
            (map['x'] as num?)?.toDouble() ?? 0.0,
            (map['y'] as num?)?.toDouble() ?? 0.0,
          ),
          size: Size(
            (map['width'] as num?)?.toDouble() ?? 100.0,
            (map['height'] as num?)?.toDouble() ?? 100.0,
          ),
          paintConfig: paintConfig,
        );
      case 'circle':
        return CircleObject(
          id: id,
          position: Offset(
            (map['x'] as num?)?.toDouble() ?? 0.0,
            (map['y'] as num?)?.toDouble() ?? 0.0,
          ),
          radius: (map['radius'] as num?)?.toDouble() ?? 40.0,
          paintConfig: paintConfig,
        );
      case 'line':
        return LineObject(
          id: id,
          position: Offset(
            (map['startX'] as num?)?.toDouble() ?? 0.0,
            (map['startY'] as num?)?.toDouble() ?? 0.0,
          ),
          end: Offset(
            (map['endX'] as num?)?.toDouble() ?? 0.0,
            (map['endY'] as num?)?.toDouble() ?? 0.0,
          ),
          paintConfig: paintConfig,
        );
      case 'arc':
        return ArcObject(
          id: id,
          position: Offset(
            (map['x'] as num?)?.toDouble() ?? 0.0,
            (map['y'] as num?)?.toDouble() ?? 0.0,
          ),
          size: Size(
            (map['width'] as num?)?.toDouble() ?? 100.0,
            (map['height'] as num?)?.toDouble() ?? 100.0,
          ),
          startAngle: (map['startAngle'] as num?)?.toDouble() ?? 0.0,
          sweepAngle: (map['sweepAngle'] as num?)?.toDouble() ?? 3.14159,
          useCenter: map['useCenter'] as bool? ?? false,
          paintConfig: paintConfig,
        );
      case 'path':
        final rawCommands = map['commands'] as List? ?? [];
        final List<PathCommand> commands = [];
        for (final c in rawCommands) {
          if (c is Map<String, dynamic>) {
            final String cmdType = c['type']?.toString() ?? '';
            final List<double> vals = (c['values'] as List? ?? [])
                .map((v) => (v as num).toDouble())
                .toList();

            switch (cmdType) {
              case 'moveTo':
                if (vals.length >= 2) commands.add(PathCommand.moveTo(vals[0], vals[1]));
                break;
              case 'lineTo':
                if (vals.length >= 2) commands.add(PathCommand.lineTo(vals[0], vals[1]));
                break;
              case 'cubicTo':
                if (vals.length >= 6) {
                  commands.add(PathCommand.cubicTo(
                    vals[0], vals[1], vals[2], vals[3], vals[4], vals[5],
                  ));
                }
                break;
              case 'close':
                commands.add(PathCommand.close());
                break;
            }
          }
        }
        final Path path = PathCommands.toPath(commands);
        return PathObject(
          id: id,
          position: Offset(
            (map['x'] as num?)?.toDouble() ?? 0.0,
            (map['y'] as num?)?.toDouble() ?? 0.0,
          ),
          path: path,
          commands: commands,
          paintConfig: paintConfig,
        );
      default:
        return null;
    }
  }

  static Map<String, dynamic> _serializePaintConfig(PaintConfig config) {
    return {
      'color': config.color.toARGB32(),
      'strokeWidth': config.strokeWidth,
      'paintingStyle': config.paintingStyle.name,
      'strokeCap': config.strokeCap.name,
      'strokeJoin': config.strokeJoin.name,
      'opacity': config.opacity,
    };
  }

  static PaintConfig _deserializePaintConfig(Map<String, dynamic>? map) {
    if (map == null) return const PaintConfig();

    final int colorValue = (map['color'] as num?)?.toInt() ?? 0xFFB9FF66;
    final double strokeWidth = (map['strokeWidth'] as num?)?.toDouble() ?? 2.0;
    final double opacity = (map['opacity'] as num?)?.toDouble() ?? 1.0;

    PaintingStyle style = PaintingStyle.stroke;
    for (final s in PaintingStyle.values) {
      if (s.name == map['paintingStyle']) {
        style = s;
        break;
      }
    }

    StrokeCap cap = StrokeCap.round;
    for (final c in StrokeCap.values) {
      if (c.name == map['strokeCap']) {
        cap = c;
        break;
      }
    }

    StrokeJoin join = StrokeJoin.round;
    for (final j in StrokeJoin.values) {
      if (j.name == map['strokeJoin']) {
        join = j;
        break;
      }
    }

    return PaintConfig(
      color: Color(colorValue),
      strokeWidth: strokeWidth,
      paintingStyle: style,
      strokeCap: cap,
      strokeJoin: join,
      opacity: opacity,
    );
  }
}

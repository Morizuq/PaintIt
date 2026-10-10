import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/arc_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/circle_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/line_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/path_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/primitives/rectangle_object.dart';

/// Pure domain service managing in-memory canvas object clipboard state,
/// deep cloning, ID re-keying, and paste cascade offsets.
class CanvasClipboard {
  static final List<CanvasObject> _buffer = [];
  static int _pasteCount = 0;

  const CanvasClipboard._();

  /// Whether the clipboard currently contains items ready to be pasted.
  static bool get hasData => _buffer.isNotEmpty;

  /// Returns an unmodifiable view of the current clipboard buffer.
  static List<CanvasObject> get buffer => List.unmodifiable(_buffer);

  /// Clears the clipboard buffer and resets the cascade counter.
  static void clear() {
    _buffer.clear();
    _pasteCount = 0;
  }

  /// Copies [objects] into the clipboard buffer and resets the paste count.
  static void copy(List<CanvasObject> objects) {
    _buffer.clear();
    _buffer.addAll(objects);
    _pasteCount = 0;
  }

  /// Pastes the clipboard contents, offsetting each item by (+20, +20) * pasteCount
  /// to provide clear visual separation from the originals.
  static List<CanvasObject> paste({Offset defaultOffset = const Offset(20.0, 20.0)}) {
    if (_buffer.isEmpty) return const [];
    _pasteCount++;

    final Offset cascadeOffset = defaultOffset * _pasteCount.toDouble();
    return _cloneObjects(_buffer, cascadeOffset);
  }

  /// Duplicates [objects] immediately with [offset] without overwriting
  /// the active clipboard buffer (Cmd/Ctrl + D).
  static List<CanvasObject> duplicate(
    List<CanvasObject> objects, {
    Offset offset = const Offset(20.0, 20.0),
  }) {
    return _cloneObjects(objects, offset);
  }

  static List<CanvasObject> _cloneObjects(List<CanvasObject> items, Offset offset) {
    final int timestamp = DateTime.now().millisecondsSinceEpoch;

    return items.asMap().entries.map((entry) {
      final int index = entry.key;
      final CanvasObject original = entry.value;
      final String uniqueId = '${original.id}_copy_${timestamp}_$index';

      return _cloneSingle(original, uniqueId, offset);
    }).toList();
  }

  static CanvasObject _cloneSingle(CanvasObject obj, String newId, Offset offset) {
    if (obj is RectangleObject) {
      return obj.copyWith(id: newId, position: obj.position + offset);
    } else if (obj is CircleObject) {
      return obj.copyWith(id: newId, position: obj.position + offset);
    } else if (obj is LineObject) {
      return obj.copyWith(
        id: newId,
        position: obj.position + offset,
        end: obj.end + offset,
      );
    } else if (obj is ArcObject) {
      return obj.copyWith(id: newId, position: obj.position + offset);
    } else if (obj is PathObject) {
      return obj.copyWith(
        id: newId,
        position: obj.position + offset,
        path: obj.path.shift(offset),
        commands: obj.commands?.map((c) => c.mapPoints((p) => p + offset)).toList(),
      );
    }
    return obj.copyWithPosition(obj.position + offset);
  }
}

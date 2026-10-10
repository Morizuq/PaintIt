import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';

/// Pure domain service calculating Z-index and visual layering permutations
/// (Painter's Algorithm order) for canvas scenes.
class LayerOrderingEngine {
  const LayerOrderingEngine._();

  /// Moves all selected objects to the top of the layer stack (end of the list),
  /// preserving their relative order among each other.
  static List<CanvasObject> bringToFront(
    List<CanvasObject> objects,
    Set<String> selectedIds,
  ) {
    if (objects.isEmpty || selectedIds.isEmpty) return objects;

    final unselected = objects
        .where((obj) => !selectedIds.contains(obj.id))
        .toList();
    final selected = objects
        .where((obj) => selectedIds.contains(obj.id))
        .toList();

    return [...unselected, ...selected];
  }

  /// Moves all selected objects to the bottom of the layer stack (beginning of the list),
  /// preserving their relative order among each other.
  static List<CanvasObject> sendToBack(
    List<CanvasObject> objects,
    Set<String> selectedIds,
  ) {
    if (objects.isEmpty || selectedIds.isEmpty) return objects;

    final unselected = objects
        .where((obj) => !selectedIds.contains(obj.id))
        .toList();
    final selected = objects
        .where((obj) => selectedIds.contains(obj.id))
        .toList();

    return [...selected, ...unselected];
  }

  /// Shifts each selected object up by one layer position (towards the foreground).
  ///
  /// Iterates from top to bottom so adjacent selected items do not overwrite each other.
  static List<CanvasObject> bringForward(
    List<CanvasObject> objects,
    Set<String> selectedIds,
  ) {
    if (objects.isEmpty || selectedIds.isEmpty) return objects;

    final List<CanvasObject> result = List.of(objects);

    for (int i = result.length - 2; i >= 0; i--) {
      final current = result[i];
      final above = result[i + 1];

      // If current is selected and the element above it is unselected, swap them
      if (selectedIds.contains(current.id) && !selectedIds.contains(above.id)) {
        result[i] = above;
        result[i + 1] = current;
      }
    }

    return result;
  }

  /// Shifts each selected object down by one layer position (towards the background).
  ///
  /// Iterates from bottom to top so adjacent selected items do not overwrite each other.
  static List<CanvasObject> sendBackward(
    List<CanvasObject> objects,
    Set<String> selectedIds,
  ) {
    if (objects.isEmpty || selectedIds.isEmpty) return objects;

    final List<CanvasObject> result = List.of(objects);

    for (int i = 1; i < result.length; i++) {
      final current = result[i];
      final below = result[i - 1];

      // If current is selected and the element below it is unselected, swap them
      if (selectedIds.contains(current.id) && !selectedIds.contains(below.id)) {
        result[i] = below;
        result[i - 1] = current;
      }
    }

    return result;
  }
}

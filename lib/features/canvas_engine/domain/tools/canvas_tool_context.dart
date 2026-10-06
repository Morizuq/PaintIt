import 'dart:ui';

import 'package:paintit/features/canvas_engine/domain/commands/canvas_command.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_object.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Contract providing tools with the capabilities they need to inspect and
/// mutate the canvas environment without coupling them to specific UI controllers.
abstract class CanvasToolContext {
  /// The current state of the canvas scene (objects, selection, viewport).
  CanvasScene get currentScene;

  /// Dispatches an undoable [command] to mutate the scene via command history.
  void executeCommand(CanvasCommand command);

  /// Sets or updates a transient draft object rendered during an active gesture
  /// (e.g., drawing preview before pointer release). Passing null clears the draft.
  void setDraftObject(CanvasObject? draft);

  /// Sets or updates multiple transient draft objects during an active gesture
  /// (e.g., moving multiple selected layers together). Passing null clears drafts.
  void setDraftObjects(List<CanvasObject>? drafts) {
    setDraftObject(drafts?.isNotEmpty == true ? drafts!.first : null);
  }

  /// Sets or updates a transient marquee selection rectangle. Passing null clears the marquee.
  void setMarqueeRect(Rect? rect) {}

  /// Updates the currently selected object IDs in the scene.
  void setSelectedIds(Set<String> selectedIds);
}

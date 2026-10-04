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

  /// Updates the currently selected object IDs in the scene.
  void setSelectedIds(Set<String> selectedIds);
}

import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

import 'canvas_command.dart';

/// Manages undo and redo history for canvas commands with a bounded capacity.
class CommandHistory {
  /// The maximum number of undo commands retained in history.
  final int maxCapacity;

  final List<CanvasCommand> _undoStack;
  final List<CanvasCommand> _redoStack;

  CommandHistory({this.maxCapacity = 50})
    : assert(maxCapacity > 0, 'maxCapacity must be strictly positive'),
      _undoStack = [],
      _redoStack = [];

  /// Whether an undo operation can be performed.
  bool get canUndo => _undoStack.isNotEmpty;

  /// Whether a redo operation can be performed.
  bool get canRedo => _redoStack.isNotEmpty;

  /// The current count of commands available to undo.
  int get undoCount => _undoStack.length;

  /// The current count of commands available to redo.
  int get redoCount => _redoStack.length;

  /// Read-only view of the undo stack (most recent command at the end).
  List<CanvasCommand> get undoStack => List.unmodifiable(_undoStack);

  /// Read-only view of the redo stack (next redo command at the end).
  List<CanvasCommand> get redoStack => List.unmodifiable(_redoStack);

  /// Executes a new [command] on [currentScene], pushes it to the undo stack,
  /// bounds the stack size to [maxCapacity], and clears the redo stack.
  CanvasScene execute(CanvasCommand command, CanvasScene currentScene) {
    final CanvasScene newScene = command.execute(currentScene);
    _undoStack.add(command);
    _enforceCapacity();
    _redoStack.clear();
    return newScene;
  }

  /// Reverts the most recent command on the undo stack, pushing it onto the redo stack.
  /// If the undo stack is empty, returns [currentScene] unchanged.
  CanvasScene undo(CanvasScene currentScene) {
    if (!canUndo) return currentScene;

    final CanvasCommand command = _undoStack.removeLast();
    final CanvasScene previousScene = command.undo(currentScene);
    _redoStack.add(command);
    return previousScene;
  }

  /// Re-applies the most recently undone command, pushing it back to the undo stack.
  /// If the redo stack is empty, returns [currentScene] unchanged.
  CanvasScene redo(CanvasScene currentScene) {
    if (!canRedo) return currentScene;

    final CanvasCommand command = _redoStack.removeLast();
    final CanvasScene newScene = command.execute(currentScene);
    _undoStack.add(command);
    _enforceCapacity();
    return newScene;
  }

  /// Clears both undo and redo stacks.
  void clear() {
    _undoStack.clear();
    _redoStack.clear();
  }

  void _enforceCapacity() {
    if (_undoStack.length > maxCapacity) {
      _undoStack.removeRange(0, _undoStack.length - maxCapacity);
    }
  }
}

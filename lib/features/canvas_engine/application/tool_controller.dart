import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/domain/tools/canvas_tool.dart';
import 'package:paintit/features/canvas_engine/domain/tools/select_tool.dart';

/// Riverpod provider for the currently active canvas interaction tool.
final toolControllerProvider = NotifierProvider<ToolController, CanvasTool>(
  ToolController.new,
);

/// Controller managing the active tool strategy for user interactions.
class ToolController extends Notifier<CanvasTool> {
  @override
  CanvasTool build() {
    return SelectTool();
  }

  /// Sets the currently active interaction tool strategy.
  void setTool(CanvasTool tool) {
    state = tool;
  }
}

import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

abstract class CanvasCommand {
  CanvasScene execute(CanvasScene scene);
  CanvasScene undo(CanvasScene scene);
}

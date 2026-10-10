import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Abstract contract for loading, persisting, and resetting canvas scene state.
abstract class CanvasSceneRepository {
  /// Loads the most recent snapshot of the canvas scene from storage.
  /// Returns null if no snapshot exists or if storage is uninitialized.
  Future<CanvasScene?> loadLastScene();

  /// Persists the active canvas scene state snapshot to storage.
  Future<void> saveScene(CanvasScene scene);

  /// Clears the persisted scene snapshot from storage.
  Future<void> clearScene();
}

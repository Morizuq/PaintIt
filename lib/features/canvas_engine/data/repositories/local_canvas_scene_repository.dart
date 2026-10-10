import 'package:shared_preferences/shared_preferences.dart';

import 'package:paintit/features/canvas_engine/data/mappers/canvas_scene_serializer.dart';
import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';
import 'package:paintit/features/canvas_engine/domain/repositories/canvas_scene_repository.dart';

/// Local storage implementation of [CanvasSceneRepository] using [SharedPreferencesAsync]
/// to persist and restore the active scene snapshot across web reloads and sessions.
class LocalCanvasSceneRepository implements CanvasSceneRepository {
  static const String _storageKey = 'paintit_active_scene_snapshot_v1';

  final SharedPreferencesAsync? _customPrefs;

  LocalCanvasSceneRepository({SharedPreferencesAsync? prefs})
    : _customPrefs = prefs;

  SharedPreferencesAsync? get _prefs {
    if (_customPrefs != null) return _customPrefs;
    try {
      return SharedPreferencesAsync();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CanvasScene?> loadLastScene() async {
    try {
      final prefs = _prefs;
      if (prefs == null) return null;
      final jsonString = await prefs.getString(_storageKey);
      if (jsonString == null || jsonString.isEmpty) return null;
      return CanvasSceneSerializer.deserialize(jsonString);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveScene(CanvasScene scene) async {
    try {
      final prefs = _prefs;
      if (prefs == null) return;
      final jsonString = CanvasSceneSerializer.serialize(scene);
      await prefs.setString(_storageKey, jsonString);
    } catch (_) {
      // Silently isolate storage write failures
    }
  }

  @override
  Future<void> clearScene() async {
    try {
      final prefs = _prefs;
      if (prefs == null) return;
      await prefs.remove(_storageKey);
    } catch (_) {
      // Silently isolate storage cleanup failures
    }
  }
}

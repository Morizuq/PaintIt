import 'package:flutter/material.dart';

import 'package:paintit/features/canvas_engine/domain/models/canvas_scene.dart';

/// Renders persistent scene geometry transformed through the viewport matrix.
class ScenePainter extends CustomPainter {
  final CanvasScene scene;
  final Set<String> hiddenObjectIds;

  const ScenePainter({
    required this.scene,
    this.hiddenObjectIds = const {},
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (scene.objects.isEmpty) return;

    canvas.save();
    canvas.translate(scene.viewport.position.dx, scene.viewport.position.dy);
    canvas.scale(scene.viewport.zoomScale);

    for (final object in scene.objects) {
      if (hiddenObjectIds.contains(object.id)) continue;
      object.render(canvas, object.paintConfig);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(ScenePainter oldDelegate) {
    return oldDelegate.scene != scene ||
        oldDelegate.hiddenObjectIds != hiddenObjectIds;
  }
}

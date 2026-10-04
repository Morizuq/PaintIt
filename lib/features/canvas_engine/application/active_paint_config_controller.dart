import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:paintit/features/canvas_engine/domain/models/paint_config.dart';

/// Riverpod provider for the active paint configuration used by shape creation tools and inspector panels.
final activePaintConfigProvider =
    NotifierProvider<ActivePaintConfigNotifier, PaintConfig>(
  ActivePaintConfigNotifier.new,
);

class ActivePaintConfigNotifier extends Notifier<PaintConfig> {
  @override
  PaintConfig build() {
    return const PaintConfig();
  }

  void update(PaintConfig config) {
    state = config;
  }
}

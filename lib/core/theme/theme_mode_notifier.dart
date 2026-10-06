import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(() {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.dark;

  void toggleTheme() {
    // Theme is globally locked to Dark Studio mode.
    state = ThemeMode.dark;
  }

  void setThemeMode(ThemeMode mode) {
    // Theme is globally locked to Dark Studio mode.
    state = ThemeMode.dark;
  }
}

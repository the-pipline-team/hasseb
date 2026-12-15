// lib/providers/theme_provider.dart
//
// Owner: P1 — Core and Data (task P1-T5). Built by P2 with P1's approval.
//
// CONTRACT
//   themeProvider : Provider<ThemeMode>   (P3's MaterialApp.themeMode)
// A VIEW of AppSettings.themeMode (TASKS.md: no separate stored theme).
// ThemeMode.system while settings are loading or failed. Changes go through
// settingsProvider.notifier.setThemeMode(...). Rebuilds only when the
// theme value changes, not on budget or allowance edits.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../models/app_settings.dart';
import 'settings_provider.dart';

final themeProvider = Provider<ThemeMode>((ref) {
  final mode = ref.watch(settingsProvider.select((s) => s.value?.themeMode));
  return switch (mode) {
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.system || null => ThemeMode.system,
  };
});

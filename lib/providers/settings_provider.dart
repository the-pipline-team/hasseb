// lib/providers/settings_provider.dart
//
// Owner: P1 — Core and Data (task P1-T5). Built by P2 with P1's approval
// (notes/p2/p1-implementation-map.md); P1 reviews before merge.
//
// CONTRACT
//   settingsProvider : AsyncNotifierProvider<SettingsNotifier, AppSettings>
//     loading → settings are being read from storage
//     data    → the saved AppSettings (AppSettings.initial() on first launch:
//               isOnboarded false → P3's guard opens onboarding)
//     error   → AppException(storageRead); startup shows Retry
//   actions (each returns a Future, throws AppException, changes NOTHING on
//   failure):
//     completeOnboarding(monthlyBudget:, allowanceDay:)   P4 onboarding
//     updateBudget(double) · updateAllowanceDay(int)      P6 Settings
//     setThemeMode(AppThemeMode)                          P6 Settings
//     load()                                              re-read storage
//   errors: invalidData (budget ≤ 0 after onboarding, allowance day not
//   1–28: the AppSettings constructor decides), storageRead/storageWrite.
//
// RULES (map v2)
// - Disk is the truth: build() and load() read storage, never a snapshot,
//   so a reload can never bring back old values a later save would write.
// - Every read and change runs through one queue, starting from what is on
//   disk now ([_saved]); the state is set only after storage succeeded.
// - After a failed save, settings are read again, so the state equals disk
//   even if the platform failed after persisting.
// - No automatic retry (storage_provider.dart).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/app_exception.dart';
import '../models/app_settings.dart';
import '../services/storage_service.dart';
import 'serial_queue.dart';
import 'storage_provider.dart';

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
  retry: noRetry,
);

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  final SerialQueue _queue = SerialQueue();
  StorageService? _storage;

  /// What storage holds now, as last read or written in the queue. `null`
  /// while unknown (not loaded, or a read failed): changes are refused.
  AppSettings? _saved;

  List<AppException> _warnings = const [];

  /// Problems found when the settings were last read (damaged settings were
  /// backed up and the defaults used). Shown once by startup.
  List<AppException> get loadWarnings => _warnings;

  /// Called by startup after the warnings were shown and backups deleted.
  void clearLoadWarnings() => _warnings = const [];

  @override
  Future<AppSettings> build() async {
    final storage = await ref.watch(storageProvider.future);
    return _queue.run(() => _read(storage));
  }

  Future<AppSettings> _read(StorageService storage) async {
    _storage = storage;
    _saved = null;
    final result = await storage.loadSettings();
    _warnings = List.unmodifiable(result.warnings);
    return _saved = result.value;
  }

  /// Reads the settings from storage again.
  Future<void> load() async {
    ref.invalidateSelf();
    await future;
  }

  /// Onboarding: saves the budget and allowance day and marks the user as
  /// onboarded (P3's guard then opens Home).
  Future<void> completeOnboarding({
    required double monthlyBudget,
    required int allowanceDay,
  }) => _change(
    (s) => s.copyWith(
      monthlyBudget: monthlyBudget,
      allowanceDay: allowanceDay,
      isOnboarded: true,
    ),
  );

  Future<void> updateBudget(double monthlyBudget) =>
      _change((s) => s.copyWith(monthlyBudget: monthlyBudget));

  Future<void> updateAllowanceDay(int allowanceDay) =>
      _change((s) => s.copyWith(allowanceDay: allowanceDay));

  Future<void> setThemeMode(AppThemeMode themeMode) =>
      _change((s) => s.copyWith(themeMode: themeMode));

  Future<void> setLocale(AppLocale locale) =>
      _change((s) => s.copyWith(locale: locale));

  Future<void> _change(AppSettings Function(AppSettings saved) next) =>
      _queue.run(() async {
        final storage = _storage;
        final saved = _saved;
        if (storage == null || saved == null) {
          throw const AppException(
            AppErrorCode.storageRead,
            'Settings are not loaded',
          );
        }
        final AppSettings updated;
        try {
          updated = next(saved);
        } on ArgumentError catch (error) {
          throw AppException(
            AppErrorCode.invalidData,
            'Invalid settings: ${error.message}',
          );
        }
        try {
          await storage.saveSettings(updated);
        } on AppException {
          await _rereadAfterFailure(storage);
          rethrow;
        }
        _saved = updated;
        if (ref.mounted) state = AsyncData(updated);
      });

  /// After a failed save: what does disk hold now? Usually the old value;
  /// if the platform failed AFTER persisting, the new one. Unreadable →
  /// unknown: changes are refused until load() works.
  Future<void> _rereadAfterFailure(StorageService storage) async {
    try {
      final result = await storage.loadSettings();
      _saved = result.value;
      if (ref.mounted && state.value != result.value) {
        state = AsyncData(result.value);
      }
    } on AppException catch (error, stackTrace) {
      _saved = null;
      if (ref.mounted) state = AsyncError(error, stackTrace);
    }
  }
}

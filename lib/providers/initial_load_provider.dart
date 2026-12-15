// lib/providers/initial_load_provider.dart
//
// Owner: P1 — Core and Data (task P1-T3). Built by P2 with P1's approval
// (notes/p2/p1-implementation-map.md); P1 reviews before merge.
//
// CONTRACT
//   initialLoadProvider : AsyncNotifierProvider<StartupNotifier, StartupState>
//     loading → show the splash / loading screen
//     data    → startup finished; StartupState.warnings (may be empty) are
//               shown ONCE, then acknowledgeWarnings() is called
//     error   → AppException: show Retry → retry()
//   P3's onboarding guard reads settingsProvider (isOnboarded) after this
//   is data.
//
// RULES
// - No automatic retry (see storage_provider.dart).
// - retry() re-creates the StorageService ONLY if opening storage failed.
//   If storage is open, the same instance is kept (one instance per app)
//   and only the data is loaded again.
// - Warnings are not fatal: damaged data was skipped and backed up.
//   acknowledgeWarnings() deletes those backups (they can hold notes of
//   deleted expenses) and empties the list; until then nothing is lost.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/app_exception.dart';
import 'expenses_provider.dart';
import 'settings_provider.dart';
import 'storage_provider.dart';

/// What startup found. Data itself lives in the expense and settings
/// providers, which read storage directly.
class StartupState {
  const StartupState({this.warnings = const []});

  /// Damaged data that was skipped and backed up, an interrupted save that
  /// could not be finished safely, … Show once.
  final List<AppException> warnings;

  bool get hasWarnings => warnings.isNotEmpty;
}

final initialLoadProvider =
    AsyncNotifierProvider<StartupNotifier, StartupState>(
      StartupNotifier.new,
      retry: noRetry,
    );

class StartupNotifier extends AsyncNotifier<StartupState> {
  @override
  Future<StartupState> build() async {
    final storage = await ref.watch(storageProvider.future);
    // Waits for the first successful settings read. selectAsync with a
    // constant: later settings CHANGES (theme, budget) do not rebuild
    // startup (no splash flash); a failed settings read does (Retry).
    // Both load in parallel; startup fails if either does.
    await Future.wait([
      ref.watch(settingsProvider.selectAsync((_) => true)),
      ref.watch(expensesProvider.selectAsync((_) => true)),
    ]);
    return StartupState(
      warnings: List.unmodifiable([
        ...storage.recoveryWarnings,
        ...ref.read(settingsProvider.notifier).loadWarnings,
        ...ref.read(expensesProvider.notifier).loadWarnings,
      ]),
    );
  }

  /// The startup screen's Retry button.
  void retry() {
    if (ref.read(storageProvider).hasError) {
      ref.invalidate(storageProvider); // opening storage failed: open again
    } else {
      // Storage is open: keep the SAME instance, read the data again.
      ref.invalidate(settingsProvider);
      ref.invalidate(expensesProvider);
      ref.invalidateSelf();
    }
  }

  /// Call once the warnings were shown. Deletes the backups of damaged data
  /// and empties the list. Throws [AppException] (storageWrite) if the
  /// backups could not be deleted; the warnings then stay.
  Future<void> acknowledgeWarnings() async {
    final storage = await ref.read(storageProvider.future);
    await storage.clearBackups();
    ref.read(settingsProvider.notifier).clearLoadWarnings();
    ref.read(expensesProvider.notifier).clearLoadWarnings();
    if (ref.mounted) state = const AsyncData(StartupState());
  }
}

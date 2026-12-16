// lib/providers/storage_provider.dart
//
// Owner: P1 — Core and Data (task P1-T3). Built by P2 with P1's approval
// (notes/p2/p1-implementation-map.md); P1 reviews before merge.
//
// CONTRACT
//   storageProvider : FutureProvider<StorageService>
//     loading → storage is being opened (and an interrupted save finished)
//     data    → the ONE StorageService for the whole app
//     error   → AppException(storageRead): the startup screen shows Retry,
//               which calls ref.read(initialLoadProvider.notifier).retry()
//
// RULES (storage contract, audits 6–7)
// - One instance per app: its write queue only orders writes made through
//   that instance. Nothing else may call StorageService.create().
// - Not autoDispose: it lives as long as the app.
// - No automatic retry (noRetry): Riverpod 3 would otherwise re-run a
//   failed StorageService.create() up to 10 times over ~38 s while the user
//   sees a spinner. A failure shows at once; the user taps Retry.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/storage_service.dart';

/// Retry policy for providers whose failure the USER retries. Riverpod 3
/// retries failing providers automatically by default.
Duration? noRetry(int retryCount, Object error) => null;

final storageProvider = FutureProvider<StorageService>(
  (ref) => StorageService.create(),
  retry: noRetry,
);

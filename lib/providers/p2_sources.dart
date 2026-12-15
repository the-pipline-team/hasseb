// lib/providers/p2_sources.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
//
// The two INPUTS every P2 derived provider reads. They exist so P2's
// providers are finished and tested now, without editing P1's files and
// without guessing P1's exact provider types.
//
// CONNECTING P1 (one line each, in THIS file, done by P2 when P1-T3/T4 land):
//   expenseSourceProvider  → return ref.watch(expensesProvider);
//   settingsSourceProvider → return ref.watch(settingsProvider);
// If P1 picks a synchronous Notifier instead of an AsyncNotifier, wrap the
// value: `return AsyncData(ref.watch(expensesProvider));`.
//
// Until then both report a typed "not connected" error rather than loading
// forever, so a screen wired too early shows an error, not a spinner.
// Tests override them with `overrideWithValue(AsyncData(...))`.
//
// WHY AsyncValue: P1 loads from storage at startup (initialLoadProvider).
// Loading and failure must reach the screens (audit 5); every P2 provider
// passes them through unchanged instead of showing a zero budget.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../models/expense.dart';

/// Every stored expense, any month. Source: P1's `expensesProvider`.
final expenseSourceProvider = Provider<AsyncValue<List<Expense>>>(
  (ref) => AsyncError(_notConnected('expensesProvider'), StackTrace.current),
);

/// Budget, allowance day, onboarding. Source: P1's `settingsProvider`.
final settingsSourceProvider = Provider<AsyncValue<AppSettings>>(
  (ref) => AsyncError(_notConnected('settingsProvider'), StackTrace.current),
);

StateError _notConnected(String name) =>
    StateError('P2 source not connected to P1 $name yet');

/// Combines two async inputs: the first error wins, then loading, then
/// [combine] on both values. While P1 reloads with previous data, the old
/// values are used (no flash to a spinner). An exception thrown by
/// [combine] becomes an [AsyncError], never a crash of the provider.
AsyncValue<R> combineAsync<A, B, R>(
  AsyncValue<A> a,
  AsyncValue<B> b,
  R Function(A a, B b) combine,
) {
  if (a.hasError) return AsyncError<R>(a.error!, a.stackTrace!);
  if (b.hasError) return AsyncError<R>(b.error!, b.stackTrace!);
  if (!a.hasValue || !b.hasValue) return AsyncLoading<R>();
  try {
    return AsyncData<R>(combine(a.requireValue, b.requireValue));
  } catch (error, stackTrace) {
    return AsyncError<R>(error, stackTrace);
  }
}

/// One async input mapped through [map], with the same rules as
/// [combineAsync].
AsyncValue<R> mapAsync<A, R>(AsyncValue<A> a, R Function(A a) map) {
  if (a.hasError) return AsyncError<R>(a.error!, a.stackTrace!);
  if (!a.hasValue) return AsyncLoading<R>();
  try {
    return AsyncData<R>(map(a.requireValue));
  } catch (error, stackTrace) {
    return AsyncError<R>(error, stackTrace);
  }
}

// lib/providers/p2_sources.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
//
// The two INPUTS every P2 derived provider reads. They exist so P2's
// providers are finished and tested now, without editing P1's files and
// without guessing P1's exact provider types.
//
// CONNECTED (P1-T4/T5): the inputs are P1's expensesProvider and
// settingsProvider. Tests may still override them with
// `overrideWithValue(AsyncData(...))` to drive P2's providers directly.
//
// WHY AsyncValue: P1 loads from storage at startup (initialLoadProvider).
// Loading and failure must reach the screens (audit 5); every P2 provider
// passes them through unchanged instead of showing a zero budget.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../models/expense.dart';
import 'expenses_provider.dart';
import 'settings_provider.dart';

/// Every stored expense, any month. Source: P1's `expensesProvider`.
final expenseSourceProvider = Provider<AsyncValue<List<Expense>>>(
  (ref) => ref.watch(expensesProvider),
);

/// Budget, allowance day, onboarding. Source: P1's `settingsProvider`.
final settingsSourceProvider = Provider<AsyncValue<AppSettings>>(
  (ref) => ref.watch(settingsProvider),
);

/// Combines two async inputs: a settled error wins, then loading (including a
/// Riverpod 3 retry-after-error where both `isLoading` and `hasError` are true),
/// then [combine] on both values. While P1 reloads with previous data and no
/// error, the old values are used (no flash to a spinner). An exception thrown
/// by [combine] becomes an [AsyncError], never a crash of the provider.
AsyncValue<R> combineAsync<A, B, R>(
  AsyncValue<A> a,
  AsyncValue<B> b,
  R Function(A a, B b) combine,
) {
  final aReloadingError = a.isLoading && a.hasError;
  final bReloadingError = b.isLoading && b.hasError;
  if (!aReloadingError && a.hasError) {
    return AsyncError<R>(a.error!, a.stackTrace!);
  }
  if (!bReloadingError && b.hasError) {
    return AsyncError<R>(b.error!, b.stackTrace!);
  }
  if (aReloadingError || bReloadingError || !a.hasValue || !b.hasValue) {
    return AsyncLoading<R>();
  }
  try {
    return AsyncData<R>(combine(a.requireValue, b.requireValue));
  } catch (error, stackTrace) {
    return AsyncError<R>(error, stackTrace);
  }
}

/// One async input mapped through [map], with the same rules as
/// [combineAsync].
AsyncValue<R> mapAsync<A, R>(AsyncValue<A> a, R Function(A a) map) {
  if (a.isLoading && (!a.hasValue || a.hasError)) return AsyncLoading<R>();
  if (a.hasError) return AsyncError<R>(a.error!, a.stackTrace!);
  if (!a.hasValue) return AsyncLoading<R>();
  try {
    return AsyncData<R>(map(a.requireValue));
  } catch (error, stackTrace) {
    return AsyncError<R>(error, stackTrace);
  }
}

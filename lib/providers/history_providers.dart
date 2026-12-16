// lib/providers/history_providers.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// Used by: P5's History page, with historyFilterProvider for the controls.
//
// PROPOSED CONTRACT (TASKS.md Day 1 lock: needs team approval):
//   historyMonthProvider     Provider<AsyncValue<HistoryMonth>>
//   filteredExpensesProvider Provider<AsyncValue<ExpensePage>>
//     ExpensePage { items (newest first), totalMatches, hasMore }
// Load more: ref.read(historyFilterProvider.notifier).loadMore().
// Loading and errors pass through from P1 (expenseSourceProvider).
//
// TWO STEPS, for speed (audit 5):
//   historyMonthProvider: the heavy part (duplicates, month filter, sort,
//     search normalization). Rebuilt ONLY when the expenses or the selected
//     year/month change, never on a keystroke, category tap or page.
//   filteredExpensesProvider: cheap scan of the prepared month, per
//     search / category / page change.
// P5 should still debounce the search field (~250 ms).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/history_filter.dart';
import 'history_filter_provider.dart';
import 'p2_sources.dart';

final historyMonthProvider = Provider<AsyncValue<HistoryMonth>>((ref) {
  final (year, month) = ref.watch(
    historyFilterProvider.select((f) => (f.year, f.month)),
  );
  return mapAsync(
    ref.watch(expenseSourceProvider),
    (expenses) => HistoryMonth.of(expenses, year, month),
  );
});

final filteredExpensesProvider = Provider<AsyncValue<ExpensePage>>((ref) {
  final filter = ref.watch(historyFilterProvider);
  return mapAsync(
    ref.watch(historyMonthProvider),
    (prepared) => filterMonth(prepared, filter),
  );
});

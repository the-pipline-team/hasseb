// lib/providers/history_providers.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// BLOCKED on P1-T4: expensesProvider is still a TODO stub.
// Ready now: historyFilterProvider (history_filter_provider.dart) and the
// tested logic in lib/logic/history_filter.dart. Wiring once P1 lands:
//
//   historyMonthProvider     → HistoryMonth.of(
//                                 ref.watch(expensesProvider),
//                                 year, month)
//       where (year, month) = ref.watch(historyFilterProvider
//                                 .select((f) => (f.year, f.month)))
//       → recomputed ONLY when the expenses or the month change, not on
//         every keystroke (the heavy part: duplicates, sort, normalize).
//   filteredExpensesProvider → filterMonth(
//                                 ref.watch(historyMonthProvider),
//                                 ref.watch(historyFilterProvider))
//       → cheap per keystroke / category / "load more".
//   returns ExpensePage { items (newest first), totalMatches, hasMore };
//   P5 should still debounce the search field (~250 ms).
//   P5 calls ref.read(historyFilterProvider.notifier).loadMore().

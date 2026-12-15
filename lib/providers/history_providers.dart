// lib/providers/history_providers.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// BLOCKED on P1-T4: expensesProvider is still a TODO stub.
// Ready now: historyFilterProvider (history_filter_provider.dart) and the
// tested logic in lib/logic/history_filter.dart. Wiring once P1 lands:
//
//   filteredExpensesProvider → filterExpenses(
//                                 ref.watch(expensesProvider),
//                                 ref.watch(historyFilterProvider))
//   returns ExpensePage { items (newest first), totalMatches, hasMore };
//   P5 calls ref.read(historyFilterProvider.notifier).loadMore().

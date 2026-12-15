// lib/providers/statistics_providers.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// BLOCKED on P1-T4: expensesProvider is still a TODO stub.
// Ready now: the tested logic in lib/logic/category_totals.dart.
// Wiring once P1 lands (selected month from P6's month selector):
//
//   categoryTotalsProvider(year, month) → calculateCategoryTotals(
//                                            ref.watch(expensesProvider),
//                                            year: year, month: month)
//   returns CategoryTotals { totals (every category, 0 if unused), total,
//   percentOf(c), topCategory (null when empty), nonZeroSorted }.

// lib/providers/daily_limit_providers.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// BLOCKED on P1-T3/T4/T5: expensesProvider and settingsProvider are still
// TODO stubs, and TASKS.md forbids implementing against unapproved contracts.
// The logic is DONE and tested; wiring is a few lines once P1 lands:
//
//   cycleSpentProvider     → calculateDailyLimit(...).cycleSpent
//   daysLeftProvider       → daysLeftInCycle(today, settings.allowanceDay)
//   dailyLimitProvider     → calculateDailyLimit(
//                               monthlyBudget: settings.monthlyBudget,
//                               allowanceDay: settings.allowanceDay,
//                               expenses: ref.watch(expensesProvider),
//                               today: ref.watch(todayProvider))
//   todayExpensesProvider  → todayExpenses(expenses, ref.watch(todayProvider))
//
// READY NOW: todayProvider (today_provider.dart), the one shared "today"
// that moves at local midnight and on resume (P3 calls refresh() on
// AppLifecycleState.resumed). cycleSpent and daysLeft should be read from
// the ONE dailyLimitProvider result (review round 2), not recomputed.
//
// Logic: lib/logic/daily_limit.dart, lib/core/utils/date_cycle_utils.dart,
// lib/logic/history_filter.dart (todayExpenses). Tests: test/logic/.

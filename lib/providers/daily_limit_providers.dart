// lib/providers/daily_limit_providers.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// Used by: P4's Home (daily limit card, countdown, today's list).
//
// PROPOSED CONTRACT (TASKS.md Day 1 lock: needs team approval):
//   dailyLimitProvider    Provider<AsyncValue<DailyLimit>>
//   cycleSpentProvider    Provider<AsyncValue<double>>   EGP, from dailyLimit
//   daysLeftProvider      Provider<AsyncValue<int>>      counts today
//   todayExpensesProvider Provider<AsyncValue<List<Expense>>> newest first
// Inputs: expenseSourceProvider, settingsSourceProvider (p2_sources.dart)
// and todayProvider. Loading and errors pass through from P1.
//
// cycleSpent comes from the ONE dailyLimit result (review round 2), so the
// card and the countdown can never disagree. daysLeft needs only settings
// and today: adding an expense does not rebuild the countdown.
// Display the fields as they are; never recompute them on a page.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/date_cycle_utils.dart';
import '../logic/daily_limit.dart';
import '../logic/history_filter.dart';
import '../models/expense.dart';
import 'p2_sources.dart';
import 'today_provider.dart';

final dailyLimitProvider = Provider<AsyncValue<DailyLimit>>((ref) {
  final today = ref.watch(todayProvider);
  return combineAsync(
    ref.watch(expenseSourceProvider),
    ref.watch(settingsSourceProvider),
    (expenses, settings) => calculateDailyLimit(
      monthlyBudget: settings.monthlyBudget,
      allowanceDay: settings.allowanceDay,
      expenses: expenses,
      today: today,
    ),
  );
});

final cycleSpentProvider = Provider<AsyncValue<double>>(
  (ref) => mapAsync(ref.watch(dailyLimitProvider), (d) => d.cycleSpent),
);

final daysLeftProvider = Provider<AsyncValue<int>>((ref) {
  final today = ref.watch(todayProvider);
  return mapAsync(
    ref.watch(settingsSourceProvider),
    (settings) => daysLeftInCycle(today, settings.allowanceDay),
  );
});

final todayExpensesProvider = Provider<AsyncValue<List<Expense>>>((ref) {
  final today = ref.watch(todayProvider);
  return mapAsync(
    ref.watch(expenseSourceProvider),
    (expenses) => todayExpenses(expenses, today),
  );
});

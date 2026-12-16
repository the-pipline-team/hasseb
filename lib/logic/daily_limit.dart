// lib/logic/daily_limit.dart
//
// Owner: P2 — Logic and Networking (task P2-T1)
// Used by: P2's dailyLimitProvider (P2-T3), which feeds P4's Home card.
//
// Answers the app's main question: "How much can I spend TODAY?"
//
// THE FORMULA
//   cycleSpent      = expenses in this allowance cycle up to and including today
//                     (a future-dated expense counts only when its day comes)
//   spentToday      = expenses dated today
//   remainingAtDawn = budget - (cycleSpent - spentToday)   money left this morning
//   daysLeft        = days until the next allowance, counting today
//   dailyTarget     = remainingAtDawn / daysLeft           never below 0
//   availableNow    = dailyTarget - spentToday             negative = overspent today
//
// Every amount uses `amountInEgp`, never the original foreign amount.
//
// ROUNDING (audit A9): all sums are done in WHOLE PIASTRES (int), never in
// doubles. Each expense is rounded to piastres once, when it is added up.
// Days before today and today are summed separately, so adding an expense
// today can never move dailyTarget by a piastre. availableNow is the
// displayed target minus the displayed spentToday, so "target - spent today"
// on screen always equals "available". P4: display these fields as they
// are, never recompute them.
// PURE DART: no Flutter or Riverpod imports.

import '../core/utils/date_cycle_utils.dart';
import '../models/expense.dart';
import 'unique_expenses.dart';

/// The result shown on the Home card.
class DailyLimit {
  const DailyLimit({
    required this.cycleSpent,
    required this.spentToday,
    required this.remainingAtDawn,
    required this.remainingInCycle,
    required this.daysLeft,
    required this.dailyTarget,
    required this.availableNow,
  });

  final double cycleSpent;
  final double spentToday;
  final double remainingAtDawn;

  /// Budget minus everything spent this cycle. Negative = over budget.
  final double remainingInCycle;
  final int daysLeft;
  final double dailyTarget;
  final double availableNow;

  bool get isOverBudget => remainingInCycle < 0;

  @override
  String toString() =>
      'DailyLimit(target: $dailyTarget, available: $availableNow, '
      'spentToday: $spentToday, cycleSpent: $cycleSpent, daysLeft: $daysLeft)';
}

/// Calculates today's limit from the budget settings and the expense list.
DailyLimit calculateDailyLimit({
  required double monthlyBudget,
  required int allowanceDay,
  required List<Expense> expenses,
  required DateTime today,
}) {
  var priorPiastres = 0; // this cycle, before today
  var todayPiastres = 0;

  final todayDate = dateOnly(today);
  // One record per ID, before any filtering (same rule on every screen).
  for (final expense in uniqueById(expenses)) {
    if (!isInCycle(expense.date, today, allowanceDay)) continue;
    final day = dateOnly(expense.date);
    if (day.isAfter(todayDate)) continue; // not spent yet
    final piastres = _toPiastres(expense.amountInEgp);
    if (day.isAtSameMomentAs(todayDate)) {
      todayPiastres += piastres;
    } else {
      priorPiastres += piastres;
    }
  }

  final budgetPiastres = _toPiastres(monthlyBudget);
  final daysLeft = daysLeftInCycle(today, allowanceDay);
  final dawnPiastres = budgetPiastres - priorPiastres;
  // Round half up in integers: (2a + b) ~/ 2b == round(a / b) for a, b > 0.
  final targetPiastres = dawnPiastres > 0
      ? (2 * dawnPiastres + daysLeft) ~/ (2 * daysLeft)
      : 0;
  final cyclePiastres = priorPiastres + todayPiastres;

  return DailyLimit(
    cycleSpent: _toEgp(cyclePiastres),
    spentToday: _toEgp(todayPiastres),
    remainingAtDawn: _toEgp(dawnPiastres),
    remainingInCycle: _toEgp(budgetPiastres - cyclePiastres),
    daysLeft: daysLeft,
    dailyTarget: _toEgp(targetPiastres),
    availableNow: _toEgp(targetPiastres - todayPiastres),
  );
}

/// EGP → whole piastres, rounded half away from zero (0.125 → 13).
int _toPiastres(double egp) => (egp * 100).round();

double _toEgp(int piastres) => piastres / 100;

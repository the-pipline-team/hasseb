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
// ROUNDING: dailyTarget is rounded first and availableNow is computed from
// that rounded value, so "target - spent today" on screen always equals
// "available". P4: display these fields as they are, never recompute them.
// PURE DART: no Flutter or Riverpod imports.

import '../core/utils/date_cycle_utils.dart';
import '../models/currency_rate.dart';
import '../models/expense.dart';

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
  var cycleSpent = 0.0;
  var spentToday = 0.0;

  final todayDate = dateOnly(today);
  for (final expense in expenses) {
    if (!isInCycle(expense.date, today, allowanceDay)) continue;
    if (dateOnly(expense.date).isAfter(todayDate)) continue; // not spent yet
    cycleSpent += expense.amountInEgp;
    if (isSameDay(expense.date, today)) spentToday += expense.amountInEgp;
  }

  final daysLeft = daysLeftInCycle(today, allowanceDay);
  final remainingAtDawn = monthlyBudget - (cycleSpent - spentToday);
  final dailyTarget = CurrencyRate.roundMoney(
    remainingAtDawn > 0 ? remainingAtDawn / daysLeft : 0.0,
  );

  return DailyLimit(
    cycleSpent: CurrencyRate.roundMoney(cycleSpent),
    spentToday: CurrencyRate.roundMoney(spentToday),
    remainingAtDawn: CurrencyRate.roundMoney(remainingAtDawn),
    remainingInCycle: CurrencyRate.roundMoney(monthlyBudget - cycleSpent),
    daysLeft: daysLeft,
    dailyTarget: dailyTarget,
    availableNow: CurrencyRate.roundMoney(dailyTarget - spentToday),
  );
}

// test/logic/unique_expenses_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T3 / P2-T5)
// review round 2: duplicate IDs must give the SAME answer on all four
// screens (Home daily limit, Today, History, Statistics), in any order.

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/logic/category_totals.dart';
import 'package:hasseb/logic/daily_limit.dart';
import 'package:hasseb/logic/history_filter.dart';
import 'package:hasseb/logic/unique_expenses.dart';
import 'package:hasseb/models/expense.dart';

Expense lunch(DateTime date) => Expense.egp(
  id: 'lunch',
  title: 'Lunch',
  amount: 35,
  category: ExpenseCategory.food,
  wallet: Wallet.cash,
  date: date,
  savedAt: date,
);

/// What the four March screens show on 1 March 2028.
({double homeSpent, int today, int history, double stats}) screens(
  List<Expense> expenses,
) {
  final day = DateTime(2028, 3, 1);
  return (
    homeSpent: calculateDailyLimit(
      monthlyBudget: 3100,
      allowanceDay: 1,
      expenses: expenses,
      today: day,
    ).spentToday,
    today: todayExpenses(expenses, day).length,
    history: filterExpenses(
      expenses,
      HistoryFilter.forMonthOf(day),
    ).totalMatches,
    stats: calculateCategoryTotals(expenses, year: 2028, month: 3).total,
  );
}

void main() {
  final march = lunch(DateTime(2028, 3, 1));
  final feb = lunch(DateTime(2028, 2, 29));

  test('uniqueById keeps the first record per ID, in order', () {
    expect(uniqueById([march, feb]), [march]);
    expect(uniqueById([feb, march]), [feb]);
  });

  test('two copies of the same March lunch → 35 everywhere, one row', () {
    final s = screens([march, march]);
    expect(s, (homeSpent: 35.0, today: 1, history: 1, stats: 35.0));
  });

  test('March copy first → all four screens show it', () {
    expect(screens([march, feb]), (
      homeSpent: 35.0,
      today: 1,
      history: 1,
      stats: 35.0,
    ));
  });

  test('February copy first → no March screen shows it', () {
    expect(screens([feb, march]), (
      homeSpent: 0.0,
      today: 0,
      history: 0,
      stats: 0.0,
    ));
  });
}

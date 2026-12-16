// lib/logic/category_totals.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// Used by: P2's categoryTotalsProvider, which feeds P6's Statistics page.
//
// Statistics use CALENDAR months (not the allowance cycle) and only
// `amountInEgp`. Sums are done in whole piastres (int), like daily_limit.
//
// PURE DART: no Flutter or Riverpod imports.

import '../enums/category.dart';
import '../models/expense.dart';
import 'unique_expenses.dart';

/// Spending per category for one calendar month.
class CategoryTotals {
  const CategoryTotals({
    required this.year,
    required this.month,
    required this.totals,
    required this.total,
    required this.expenseCount,
  });

  final int year;
  final int month;

  /// EGP per category. Every category is present; unused ones are 0.
  /// Ordered like [ExpenseCategory.values].
  final Map<ExpenseCategory, double> totals;

  /// EGP spent in the month.
  final double total;

  /// How many expenses were counted.
  final int expenseCount;

  bool get isEmpty => expenseCount == 0;

  /// Share of [category] in the month, 0–100, rounded to 1 decimal.
  /// 0 for every category when nothing was spent (never NaN).
  double percentOf(ExpenseCategory category) {
    if (total <= 0) return 0;
    return ((totals[category]! / total) * 1000).roundToDouble() / 10;
  }

  /// The category with the most spending, or `null` when nothing was spent.
  /// Ties go to the category listed first in [ExpenseCategory.values].
  ExpenseCategory? get topCategory {
    ExpenseCategory? top;
    for (final category in ExpenseCategory.values) {
      final value = totals[category]!;
      if (value > 0 && (top == null || value > totals[top]!)) top = category;
    }
    return top;
  }

  /// Categories with spending, largest first (ties in enum order). For the
  /// chart and list on Statistics.
  List<MapEntry<ExpenseCategory, double>> get nonZeroSorted {
    final entries = [
      for (final category in ExpenseCategory.values)
        if (totals[category]! > 0) MapEntry(category, totals[category]!),
    ];
    // List.sort is not stable, so ties are broken by enum index.
    entries.sort((a, b) {
      final byValue = b.value.compareTo(a.value);
      return byValue != 0 ? byValue : a.key.index.compareTo(b.key.index);
    });
    return entries;
  }
}

/// Totals for the calendar month [year]/[month] (local dates). Duplicate
/// IDs: the first record wins, before the month filter (unique_expenses).
CategoryTotals calculateCategoryTotals(
  List<Expense> expenses, {
  required int year,
  required int month,
}) {
  final piastres = {for (final c in ExpenseCategory.values) c: 0};
  var count = 0;
  for (final expense in uniqueById(expenses)) {
    final local = expense.date.toLocal();
    if (local.year != year || local.month != month) continue;
    piastres[expense.category] =
        piastres[expense.category]! + (expense.amountInEgp * 100).round();
    count++;
  }
  final totalPiastres = piastres.values.fold(0, (a, b) => a + b);
  return CategoryTotals(
    year: year,
    month: month,
    totals: Map.unmodifiable({
      for (final entry in piastres.entries) entry.key: entry.value / 100,
    }),
    total: totalPiastres / 100,
    expenseCount: count,
  );
}

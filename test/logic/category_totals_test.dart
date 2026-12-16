// test/logic/category_totals_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T3 / P2-T5)
// Calendar-month statistics, zero totals, piastre sums.

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/logic/category_totals.dart';
import 'package:hasseb/models/expense.dart';

var _n = 0;

Expense exp(
  DateTime date,
  double amount, [
  ExpenseCategory category = ExpenseCategory.food,
  String? id,
]) => Expense.egp(
  id: id ?? 'e${_n++}',
  title: 't',
  amount: amount,
  category: category,
  wallet: Wallet.values.first,
  date: date,
  savedAt: date,
);

CategoryTotals march(List<Expense> e) =>
    calculateCategoryTotals(e, year: 2028, month: 3);

void main() {
  test('shared scenario: Lunch EGP 35 → Food 35, 100%', () {
    final t = march([exp(DateTime(2028, 3, 1), 35)]);
    expect(t.totals[ExpenseCategory.food], 35);
    expect(t.total, 35);
    expect(t.percentOf(ExpenseCategory.food), 100);
    expect(t.topCategory, ExpenseCategory.food);
  });

  test('moved to February → March is empty and February has it', () {
    final lunch = exp(DateTime(2028, 2, 29), 35);
    expect(march([lunch]).isEmpty, isTrue);
    final feb = calculateCategoryTotals([lunch], year: 2028, month: 2);
    expect(feb.totals[ExpenseCategory.food], 35);
  });

  test('zero totals: every category 0, no NaN, no top category', () {
    final t = march([]);
    expect(t.totals.length, ExpenseCategory.values.length);
    expect(t.totals.values.every((v) => v == 0), isTrue);
    expect(t.total, 0);
    for (final c in ExpenseCategory.values) {
      expect(t.percentOf(c), 0);
    }
    expect(t.topCategory, isNull);
    expect(t.nonZeroSorted, isEmpty);
  });

  test('calendar month, not the allowance cycle', () {
    final t = march([
      exp(DateTime(2028, 2, 29, 23, 59), 1),
      exp(DateTime(2028, 3, 1), 2),
      exp(DateTime(2028, 3, 31, 23, 59), 3),
      exp(DateTime(2028, 4, 1), 4),
    ]);
    expect(t.total, 5);
    expect(t.expenseCount, 2);
  });

  test('sums in piastres: 0.1 + 0.2 = 0.3 exactly', () {
    final t = march([
      exp(DateTime(2028, 3, 2), 0.1),
      exp(DateTime(2028, 3, 2), 0.2),
    ]);
    expect(t.total, 0.3);
  });

  test('percentages, sorting and ties', () {
    final t = march([
      exp(DateTime(2028, 3, 2), 50, ExpenseCategory.transport),
      exp(DateTime(2028, 3, 2), 25, ExpenseCategory.food),
      exp(DateTime(2028, 3, 2), 25, ExpenseCategory.bills),
    ]);
    expect(t.percentOf(ExpenseCategory.transport), 50);
    expect(t.percentOf(ExpenseCategory.food), 25);
    expect(t.topCategory, ExpenseCategory.transport);
    expect(t.nonZeroSorted.map((e) => e.key), [
      ExpenseCategory.transport,
      ExpenseCategory.food, // tie with bills: enum order
      ExpenseCategory.bills,
    ]);
  });

  test('a tie for the top goes to the first category in enum order', () {
    final t = march([
      exp(DateTime(2028, 3, 2), 10, ExpenseCategory.bills),
      exp(DateTime(2028, 3, 2), 10, ExpenseCategory.food),
    ]);
    expect(t.topCategory, ExpenseCategory.food);
  });

  test('a duplicated ID is counted once', () {
    final e = exp(DateTime(2028, 3, 2), 10, ExpenseCategory.food, 'dup');
    expect(march([e, e]).total, 10);
  });

  test('foreign expenses count their amountInEgp', () {
    final usd = Expense(
      id: 'usd',
      title: 'book',
      amount: 10,
      currencyCode: 'USD',
      exchangeRate: 54.26,
      amountInEgp: 542.6,
      exchangeRateTimestamp: DateTime.utc(2026, 12, 15),
      category: ExpenseCategory.studyMaterials,
      wallet: Wallet.values.first,
      date: DateTime(2028, 3, 3),
    );
    expect(march([usd]).totals[ExpenseCategory.studyMaterials], 542.6);
  });
}

// test/logic/daily_limit_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T1 / P2-T5)
// Run with:  flutter test test/logic/daily_limit_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/utils/date_cycle_utils.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/logic/daily_limit.dart';
import 'package:hasseb/models/expense.dart';

/// Builds an EGP expense with only the fields these tests care about.
Expense egp(double amount, DateTime date) => Expense.egp(
  id: 'id-$amount-$date',
  title: 'Test',
  amount: amount,
  category: ExpenseCategory.food,
  wallet: Wallet.cash,
  date: date,
  savedAt: date,
);

void main() {
  group('cycle dates', () {
    test('allowance day already reached → cycle starts this month', () {
      expect(cycleStart(DateTime(2028, 3, 20), 15), DateTime(2028, 3, 15));
    });

    test('allowance day not reached yet → cycle started last month', () {
      expect(cycleStart(DateTime(2028, 3, 10), 15), DateTime(2028, 2, 15));
    });

    test('January before allowance day → cycle started in December', () {
      expect(cycleStart(DateTime(2028, 1, 5), 25), DateTime(2027, 12, 25));
      expect(
        nextAllowanceDate(DateTime(2028, 1, 5), 25),
        DateTime(2028, 1, 25),
      );
    });

    test('December after allowance day → next allowance in January', () {
      expect(
        nextAllowanceDate(DateTime(2027, 12, 30), 25),
        DateTime(2028, 1, 25),
      );
    });

    test('days left counts today: 1 March → 31', () {
      expect(daysLeftInCycle(DateTime(2028, 3, 1), 1), 31);
    });

    test('last day of the cycle → 1 day left', () {
      expect(daysLeftInCycle(DateTime(2028, 3, 31), 1), 1);
    });

    test('leap year: February 2028 has 29 days', () {
      expect(daysLeftInCycle(DateTime(2028, 2, 1), 1), 29);
      expect(daysLeftInCycle(DateTime(2027, 2, 1), 1), 28);
    });

    test('time of day does not change the result', () {
      expect(daysLeftInCycle(DateTime(2028, 3, 1, 23, 59), 1), 31);
    });

    test('allowance day 25, today 10 March → cycle 25 Feb – 24 Mar', () {
      final today = DateTime(2028, 3, 10);
      expect(cycleStart(today, 25), DateTime(2028, 2, 25));
      expect(nextAllowanceDate(today, 25), DateTime(2028, 3, 25));
      expect(daysLeftInCycle(today, 25), 15);
      expect(isInCycle(DateTime(2028, 2, 24), today, 25), isFalse);
      expect(isInCycle(DateTime(2028, 2, 25), today, 25), isTrue);
    });

    test('a UTC instant counts on its LOCAL day', () {
      // Built from local times, so this works in every time zone:
      // just after local midnight on 1 March, and just before it on 29 Feb.
      final afterMidnight = DateTime(2028, 3, 1, 0, 30).toUtc();
      final beforeMidnight = DateTime(2028, 2, 29, 23, 30).toUtc();
      expect(dateOnly(afterMidnight), DateTime(2028, 3, 1));
      expect(dateOnly(beforeMidnight), DateTime(2028, 2, 29));
      expect(isInCycle(afterMidnight, DateTime(2028, 3, 1), 1), isTrue);
      expect(isInCycle(beforeMidnight, DateTime(2028, 3, 1), 1), isFalse);
    });

    test('every allowance day 1–28 gives a valid cycle', () {
      for (var day = 1; day <= 28; day++) {
        final today = DateTime(2028, 3, 15);
        final left = daysLeftInCycle(today, day);
        expect(left, inInclusiveRange(1, 31), reason: 'allowance day $day');
        expect(isInCycle(today, today, day), isTrue, reason: 'day $day');
      }
    });
  });

  group('calculateDailyLimit', () {
    final march1 = DateTime(2028, 3, 1);

    DailyLimit calc(List<Expense> expenses, {DateTime? today}) =>
        calculateDailyLimit(
          monthlyBudget: 3100,
          allowanceDay: 1,
          expenses: expenses,
          today: today ?? march1,
        );

    test('shared scenario: EGP 3,100 on 1 March → EGP 100 a day', () {
      final result = calc([]);
      expect(result.daysLeft, 31);
      expect(result.dailyTarget, 100);
      expect(result.availableNow, 100);
    });

    test('shared scenario: Lunch EGP 35 → EGP 65 available', () {
      final result = calc([egp(35, march1)]);
      expect(result.spentToday, 35);
      expect(result.cycleSpent, 35);
      expect(
        result.dailyTarget,
        100,
      ); // today's spending does not lower today's target
      expect(result.availableNow, 65);
    });

    test('yesterday spending lowers today target', () {
      // Spent 400 on 1 March. On 2 March: (3100 - 400) / 30 days = 90.
      final result = calc([egp(400, march1)], today: DateTime(2028, 3, 2));
      expect(result.daysLeft, 30);
      expect(result.remainingAtDawn, 2700);
      expect(result.dailyTarget, 90);
    });

    test('expense from previous cycle is ignored (moved to February)', () {
      final result = calc([egp(35, DateTime(2028, 2, 29))]);
      expect(result.cycleSpent, 0);
      expect(result.availableNow, 100);
    });

    test('expense in next cycle is ignored', () {
      final result = calc([egp(35, DateTime(2028, 4, 1))]);
      expect(result.cycleSpent, 0);
    });

    test('future-dated expense is not counted until its day', () {
      final result = calc([egp(500, DateTime(2028, 3, 20))]);
      expect(result.cycleSpent, 0);
      expect(result.dailyTarget, 100);
    });

    test('allowance day later than today uses last month as cycle start', () {
      final result = calculateDailyLimit(
        monthlyBudget: 1500,
        allowanceDay: 25,
        expenses: [egp(100, DateTime(2028, 2, 26))],
        today: DateTime(2028, 3, 10),
      );
      // (1500 - 100) / 15 days left = 93.33
      expect(result.daysLeft, 15);
      expect(result.cycleSpent, 100);
      expect(result.dailyTarget, 93.33);
    });

    test('over budget → target 0, never negative', () {
      final result = calc([egp(3500, march1)], today: DateTime(2028, 3, 5));
      expect(result.dailyTarget, 0);
      expect(result.isOverBudget, isTrue);
      expect(result.remainingInCycle, -400);
    });

    test('overspent today → available is negative', () {
      final result = calc([egp(150, march1)]);
      expect(result.availableNow, -50);
    });

    test(
      'target - spent today always equals available (one rounding point)',
      () {
        // 200.25 / 2 days = 100.125 → 100.13. 100.13 - 110 = -9.87.
        final result = calculateDailyLimit(
          monthlyBudget: 200.25,
          allowanceDay: 1,
          expenses: [egp(110, DateTime(2028, 3, 30))],
          today: DateTime(2028, 3, 30),
        );
        expect(result.dailyTarget, 100.13);
        expect(result.availableNow, -9.87);
      },
    );

    test('decimals are rounded to piastres', () {
      final result = calc([egp(0.1, march1), egp(0.2, march1)]);
      expect(result.spentToday, 0.3);
    });

    // Security audit #1, A9.
    test('spending today never moves the target by a piastre', () {
      final march30 = DateTime(2028, 3, 30);
      DailyLimit run(List<Expense> today) => calculateDailyLimit(
        monthlyBudget: 200,
        allowanceDay: 1,
        expenses: [egp(100.05, DateTime(2028, 3, 29)), ...today],
        today: march30,
      );
      final before = run([]);
      final after = run([egp(35, march30)]);
      expect(before.dailyTarget, 49.98);
      expect(after.dailyTarget, 49.98);
      expect(after.remainingAtDawn, 99.95);
    });

    test('displayed target - displayed spent == displayed available', () {
      final today = DateTime(2028, 3, 31); // last day → 1 day left
      final result = calculateDailyLimit(
        monthlyBudget: 1,
        allowanceDay: 1,
        expenses: [egp(0.125, today)],
        today: today,
      );
      expect(result.dailyTarget, 1);
      expect(result.spentToday, 0.13);
      expect(result.availableNow, 0.87);
    });
  });
}

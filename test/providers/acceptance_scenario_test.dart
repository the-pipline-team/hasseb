// test/providers/acceptance_scenario_test.dart
//
// TASKS.md "Shared offline acceptance scenario", through the REAL providers
// (P1 storage/settings/expenses → P2 Home/History/Statistics), with no
// source overrides. Only the clock is fixed: 1 March 2028. Restart = a new
// SharedPreferences and ProviderContainer over the same device data.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/providers/daily_limit_providers.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/providers/history_filter_provider.dart';
import 'package:hasseb/providers/history_providers.dart';
import 'package:hasseb/providers/initial_load_provider.dart';
import 'package:hasseb/providers/settings_provider.dart';
import 'package:hasseb/providers/statistics_providers.dart';
import 'package:hasseb/providers/today_provider.dart';

import '../support/failing_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'onboarding → lunch → restart → move to 29 Feb → delete + Undo',
    () async {
      final store = FailingStore();

      Future<ProviderContainer> launch() async {
        useStore(store);
        final c = ProviderContainer.test(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2028, 3, 1, 9)),
            dayTimerProvider.overrideWithValue(
              (_, _) => Timer(Duration.zero, () {}),
            ),
          ],
        );
        await c.read(initialLoadProvider.future);
        return c;
      }

      double available(ProviderContainer c) =>
          c.read(dailyLimitProvider).requireValue.availableNow;
      double foodIn(ProviderContainer c, int year, int month) => c
          .read(categoryTotalsProvider((year, month)))
          .requireValue
          .totals[ExpenseCategory.food]!;

      // 1. Complete onboarding and open Home.
      var c = await launch();
      expect(c.read(settingsProvider).requireValue.isOnboarded, isFalse);
      await c
          .read(settingsProvider.notifier)
          .completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
      var limit = c.read(dailyLimitProvider).requireValue;
      expect((limit.dailyTarget, limit.availableNow), (100.0, 100.0));

      // 2. Add "Lunch" for EGP 35 under Food on 1 March.
      final lunch = Expense.egp(
        id: 'lunch',
        title: 'Lunch',
        amount: 35,
        category: ExpenseCategory.food,
        wallet: Wallet.cash,
        date: DateTime(2028, 3, 1, 13),
        savedAt: DateTime(2028, 3, 1, 13),
      );
      await c.read(expensesProvider.notifier).add(lunch);
      limit = c.read(dailyLimitProvider).requireValue;
      expect((limit.spentToday, limit.availableNow), (35.0, 65.0));
      expect(c.read(filteredExpensesProvider).requireValue.items, [lunch]);
      expect(foodIn(c, 2028, 3), 35);

      // 3. Close and reopen the app.
      c = await launch();
      expect(c.read(settingsProvider).requireValue.isOnboarded, isTrue);
      expect(c.read(expensesProvider).requireValue, [lunch]);
      expect(available(c), 65);

      // 4. Edit Lunch's purchase date to 29 February 2028.
      final moved = lunch.copyWith(date: DateTime(2028, 2, 29, 13));
      await c.read(expensesProvider.notifier).edit(moved);
      expect(c.read(filteredExpensesProvider).requireValue.items, isEmpty);
      expect(foodIn(c, 2028, 3), 0);
      expect(foodIn(c, 2028, 2), 35);
      expect(
        c.read(categoryTotalsProvider((2028, 2))).requireValue.expenseCount,
        1,
      );
      expect(available(c), 100);

      // 5. Delete Lunch from February and tap Undo.
      final deleted = await c.read(expensesProvider.notifier).delete('lunch');
      expect(foodIn(c, 2028, 2), 0);
      expect(await c.read(expensesProvider.notifier).undo(deleted), isTrue);
      expect(foodIn(c, 2028, 2), 35);
      c.read(historyFilterProvider.notifier).showMonth(2028, 2);
      expect(c.read(filteredExpensesProvider).requireValue.items.single, moved);

      // And it all survives one more restart.
      c = await launch();
      expect(c.read(expensesProvider).requireValue, [moved]);
      expect(available(c), 100);
    },
  );

  group('audit 10: Home, History and Statistics during and after recovery', () {
    late FailingStore store;
    late ProviderContainer c;

    Future<ProviderContainer> launch() async {
      useStore(store);
      final container = ProviderContainer.test(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2028, 3, 1, 9)),
          dayTimerProvider.overrideWithValue(
            (_, _) => Timer(Duration.zero, () {}),
          ),
        ],
      );
      await container.read(initialLoadProvider.future);
      return container;
    }

    final lunch = Expense.egp(
      id: 'lunch',
      title: 'Lunch',
      amount: 35,
      category: ExpenseCategory.food,
      wallet: Wallet.cash,
      date: DateTime(2028, 3, 1, 13),
      savedAt: DateTime(2028, 3, 1, 13),
    );

    setUp(() async {
      store = FailingStore();
      c = await launch();
      await c
          .read(settingsProvider.notifier)
          .completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
      await c.read(expensesProvider.notifier).add(lunch);
    });

    AsyncValue<Object?> home() => c.read(dailyLimitProvider);
    AsyncValue<Object?> history() => c.read(filteredExpensesProvider);
    AsyncValue<Object?> stats(int month) =>
        c.read(categoryTotalsProvider((2028, month)));
    double food(int month) => c
        .read(categoryTotalsProvider((2028, month)))
        .requireValue
        .totals[ExpenseCategory.food]!;

    void expectAllErrors() {
      expect(home().hasError, isTrue, reason: 'Home');
      expect(history().hasError, isTrue, reason: 'History');
      expect(stats(3).hasError, isTrue, reason: 'Statistics March');
      expect(stats(2).hasError, isTrue, reason: 'Statistics February');
    }

    test(
      'R9-1 path: refused delete + unreadable storage → every screen '
      'errors (no fake empty month); after recovery 65 / 1 row / 35',
      () async {
        store.refuseRemove.add('expenses_2028_03');
        store.failReadsWhenRemoveRefused = true;
        await expectLater(
          c.read(expensesProvider.notifier).delete('lunch'),
          throwsA(isA<Object>()),
        );
        expectAllErrors();
        store.heal();
        await c.read(expensesProvider.notifier).load();
        expect(c.read(dailyLimitProvider).requireValue.availableNow, 65);
        expect(c.read(filteredExpensesProvider).requireValue.items, [lunch]);
        expect(food(3), 35);
      },
    );

    test('R9-2 path: move whose rollback fails → every screen errors; after '
        'recovery Home 100, March empty / 0, February 35', () async {
      store.refuseSet.addAll({'expenses_2028_02', 'expenses_2028_03'});
      await expectLater(
        c
            .read(expensesProvider.notifier)
            .edit(lunch.copyWith(date: DateTime(2028, 2, 29, 13))),
        throwsA(isA<Object>()),
      );
      expectAllErrors();
      store.heal();
      await c.read(expensesProvider.notifier).load();
      expect(c.read(dailyLimitProvider).requireValue.availableNow, 100);
      expect(c.read(filteredExpensesProvider).requireValue.items, isEmpty);
      expect(food(3), 0);
      expect(food(2), 35);
    });
  });
}

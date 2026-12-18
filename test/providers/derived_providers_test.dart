// test/providers/derived_providers_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T3 / P2-T5)
// The P2 derived providers (Home, History, Statistics) driven through their
// inputs (p2_sources.dart), as P1's providers will drive them.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/logic/history_filter.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/providers/daily_limit_providers.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/providers/history_filter_provider.dart';
import 'package:hasseb/providers/history_providers.dart';
import 'package:hasseb/providers/p2_sources.dart';
import 'package:hasseb/providers/settings_provider.dart';
import 'package:hasseb/providers/today_provider.dart';

import '../support/failing_store.dart';

/// Stands in for P1's providers: a value the test can replace.
class Source<T> extends Notifier<AsyncValue<T>> {
  Source(this.initial);
  final AsyncValue<T> initial;
  @override
  AsyncValue<T> build() => initial;
  void set(AsyncValue<T> value) => state = value;
}

class FakeTimer implements Timer {
  FakeTimer(this.callback);
  final void Function() callback;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
  @override
  bool get isActive => !cancelled;
  @override
  int get tick => 0;
}

Expense egp(
  String id,
  double amount,
  DateTime date, {
  String title = 'Test',
  ExpenseCategory category = ExpenseCategory.food,
}) => Expense.egp(
  id: id,
  title: title,
  amount: amount,
  category: category,
  wallet: Wallet.cash,
  date: date,
  savedAt: date,
);

AppSettings settings({double budget = 3100, int day = 1}) =>
    AppSettings(monthlyBudget: budget, allowanceDay: day, isOnboarded: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late List<FakeTimer> timers;
  late NotifierProvider<Source<List<Expense>>, AsyncValue<List<Expense>>>
  expensesState;
  late NotifierProvider<Source<AppSettings>, AsyncValue<AppSettings>>
  settingsState;
  late ProviderContainer c;

  ProviderContainer make({
    List<Expense> expenses = const [],
    AsyncValue<AppSettings>? initialSettings,
  }) {
    expensesState = NotifierProvider(() => Source(AsyncData(expenses)));
    settingsState = NotifierProvider(
      () => Source(initialSettings ?? AsyncData(settings())),
    );
    return ProviderContainer.test(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        dayTimerProvider.overrideWithValue((_, callback) {
          final t = FakeTimer(callback);
          timers.add(t);
          return t;
        }),
        expenseSourceProvider.overrideWith((ref) => ref.watch(expensesState)),
        settingsSourceProvider.overrideWith((ref) => ref.watch(settingsState)),
      ],
    );
  }

  void setExpenses(List<Expense> list) =>
      c.read(expensesState.notifier).set(AsyncData(list));

  setUp(() {
    now = DateTime(2028, 3, 1, 9);
    timers = [];
  });

  group('TASKS.md acceptance scenario (budget 3100, allowance day 1)', () {
    test('onboarding → lunch on 1 March → moved to 29 February', () {
      c = make();
      var limit = c.read(dailyLimitProvider).requireValue;
      expect((limit.dailyTarget, limit.availableNow), (100.0, 100.0));
      expect(c.read(daysLeftProvider).requireValue, 31);

      final lunch = egp('lunch', 35, DateTime(2028, 3, 1, 13), title: 'Lunch');
      setExpenses([lunch]);
      limit = c.read(dailyLimitProvider).requireValue;
      expect(limit.spentToday, 35);
      expect(limit.availableNow, 65);
      expect(c.read(cycleSpentProvider).requireValue, 35);
      expect(c.read(todayExpensesProvider).requireValue.map((e) => e.id), [
        'lunch',
      ]);
      expect(c.read(filteredExpensesProvider).requireValue.items, [lunch]);

      // Edit: same ID, purchase date moved to 29 February 2028.
      final moved = egp('lunch', 35, DateTime(2028, 2, 29, 13), title: 'Lunch');
      setExpenses([moved]);
      expect(c.read(filteredExpensesProvider).requireValue.items, isEmpty);
      c.read(historyFilterProvider.notifier).previousMonth();
      expect(c.read(filteredExpensesProvider).requireValue.items, [moved]);
      limit = c.read(dailyLimitProvider).requireValue;
      expect((limit.availableNow, limit.cycleSpent), (100.0, 0.0));
      expect(c.read(todayExpensesProvider).requireValue, isEmpty);
    });
  });

  group('loading and errors pass through (audit 5)', () {
    test('real P1 providers, storage cannot be opened → typed error on '
        'every screen, never a zero budget', () async {
      final store = FailingStore()..failReads = true;
      useStore(store);
      final bare = ProviderContainer.test(
        overrides: [clockProvider.overrideWithValue(() => now)],
      );
      await expectLater(
        bare.read(expensesProvider.future),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        bare.read(settingsProvider.future),
        throwsA(isA<AppException>()),
      );
      for (final value in [
        bare.read(dailyLimitProvider),
        bare.read(daysLeftProvider),
        bare.read(filteredExpensesProvider),
      ]) {
        expect(value.error, isA<AppException>());
      }
    });

    test('settings loading → Home loading, History still has data', () {
      c = make(initialSettings: const AsyncLoading());
      expect(c.read(dailyLimitProvider).isLoading, isTrue);
      expect(c.read(cycleSpentProvider).isLoading, isTrue);
      expect(c.read(daysLeftProvider).isLoading, isTrue);
      expect(c.read(filteredExpensesProvider).hasValue, isTrue);

      c.read(settingsState.notifier).set(AsyncData(settings()));
      expect(c.read(dailyLimitProvider).requireValue.dailyTarget, 100);
    });

    test('expense load failure → error on every expense screen', () {
      c = make();
      final failure = Exception('disk');
      c.read(expensesState.notifier).set(AsyncError(failure, StackTrace.empty));
      expect(c.read(dailyLimitProvider).error, same(failure));
      expect(c.read(cycleSpentProvider).error, same(failure));
      expect(c.read(todayExpensesProvider).error, same(failure));
      expect(c.read(filteredExpensesProvider).error, same(failure));
      expect(
        c.read(daysLeftProvider).requireValue,
        31,
        reason: 'the countdown needs no expenses',
      );
    });

    test(
      'combineAsync: first error wins, then loading; a throw is an error',
      () {
        const loading = AsyncLoading<int>();
        final e1 = AsyncError<int>('a', StackTrace.empty);
        final e2 = AsyncError<int>('b', StackTrace.empty);
        int add(int a, int b) => a + b;
        expect(combineAsync(e1, e2, add).error, 'a');
        expect(combineAsync(loading, e2, add).error, 'b');
        expect(
          combineAsync(loading, const AsyncData(1), add).isLoading,
          isTrue,
        );
        expect(
          combineAsync(const AsyncData(1), const AsyncData(2), add).value,
          3,
        );
        final thrown = combineAsync<int, int, int>(
          const AsyncData(1),
          const AsyncData(2),
          (_, _) => throw StateError('x'),
        );
        expect(thrown.error, isA<StateError>());
        expect(mapAsync<int, int>(loading, (v) => v).isLoading, isTrue);
      },
    );

    test('combineAsync and mapAsync transition back to AsyncLoading during Riverpod 3 retry-after-error', () async {
      final retryCompleter = Completer<int>();
      var attempts = 0;
      final failingProvider = FutureProvider<int>((ref) {
        attempts++;
        if (attempts == 1) {
          throw const AppException(AppErrorCode.storageRead, 'Read failed');
        }
        return retryCompleter.future;
      }, retry: (_, _) => null);

      final container = ProviderContainer.test();
      final sub = container.listen(failingProvider, (_, _) {});
      await expectLater(
        container.read(failingProvider.future),
        throwsA(isA<AppException>()),
      );
      expect(sub.read().hasError, isTrue);
      expect(sub.read().isLoading, isFalse);

      // Invalidate after error -> Riverpod 3 keeps hasError: true while isLoading: true.
      container.invalidate(failingProvider);
      final reloading = container.read(failingProvider);
      expect(reloading.isLoading, isTrue);
      expect(reloading.hasError, isTrue);

      final mapped = mapAsync<int, int>(reloading, (v) => v * 2);
      expect(mapped.isLoading, isTrue);
      expect(mapped.hasError, isFalse);

      final combined = combineAsync<int, int, int>(
        reloading,
        const AsyncData<int>(10),
        (a, b) => a + b,
      );
      expect(combined.isLoading, isTrue);
      expect(combined.hasError, isFalse);

      retryCompleter.complete(5);
      await container.read(failingProvider.future);
      expect(
        mapAsync<int, int>(
          container.read(failingProvider),
          (v) => v * 2,
        ).requireValue,
        10,
      );
      expect(
        combineAsync<int, int, int>(
          container.read(failingProvider),
          const AsyncData<int>(10),
          (a, b) => a + b,
        ).requireValue,
        15,
      );
      sub.close();
    });
  });

  group('midnight and resume', () {
    test('the day moves: today list empties, countdown and target update', () {
      now = DateTime(2028, 3, 1, 23);
      c = make(expenses: [egp('lunch', 35, DateTime(2028, 3, 1, 13))]);
      expect(c.read(todayExpensesProvider).requireValue, hasLength(1));
      expect(c.read(daysLeftProvider).requireValue, 31);

      now = DateTime(2028, 3, 2, 0, 0, 1);
      timers.lastWhere((t) => !t.cancelled).callback();

      expect(c.read(todayExpensesProvider).requireValue, isEmpty);
      expect(c.read(daysLeftProvider).requireValue, 30);
      final limit = c.read(dailyLimitProvider).requireValue;
      expect(limit.spentToday, 0);
      expect(limit.dailyTarget, 102.17, reason: '(3100 - 35) / 30');
    });

    test('History keeps the month the user picked across midnight', () {
      now = DateTime(2028, 3, 31, 23);
      c = make();
      c.read(historyFilterProvider.notifier).showMonth(2028, 1);
      now = DateTime(2028, 4, 1, 0, 0, 1);
      c.read(todayProvider.notifier).refresh();
      expect(c.read(historyMonthProvider).requireValue.month, 1);
    });
  });

  group('History pagination and preparation', () {
    List<Expense> marchExpenses(int n) => [
      for (var i = 0; i < n; i++)
        egp('e$i', 10, DateTime(2028, 3, 1 + i % 28, 8 + i % 12)),
    ];

    for (final (n, pages) in [
      (30, [(30, false)]),
      (31, [(30, true), (31, false)]),
      (61, [(30, true), (60, true), (61, false)]),
    ]) {
      test('$n records → $pages', () {
        c = make(expenses: marchExpenses(n));
        for (final (i, (shown, more)) in pages.indexed) {
          if (i > 0) c.read(historyFilterProvider.notifier).loadMore();
          final page = c.read(filteredExpensesProvider).requireValue;
          expect(
            (page.items.length, page.hasMore, page.totalMatches),
            (shown, more, n),
          );
        }
      });
    }

    test('search, category and page reuse the prepared month', () {
      c = make(expenses: marchExpenses(40));
      final prepared = c.read(historyMonthProvider).requireValue;
      final n = c.read(historyFilterProvider.notifier);
      n.loadMore();
      expect(
        c.read(filteredExpensesProvider).requireValue.items,
        hasLength(40),
      );
      n.search('test');
      n.selectCategory(ExpenseCategory.food);
      expect(c.read(filteredExpensesProvider).requireValue.totalMatches, 40);
      expect(c.read(historyMonthProvider).requireValue, same(prepared));
    });

    test('a month change or an edit rebuilds the prepared month', () {
      c = make(expenses: marchExpenses(3));
      final first = c.read(historyMonthProvider).requireValue;
      setExpenses(marchExpenses(4));
      final second = c.read(historyMonthProvider).requireValue;
      expect(second, isNot(same(first)));
      expect(second.items, hasLength(4));
      c.read(historyFilterProvider.notifier).nextMonth();
      final april = c.read(historyMonthProvider).requireValue;
      expect((april.month, april.items.length), (4, 0));
      expect(c.read(filteredExpensesProvider).requireValue.items, isEmpty);
    });

    test('search matches Arabic spelling variants through the provider', () {
      c = make(
        expenses: [
          egp('a', 20, DateTime(2028, 3, 2), title: 'قهوة'),
          egp('b', 30, DateTime(2028, 3, 3), title: 'Uber'),
        ],
      );
      c.read(historyFilterProvider.notifier).search('قهوه');
      expect(
        c.read(filteredExpensesProvider).requireValue.items.map((e) => e.id),
        ['a'],
      );
    });
  });

  group('consistency', () {
    test('a duplicated ID counts once on Home and History', () {
      final lunch = egp('lunch', 35, DateTime(2028, 3, 1, 13));
      c = make(expenses: [lunch, lunch]);
      expect(c.read(dailyLimitProvider).requireValue.spentToday, 35);
      expect(c.read(todayExpensesProvider).requireValue, hasLength(1));
      expect(c.read(filteredExpensesProvider).requireValue.totalMatches, 1);
    });

    test('delete then Undo returns every screen to the same values', () {
      final lunch = egp('lunch', 35, DateTime(2028, 3, 1, 13));
      final taxi = egp(
        'taxi',
        50,
        DateTime(2028, 3, 1, 8),
        category: ExpenseCategory.transport,
      );
      c = make(expenses: [lunch, taxi]);
      ExpensePage page() => c.read(filteredExpensesProvider).requireValue;
      double available() =>
          c.read(dailyLimitProvider).requireValue.availableNow;
      expect(available(), 15);

      setExpenses([taxi]);
      expect(available(), 50);
      expect(page().items, [taxi]);

      setExpenses([lunch, taxi]);
      expect(available(), 15);
      expect(page().items, [lunch, taxi]);
    });

    test('adding an expense does not rebuild the countdown', () {
      c = make();
      var notified = 0;
      c.listen(daysLeftProvider, (_, _) => notified++);
      var spentChanges = 0;
      c.listen(cycleSpentProvider, (_, _) => spentChanges++);
      setExpenses([egp('x', 5, DateTime(2028, 3, 1, 10))]);
      // Providers rebuild lazily: read both so any change is computed.
      expect(c.read(cycleSpentProvider).requireValue, 5);
      expect(c.read(daysLeftProvider).requireValue, 31);
      expect(spentChanges, 1);
      expect(notified, 0);
    });

    test('a future-dated expense counts only when its day comes', () {
      c = make(expenses: [egp('trip', 200, DateTime(2028, 3, 5))]);
      expect(c.read(cycleSpentProvider).requireValue, 0);
    });
  });
}

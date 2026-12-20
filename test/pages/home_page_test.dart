import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/pages/expenses/expense_details_page.dart';
import 'package:hasseb/pages/home/home_page.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/providers/initial_load_provider.dart';
import 'package:hasseb/providers/settings_provider.dart';
import 'package:hasseb/providers/today_provider.dart';
import 'package:hasseb/router.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/allowance_countdown.dart';
import 'package:hasseb/widgets/atmospheric_background.dart';
import 'package:hasseb/widgets/daily_limit_card.dart';
import 'package:hasseb/widgets/expense_row.dart';
import 'package:hasseb/widgets/quick_add_field.dart';
import 'package:hasseb/widgets/state_widgets.dart';
import 'package:material_ui/material_ui.dart';

final DateTime _fixedNow = DateTime(2026, 12, 17, 14, 30);

class _FakeSettingsNotifier extends SettingsNotifier {
  _FakeSettingsNotifier(this._initial);

  final AppSettings _initial;
  int loadCalls = 0;

  @override
  Future<AppSettings> build() async => _initial;

  @override
  Future<void> load() async {
    loadCalls++;
    await super.load();
  }
}

class _LoadingExpensesNotifier extends ExpensesNotifier {
  @override
  Future<List<Expense>> build() => Completer<List<Expense>>().future;
}

class _FakeExpensesNotifier extends ExpensesNotifier {
  _FakeExpensesNotifier(this._items, {this.errorToThrow});

  List<Expense> _items;
  final Object? errorToThrow;
  Object? loadError;
  int loadCalls = 0;
  Completer<void>? deleteGate;
  final List<Expense> added = <Expense>[];
  final List<String> deletedIds = <String>[];
  final List<Expense> undone = <Expense>[];

  @override
  Future<List<Expense>> build() async {
    if (errorToThrow != null) throw errorToThrow!;
    return List<Expense>.unmodifiable(_items);
  }

  @override
  Future<void> load() async {
    loadCalls++;
    if (loadError != null) throw loadError!;
    await super.load();
  }

  @override
  Future<void> add(Expense expense) async {
    added.add(expense);
    _items = <Expense>[..._items, expense];
    state = AsyncData<List<Expense>>(List<Expense>.unmodifiable(_items));
  }

  @override
  Future<Expense> delete(String id) async {
    deletedIds.add(id);
    final gate = deleteGate;
    if (gate != null) await gate.future;
    final removed = _items.firstWhere((e) => e.id == id);
    _items = <Expense>[
      for (final e in _items)
        if (e.id != id) e,
    ];
    state = AsyncData<List<Expense>>(List<Expense>.unmodifiable(_items));
    return removed;
  }

  @override
  Future<bool> undo(Expense deleted) async {
    undone.add(deleted);
    if (_items.any((e) => e.id == deleted.id)) return false;
    _items = <Expense>[..._items, deleted];
    state = AsyncData<List<Expense>>(List<Expense>.unmodifiable(_items));
    return true;
  }
}

class _RetryableExpensesNotifier extends ExpensesNotifier {
  int buildCalls = 0;
  Completer<List<Expense>>? nextLoad;

  @override
  Future<List<Expense>> build() {
    buildCalls++;
    if (buildCalls == 1) {
      return Future<List<Expense>>.error(
        const AppException(AppErrorCode.storageRead, 'Read failed'),
      );
    }
    return (nextLoad ??= Completer<List<Expense>>()).future;
  }
}

class _FakeStartupNotifier extends StartupNotifier {
  _FakeStartupNotifier({this.warnings = const <AppException>[]});

  final List<AppException> warnings;
  int acknowledgeCalls = 0;

  @override
  Future<StartupState> build() async => StartupState(warnings: warnings);

  @override
  Future<void> acknowledgeWarnings() async {
    acknowledgeCalls++;
    state = const AsyncData<StartupState>(StartupState());
  }
}

Widget _buildTestApp({
  required SettingsNotifier settingsNotifier,
  required ExpensesNotifier expensesNotifier,
  StartupNotifier? startupNotifier,
  DateTime Function()? clock,
  ThemeData? theme,
  Locale? locale,
  TextScaler? textScaler,
  GoRouter? router,
}) {
  final effectiveRouter =
      router ??
      GoRouter(
        initialLocation: AppRoutes.home,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: AppRoutes.addExpense,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('AddExpenseScreen'))),
          ),
          GoRoute(
            path: AppRoutes.history,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('HistoryScreen'))),
          ),
          GoRoute(
            path: AppRoutes.settings,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('SettingsScreen'))),
          ),
          GoRoute(
            path: AppRoutes.expenseDetails,
            builder: (context, state) => Scaffold(
              body: Center(
                child: Text('Details:${state.pathParameters['id']}'),
              ),
            ),
          ),
        ],
      );

  return ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(clock ?? () => _fixedNow),
      settingsProvider.overrideWith(() => settingsNotifier),
      expensesProvider.overrideWith(() => expensesNotifier),
      initialLoadProvider.overrideWith(
        () => startupNotifier ?? _FakeStartupNotifier(),
      ),
    ],
    child: MaterialApp.router(
      theme: theme ?? AppTheme.light,
      locale: locale,
      supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: effectiveRouter,
      builder: (context, child) {
        Widget wrapped = AtmosphericBackground(
          child: child ?? const SizedBox.shrink(),
        );
        if (textScaler != null) {
          final data = MediaQuery.of(context);
          wrapped = MediaQuery(
            data: data.copyWith(textScaler: textScaler),
            child: wrapped,
          );
        }
        return wrapped;
      },
    ),
  );
}

void main() {
  testWidgets(
    'renders empty state, daily limit values, formatted date, and allowance countdown',
    (tester) async {
      // Dec 17 with allowance day 20 -> next allowance Dec 20 (3 days left).
      // Budget 3000, prior cycle spent 1500 -> remainingAtDawn 1500 -> dailyTarget 500.
      final priorExpense = Expense.egp(
        id: 'prior-1',
        title: 'Groceries',
        amount: 1500,
        category: ExpenseCategory.food,
        wallet: Wallet.cash,
        date: DateTime(2026, 12, 10, 12, 0),
        savedAt: DateTime(2026, 12, 10, 12, 0),
      );

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 3000,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: _FakeExpensesNotifier(<Expense>[priorExpense]),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Thu, Dec 17'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('used'), findsOneWidget);

      expect(find.byType(DailyLimitCard), findsOneWidget);
      expect(find.byType(AllowanceCountdown), findsOneWidget);
      expect(find.text('On track'), findsOneWidget);
      expect(find.text('EGP 500.00'), findsNWidgets(2)); // available + target
      expect(find.text('EGP 0.00'), findsOneWidget); // spent today
      expect(find.text('EGP 1,500 / 3,000 · 3 days left'), findsOneWidget);
      expect(find.text('Next allowance in 3 days'), findsOneWidget);
      expect(find.text('Dec 20'), findsOneWidget);

      expect(find.text("Today's expenses"), findsOneWidget);
      expect(find.text('No expenses today'), findsOneWidget);
      expect(
        find.text('Log your first expense to keep your daily target accurate.'),
        findsOneWidget,
      );
      expect(find.byType(QuickAddField), findsOneWidget);
    },
  );

  testWidgets(
    'renders populated expenses, supports navigation, and delete + Undo SnackBar',
    (tester) async {
      final todayFood = Expense.egp(
        id: 'exp-1',
        title: 'Morning Coffee',
        amount: 45,
        category: ExpenseCategory.food,
        wallet: Wallet.cash,
        date: DateTime(2026, 12, 17, 9, 15),
        savedAt: DateTime(2026, 12, 17, 9, 15),
      );
      final todayForeign = Expense.foreign(
        id: 'exp-2',
        title: 'Cloud Storage',
        amount: 2,
        rate: CurrencyRate(
          currencyCode: 'USD',
          rate: 50,
          timestamp: DateTime.utc(2026, 12, 17, 8, 0),
        ),
        category: ExpenseCategory.phoneInternet,
        wallet: Wallet.card,
        date: DateTime(2026, 12, 17, 11, 0),
      );

      final expensesNotifier = _FakeExpensesNotifier(<Expense>[
        todayFood,
        todayForeign,
      ]);

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 3000,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: expensesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseRow), findsNWidgets(2));
      expect(find.text('Morning Coffee'), findsOneWidget);
      expect(find.text('Food · 09:15'), findsOneWidget);
      expect(find.text('EGP 45.00'), findsOneWidget);
      expect(find.text('Cloud Storage'), findsOneWidget);
      expect(find.text('Phone & Internet · 11:00'), findsOneWidget);
      expect(find.text('EGP 100.00'), findsOneWidget);
      expect(find.text('USD 2.00'), findsOneWidget);

      // Delete first rendered row (newest first -> Cloud Storage).
      await tester.tap(find.byTooltip('Delete').first);
      await tester.pumpAndSettle();
      expect(expensesNotifier.deletedIds, <String>['exp-2']);
      expect(find.text('Cloud Storage'), findsNothing);
      expect(find.text('Deleted "Cloud Storage"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      // Tap Undo to restore it.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(expensesNotifier.undone.length, 1);
      expect(find.text('Cloud Storage'), findsOneWidget);

      // Scroll back down past the restored row so Morning Coffee is above QuickAddField.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pumpAndSettle();

      // Tap expense row -> navigates to /expenses/:id.
      await tester.tap(find.text('Morning Coffee'));
      await tester.pumpAndSettle();
      expect(find.text('Details:exp-1'), findsOneWidget);
    },
  );

  testWidgets('navigates on Add expense, View all, and Settings taps', (
    tester,
  ) async {
    Future<void> pumpHome() async {
      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 2500,
              allowanceDay: 1,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: _FakeExpensesNotifier(<Expense>[]),
        ),
      );
      await tester.pumpAndSettle();
    }

    // Add expense CTA inside DailyLimitCard.
    await pumpHome();
    await tester.tap(
      find.descendant(
        of: find.byType(DailyLimitCard),
        matching: find.text('Add expense'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('AddExpenseScreen'), findsOneWidget);

    // View all -> History.
    await pumpHome();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View all'));
    await tester.pumpAndSettle();
    expect(find.text('HistoryScreen'), findsOneWidget);

    // Settings button -> Settings.
    await pumpHome();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('SettingsScreen'), findsOneWidget);
  });

  testWidgets(
    'over-budget state shows Over budget badge and negative styling without overflow',
    (tester) async {
      final bigExpense = Expense.egp(
        id: 'over-1',
        title: 'Laptop Repair',
        amount: 3200,
        category: ExpenseCategory.other,
        wallet: Wallet.card,
        date: DateTime(2026, 12, 17, 10, 0),
        savedAt: DateTime(2026, 12, 17, 10, 0),
      );

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 3000,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: _FakeExpensesNotifier(<Expense>[bigExpense]),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Over budget'), findsOneWidget);
      // Daily target is 3000 / 3 = 1000, spent today 3200 -> available -2200.
      expect(find.text('-EGP 2,200.00'), findsOneWidget);
      final heroText = tester.widget<Text>(find.text('-EGP 2,200.00'));
      expect(heroText.style?.color, AppColors.light.coralText);
    },
  );

  testWidgets(
    'caps cycle usage pill at 999%+ when cycleSpent is massively over budget',
    (tester) async {
      final hugeExpense = Expense.egp(
        id: 'over-huge',
        title: 'Car Downpayment',
        amount: 100300,
        category: ExpenseCategory.transport,
        wallet: Wallet.card,
        date: DateTime(2026, 12, 17, 10, 0),
        savedAt: DateTime(2026, 12, 17, 10, 0),
      );

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 5000,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: _FakeExpensesNotifier(<Expense>[hugeExpense]),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('999%+'), findsOneWidget);
      expect(find.text('used'), findsOneWidget);
      expect(find.text('2006%'), findsNothing);
    },
  );

  testWidgets(
    'quick-add saves valid Latin and Arabic inputs and rejects invalid input',
    (tester) async {
      final expensesNotifier = _FakeExpensesNotifier(<Expense>[]);

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 2500,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: expensesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      // Valid English input: 'Koshary 45'.
      await tester.enterText(find.byType(TextField), 'Koshary 45');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();

      expect(expensesNotifier.added.length, 1);
      expect(expensesNotifier.added[0].title, 'Koshary');
      expect(expensesNotifier.added[0].amountInEgp, 45);
      expect(expensesNotifier.added[0].currencyCode, 'EGP');
      expect(expensesNotifier.added[0].category, ExpenseCategory.food);
      expect(find.text('Koshary'), findsOneWidget);

      // Valid Arabic digits input: 'مترو ١٢'.
      await tester.enterText(find.byType(TextField), 'مترو ١٢');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();

      expect(expensesNotifier.added.length, 2);
      expect(expensesNotifier.added[1].title, 'مترو');
      expect(expensesNotifier.added[1].amountInEgp, 12);
      expect(expensesNotifier.added[1].category, ExpenseCategory.transport);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pumpAndSettle();
      expect(find.text('مترو'), findsOneWidget);

      // Valid amount-first input: '45 Koshary'.
      await tester.enterText(find.byType(TextField), '45 Koshary');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      expect(expensesNotifier.added.length, 3);
      expect(expensesNotifier.added[2].title, 'Koshary');
      expect(expensesNotifier.added[2].amountInEgp, 45);

      // Invalid input shows SnackBar, preserves text, and does not add.
      await tester.enterText(find.byType(TextField), 'only words');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();

      expect(expensesNotifier.added.length, 3);
      expect(
        find.text('Enter a title and amount, like "Koshary 45"'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'only words',
      );
    },
  );

  testWidgets(
    'startup warning banner renders when warnings exist and dismisses via acknowledgeWarnings',
    (tester) async {
      final startupNotifier = _FakeStartupNotifier(
        warnings: const <AppException>[
          AppException(
            AppErrorCode.corruptData,
            'One damaged expense was skipped',
          ),
        ],
      );

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 2500,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: _FakeExpensesNotifier(<Expense>[]),
          startupNotifier: startupNotifier,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Some saved data was damaged and could not be loaded.'),
        findsOneWidget,
      );
      expect(find.text('Dismiss'), findsOneWidget);

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();

      expect(startupNotifier.acknowledgeCalls, 1);
      expect(find.text('Dismiss'), findsNothing);
    },
  );

  testWidgets('shows LoadingView while loading', (tester) async {
    await tester.pumpWidget(
      _buildTestApp(
        settingsNotifier: _FakeSettingsNotifier(
          AppSettings(monthlyBudget: 2500, allowanceDay: 20, isOnboarded: true),
        ),
        expensesNotifier: _LoadingExpensesNotifier(),
      ),
    );
    await tester.pump();
    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.text('Calculating your daily target...'), findsOneWidget);
  });

  testWidgets('shows ErrorView on failure', (tester) async {
    await tester.pumpWidget(
      _buildTestApp(
        settingsNotifier: _FakeSettingsNotifier(
          AppSettings(monthlyBudget: 2500, allowanceDay: 20, isOnboarded: true),
        ),
        expensesNotifier: _FakeExpensesNotifier(
          const <Expense>[],
          errorToThrow: const AppException(
            AppErrorCode.storageRead,
            'Read failed',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ErrorView), findsOneWidget);
    expect(find.text('Could not read your saved data.'), findsOneWidget);
  });

  testWidgets(
    'renders with zero overflow at 320px width in both light and dark themes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final sampleExpenses = <Expense>[
        Expense.egp(
          id: 'w-1',
          title: 'Very Long Cafe And Study Supplies Expense Title',
          amount: 125.5,
          category: ExpenseCategory.studyMaterials,
          wallet: Wallet.cash,
          date: DateTime(2026, 12, 17, 13, 45),
          savedAt: DateTime(2026, 12, 17, 13, 45),
        ),
      ];

      for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(
          _buildTestApp(
            theme: theme,
            settingsNotifier: _FakeSettingsNotifier(
              AppSettings(
                monthlyBudget: 2500,
                allowanceDay: 20,
                isOnboarded: true,
              ),
            ),
            expensesNotifier: _FakeExpensesNotifier(sampleExpenses),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(DailyLimitCard), findsOneWidget);
        expect(find.byType(QuickAddField), findsOneWidget);
      }
    },
  );

  testWidgets('ErrorView Retry transitions to LoadingView while reloading', (
    tester,
  ) async {
    final retryNotifier = _RetryableExpensesNotifier();

    await tester.pumpWidget(
      _buildTestApp(
        settingsNotifier: _FakeSettingsNotifier(
          AppSettings(monthlyBudget: 2500, allowanceDay: 20, isOnboarded: true),
        ),
        expensesNotifier: retryNotifier,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ErrorView), findsOneWidget);
    expect(retryNotifier.buildCalls, 1);

    final reloadCompleter = Completer<List<Expense>>();
    retryNotifier.nextLoad = reloadCompleter;

    await tester.tap(find.text('Try again'));
    await tester.pump();

    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.byType(ErrorView), findsNothing);

    reloadCompleter.complete(const <Expense>[]);
    await tester.pumpAndSettle();

    expect(find.byType(DailyLimitCard), findsOneWidget);
    expect(find.byType(LoadingView), findsNothing);
  });

  testWidgets('rapid double-tap delete only invokes delete once', (
    tester,
  ) async {
    final expense = Expense.egp(
      id: 'exp-double',
      title: 'Koshary',
      amount: 45,
      category: ExpenseCategory.food,
      wallet: Wallet.cash,
      date: DateTime(2026, 12, 17, 10, 0),
      savedAt: DateTime(2026, 12, 17, 10, 0),
    );
    final deleteGate = Completer<void>();
    final expensesNotifier = _FakeExpensesNotifier(<Expense>[expense])
      ..deleteGate = deleteGate;

    await tester.pumpWidget(
      _buildTestApp(
        settingsNotifier: _FakeSettingsNotifier(
          AppSettings(monthlyBudget: 3000, allowanceDay: 20, isOnboarded: true),
        ),
        expensesNotifier: expensesNotifier,
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();

    final deleteButton = find.byTooltip('Delete');
    await tester.tap(deleteButton);
    await tester.pump();
    await tester.tap(deleteButton);
    await tester.pump();

    expect(expensesNotifier.deletedIds, <String>['exp-double']);

    deleteGate.complete();
    await tester.pumpAndSettle();

    expect(expensesNotifier.deletedIds, <String>['exp-double']);
    expect(find.text('Deleted "Koshary"'), findsOneWidget);
  });

  testWidgets(
    'Undo on delete SnackBar restores expense after HomePage is unmounted',
    (tester) async {
      final expense = Expense.egp(
        id: 'exp-cross-tab',
        title: 'Mint Tea',
        amount: 25,
        category: ExpenseCategory.food,
        wallet: Wallet.cash,
        date: DateTime(2026, 12, 17, 11, 0),
        savedAt: DateTime(2026, 12, 17, 11, 0),
      );
      final expensesNotifier = _FakeExpensesNotifier(<Expense>[expense]);
      final router = GoRouter(
        initialLocation: AppRoutes.home,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: AppRoutes.history,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('HistoryScreen'))),
          ),
          GoRoute(
            path: AppRoutes.settings,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('SettingsScreen'))),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        _buildTestApp(
          router: router,
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 3000,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: expensesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(expensesNotifier.deletedIds, <String>['exp-cross-tab']);
      expect(find.text('Undo'), findsOneWidget);

      // Navigate away so HomePage is unmounted while SnackBar remains active.
      router.go(AppRoutes.history);
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsNothing);
      expect(find.text('HistoryScreen'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(expensesNotifier.undone.length, 1);
      expect(expensesNotifier.undone.single.id, 'exp-cross-tab');
    },
  );

  testWidgets(
    'renders Tight budget caution state and clearer needsReview quick-add SnackBar',
    (tester) async {
      // Budget 3000, 3 days left -> dailyTarget 1000. Spent today 850 -> available 150 (15% <= 25%).
      final tightExpense = Expense.egp(
        id: 'tight-1',
        title: 'Textbooks',
        amount: 850,
        category: ExpenseCategory.studyMaterials,
        wallet: Wallet.card,
        date: DateTime(2026, 12, 17, 10, 0),
        savedAt: DateTime(2026, 12, 17, 10, 0),
      );
      final expensesNotifier = _FakeExpensesNotifier(<Expense>[tightExpense]);

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 3000,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: expensesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tight budget'), findsOneWidget);
      final card = tester.widget<DailyLimitCard>(find.byType(DailyLimitCard));
      expect(card.tone, DailyLimitTone.caution);

      // Foreign currency quick-add triggers needsReview guidance SnackBar.
      await tester.enterText(find.byType(TextField), 'Coffee 10 USD');
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();

      expect(expensesNotifier.added, isEmpty);
      expect(
        find.text('Use "Add expense" for foreign currency or special formats.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'Coffee 10 USD',
      );
    },
  );

  testWidgets(
    'pull-to-refresh reloads today, settings, and expenses even when list is empty, and handles AppException via SnackBar',
    (tester) async {
      var currentTime = DateTime(2026, 12, 17, 14, 30);
      final settingsNotifier = _FakeSettingsNotifier(
        AppSettings(monthlyBudget: 3000, allowanceDay: 20, isOnboarded: true),
      );
      final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: settingsNotifier,
          expensesNotifier: expensesNotifier,
          clock: () => currentTime,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thu, Dec 17'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsOneWidget);
      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(scrollView.physics, isA<AlwaysScrollableScrollPhysics>());

      // Advance clock to next day and pull to refresh.
      currentTime = DateTime(2026, 12, 18, 9, 0);
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(settingsNotifier.loadCalls, 1);
      expect(expensesNotifier.loadCalls, 1);
      expect(find.text('Fri, Dec 18'), findsOneWidget);

      // Simulate storage reload error on next pull-to-refresh.
      expensesNotifier.loadError = const AppException(
        AppErrorCode.storageRead,
        'Storage unavailable',
      );
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(expensesNotifier.loadCalls, 2);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ExpenseRow has matching Hero tag and animates cleanly to ExpenseDetailsPage across ShellRoute',
    (tester) async {
      final expense = Expense.egp(
        id: 'hero-1',
        title: 'Koshary',
        amount: 45,
        category: ExpenseCategory.food,
        wallet: Wallet.cash,
        date: DateTime(2026, 12, 17, 13, 0),
        savedAt: DateTime(2026, 12, 17, 13, 0),
      );
      final router = GoRouter(
        initialLocation: AppRoutes.home,
        routes: <RouteBase>[
          ShellRoute(
            builder: (context, state, child) => child,
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.expenseDetails,
            builder: (context, state) =>
                ExpenseDetailsPage(expenseId: state.pathParameters['id'] ?? ''),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        _buildTestApp(
          router: router,
          settingsNotifier: _FakeSettingsNotifier(
            AppSettings(
              monthlyBudget: 3000,
              allowanceDay: 20,
              isOnboarded: true,
            ),
          ),
          expensesNotifier: _FakeExpensesNotifier(<Expense>[expense]),
        ),
      );
      await tester.pumpAndSettle();

      final homeHero = tester.widget<Hero>(
        find.descendant(
          of: find.byType(ExpenseRow),
          matching: find.byType(Hero),
        ),
      );
      expect(homeHero.tag, 'expense-icon-hero-1');

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Koshary'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseDetailsPage), findsOneWidget);
      final detailsHero = tester.widget<Hero>(find.byType(Hero));
      expect(detailsHero.tag, 'expense-icon-hero-1');
      expect(tester.takeException(), isNull);
    },
  );

  for (final (modeName, theme) in <(String, ThemeData)>[
    ('Light', AppTheme.light),
    ('Dark', AppTheme.dark),
  ]) {
    testWidgets(
      'renders Arabic RTL copy, Arabic dates and categories with zero overflow at 320px and 2.0x text scale ($modeName)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final todayExpense = Expense.egp(
          id: 'ar-home-1',
          title: 'كشري أبو طارق',
          amount: 45,
          category: ExpenseCategory.food,
          wallet: Wallet.cash,
          date: DateTime(2026, 12, 17, 13, 0),
          savedAt: DateTime(2026, 12, 17, 13, 0),
        );

        await tester.pumpWidget(
          _buildTestApp(
            theme: theme,
            locale: const Locale('ar'),
            textScaler: const TextScaler.linear(2.0),
            settingsNotifier: _FakeSettingsNotifier(
              AppSettings(
                monthlyBudget: 3000,
                allowanceDay: 20,
                isOnboarded: true,
                locale: AppLocale.ar,
              ),
            ),
            expensesNotifier: _FakeExpensesNotifier(<Expense>[todayExpense]),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.byType(HomePage))),
          TextDirection.rtl,
        );
        expect(find.text('اليوم'), findsOneWidget);
        expect(find.text('الخميس، 17 ديسمبر'), findsOneWidget);
        expect(find.text('المتاح للصرف الآن'), findsOneWidget);
        expect(find.text('في الأمان'), findsOneWidget);
        expect(find.text('الحد اليومي'), findsOneWidget);
        expect(find.text('صُرف اليوم'), findsOneWidget);
        expect(find.text('إضافة مصروف'), findsOneWidget);

        // Scroll down to inspect today's expenses list at 320x568 + 2.0x scale.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
        await tester.pumpAndSettle();

        expect(find.text('مصاريف اليوم'), findsOneWidget);
        expect(find.text('كشري أبو طارق'), findsOneWidget);
        expect(find.text('أكل · 13:00'), findsOneWidget);
        expect(find.text('45.00 ج.م'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

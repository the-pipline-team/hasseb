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
import 'package:hasseb/pages/history/history_page.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/providers/settings_provider.dart';
import 'package:hasseb/providers/today_provider.dart';
import 'package:hasseb/router.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/atmospheric_background.dart';
import 'package:hasseb/widgets/expense_row.dart';
import 'package:hasseb/widgets/state_widgets.dart';
import 'package:material_ui/material_ui.dart';

final DateTime _fixedNow = DateTime(2026, 12, 18, 14, 30);

class _LoadingExpensesNotifier extends ExpensesNotifier {
  @override
  Future<List<Expense>> build() => Completer<List<Expense>>().future;
}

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

class _FakeExpensesNotifier extends ExpensesNotifier {
  _FakeExpensesNotifier(this._items);

  List<Expense> _items;
  int loadCalls = 0;
  Completer<void>? deleteGate;
  final List<String> deletedIds = <String>[];
  final List<Expense> undone = <Expense>[];

  @override
  Future<List<Expense>> build() async {
    return List<Expense>.unmodifiable(_items);
  }

  @override
  Future<void> load() async {
    loadCalls++;
    await super.load();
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

Widget _buildTestApp({
  required ExpensesNotifier expensesNotifier,
  SettingsNotifier? settingsNotifier,
  DateTime? now,
  ThemeData? theme,
  Locale? locale,
  GoRouter? router,
  TextScaler? textScaler,
  EdgeInsets viewInsets = EdgeInsets.zero,
}) {
  final effectiveNow = now ?? _fixedNow;
  final effectiveRouter =
      router ??
      GoRouter(
        initialLocation: AppRoutes.history,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.history,
            builder: (context, state) => const HistoryPage(),
          ),
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('HomeScreen'))),
          ),
          GoRoute(
            path: AppRoutes.addExpense,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('AddExpenseScreen'))),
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
      clockProvider.overrideWithValue(() => effectiveNow),
      expensesProvider.overrideWith(() => expensesNotifier),
      if (settingsNotifier != null)
        settingsProvider.overrideWith(() => settingsNotifier),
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
        if (textScaler != null || viewInsets != EdgeInsets.zero) {
          final data = MediaQuery.of(context);
          wrapped = MediaQuery(
            data: data.copyWith(
              textScaler: textScaler ?? data.textScaler,
              viewInsets: viewInsets,
            ),
            child: wrapped,
          );
        }
        return wrapped;
      },
    ),
  );
}

Expense _egpExpense({
  required String id,
  required String title,
  required double amount,
  required ExpenseCategory category,
  required Wallet wallet,
  required DateTime date,
  String? note,
}) {
  return Expense.egp(
    id: id,
    title: title,
    amount: amount,
    category: category,
    wallet: wallet,
    date: date,
    savedAt: date,
    note: note,
  );
}

void main() {
  group('HistoryPage loading and error states', () {
    testWidgets('shows LoadingView while expenses are loading', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(expensesNotifier: _LoadingExpensesNotifier()),
      );
      await tester.pump();

      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.text('Loading expenses...'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('December 2026'), findsOneWidget);
    });

    testWidgets(
      'shows ErrorView and Retry visibly transitions back to LoadingView',
      (tester) async {
        final notifier = _RetryableExpensesNotifier();
        await tester.pumpWidget(_buildTestApp(expensesNotifier: notifier));
        await tester.pumpAndSettle();

        expect(find.byType(ErrorView), findsOneWidget);
        expect(find.text('Could not read your saved data.'), findsOneWidget);
        expect(notifier.buildCalls, 1);

        await tester.tap(find.text('Try again'));
        await tester.pump();

        expect(notifier.buildCalls, 2);
        expect(find.byType(LoadingView), findsOneWidget);
        expect(find.byType(ErrorView), findsNothing);

        notifier.nextLoad!.complete(<Expense>[
          _egpExpense(
            id: 'e1',
            title: 'Koshary',
            amount: 45,
            category: ExpenseCategory.food,
            wallet: Wallet.cash,
            date: DateTime(2026, 12, 18, 12, 0),
          ),
        ]);
        await tester.pumpAndSettle();

        expect(find.byType(LoadingView), findsNothing);
        expect(find.text('Koshary'), findsOneWidget);
      },
    );
  });

  group('HistoryPage empty month states', () {
    testWidgets('current empty month shows Add expense CTA and navigates', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestApp(expensesNotifier: _FakeExpensesNotifier(const [])),
      );
      await tester.pumpAndSettle();

      expect(find.byType(EmptyView), findsOneWidget);
      expect(find.text('No expenses this month'), findsOneWidget);
      expect(find.text('Add expense'), findsOneWidget);

      await tester.tap(find.text('Add expense'));
      await tester.pumpAndSettle();

      expect(find.text('AddExpenseScreen'), findsOneWidget);
    });

    testWidgets(
      'past empty month shows month title and Back to current month CTA',
      (tester) async {
        await tester.pumpWidget(
          _buildTestApp(expensesNotifier: _FakeExpensesNotifier(const [])),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();

        expect(find.text('November 2026'), findsOneWidget);
        expect(find.text('No expenses in November 2026'), findsOneWidget);
        expect(find.text('Back to current month'), findsOneWidget);

        await tester.tap(find.text('Back to current month'));
        await tester.pumpAndSettle();

        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('No expenses this month'), findsOneWidget);
      },
    );
  });

  group('HistoryPage populated month, grouping, and formatting', () {
    testWidgets(
      'groups by day with Today/Yesterday/date headers, exact piastre totals, wallet labels, and foreign currency',
      (tester) async {
        final usdRate = CurrencyRate(
          currencyCode: 'USD',
          rate: 50.0,
          timestamp: DateTime.utc(2026, 12, 17, 10, 0),
        );
        final items = <Expense>[
          _egpExpense(
            id: 't1',
            title: 'Coffee',
            amount: 45.10,
            category: ExpenseCategory.food,
            wallet: Wallet.cash,
            date: DateTime(2026, 12, 18, 9, 15),
          ),
          _egpExpense(
            id: 't2',
            title: 'Metro',
            amount: 10.20,
            category: ExpenseCategory.transport,
            wallet: Wallet.mobileWallet,
            date: DateTime(2026, 12, 18, 11, 5),
          ),
          Expense.foreign(
            id: 'y1',
            title: 'Domain renewal',
            amount: 12.0,
            rate: usdRate,
            category: ExpenseCategory.phoneInternet,
            wallet: Wallet.card,
            date: DateTime(2026, 12, 17, 18, 40),
          ),
          _egpExpense(
            id: 'o1',
            title: 'Notebook',
            amount: 100.0,
            category: ExpenseCategory.studyMaterials,
            wallet: Wallet.cash,
            date: DateTime(2026, 12, 6, 15, 0),
          ),
        ];

        await tester.pumpWidget(
          _buildTestApp(expensesNotifier: _FakeExpensesNotifier(items)),
        );
        await tester.pumpAndSettle();

        // Live summary strip: 45.10 + 10.20 + 600.00 + 100.00 = 755.30
        expect(find.text('EGP 755.30'), findsOneWidget);
        expect(find.text('4 expenses'), findsOneWidget);

        // Today header & exact piastre sum (45.10 + 10.20 = 55.30)
        expect(find.text('Today · Fri, Dec 18'), findsOneWidget);
        expect(find.text('EGP 55.30'), findsOneWidget);

        // Yesterday header & foreign expense row
        expect(find.text('Yesterday · Thu, Dec 17'), findsOneWidget);
        expect(find.text('USD 12.00'), findsOneWidget);
        expect(find.text('EGP 600.00'), findsNWidgets(2)); // header + row

        // Concise 2-segment category + wallet subtitles
        expect(find.text('Food · Cash'), findsOneWidget);
        expect(find.text('Transport · Wallet'), findsOneWidget);
        expect(find.text('Phone & Internet · Card'), findsOneWidget);

        // Summary count aligns flush-right with the day header total below it
        final summaryCountRight = tester
            .getTopRight(find.text('4 expenses'))
            .dx;
        final dayTotalRight = tester.getTopRight(find.text('EGP 55.30')).dx;
        expect((summaryCountRight - dayTotalRight).abs(), lessThan(0.5));

        // Older day header (scroll if needed)
        await tester.scrollUntilVisible(
          find.text('Sun, Dec 6'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Sun, Dec 6'), findsOneWidget);
        expect(find.text('Notebook'), findsOneWidget);
        expect(find.text('Study Materials · Cash'), findsOneWidget);
      },
    );

    testWidgets('renders all >30 expenses lazily without pagination cap', (
      tester,
    ) async {
      final items = <Expense>[
        for (var i = 1; i <= 35; i++)
          _egpExpense(
            id: 'e$i',
            title: 'Item $i',
            amount: 10,
            category: ExpenseCategory.food,
            wallet: Wallet.cash,
            date: DateTime(2026, 12, 18, 10, 0).subtract(Duration(minutes: i)),
          ),
      ];

      await tester.pumpWidget(
        _buildTestApp(expensesNotifier: _FakeExpensesNotifier(items)),
      );
      await tester.pumpAndSettle();

      expect(find.text('EGP 350.00'), findsNWidgets(2)); // summary + day total
      expect(find.text('35 expenses'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Item 35'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Item 35'), findsOneWidget);
    });
  });

  group('HistoryPage search and category filtering', () {
    final sampleItems = <Expense>[
      _egpExpense(
        id: '1',
        title: 'Koshary Abu Tarek',
        amount: 60,
        category: ExpenseCategory.food,
        wallet: Wallet.cash,
        date: DateTime(2026, 12, 18, 13, 0),
        note: 'Lunch with friends',
      ),
      _egpExpense(
        id: '2',
        title: 'Uber to campus',
        amount: 95,
        category: ExpenseCategory.transport,
        wallet: Wallet.card,
        date: DateTime(2026, 12, 18, 9, 0),
        note: 'Morning rush',
      ),
      _egpExpense(
        id: '3',
        title: 'Iced Latte',
        amount: 70,
        category: ExpenseCategory.food,
        wallet: Wallet.mobileWallet,
        date: DateTime(2026, 12, 17, 16, 0),
        note: 'Before exam study',
      ),
    ];

    testWidgets(
      'filters by title and note (case-insensitive), category chips, combined filters, and resets',
      (tester) async {
        await tester.pumpWidget(
          _buildTestApp(expensesNotifier: _FakeExpensesNotifier(sampleItems)),
        );
        await tester.pumpAndSettle();

        expect(find.text('3 expenses'), findsOneWidget);
        expect(find.byTooltip('Clear search'), findsNothing);

        // Search by note (case-insensitive)
        await tester.enterText(find.byType(TextField), 'EXAM');
        await tester.pump();

        expect(find.byTooltip('Clear search'), findsOneWidget);
        expect(find.text('1 expense'), findsOneWidget);
        expect(find.text('Iced Latte'), findsOneWidget);
        expect(find.text('Koshary Abu Tarek'), findsNothing);
        expect(find.text('Uber to campus'), findsNothing);

        // Clear search button
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pump();

        expect(find.byTooltip('Clear search'), findsNothing);
        expect(find.text('3 expenses'), findsOneWidget);

        // Category chip filtering
        await tester.tap(find.text('Food'));
        await tester.pump();

        expect(find.text('2 expenses'), findsOneWidget);
        expect(find.text('EGP 130.00'), findsOneWidget);
        expect(find.text('Koshary Abu Tarek'), findsOneWidget);
        expect(find.text('Iced Latte'), findsOneWidget);
        expect(find.text('Uber to campus'), findsNothing);

        // Summary strip Clear button resets active category filter
        expect(find.text('Clear'), findsOneWidget);
        await tester.tap(find.text('Clear'));
        await tester.pump();

        expect(find.text('Clear'), findsNothing);
        expect(find.text('3 expenses'), findsOneWidget);

        // Re-select Food + enter non-matching search -> no results
        await tester.tap(find.text('Food'));
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'uber');
        await tester.pump();

        expect(find.text('No matching expenses'), findsOneWidget);
        expect(find.text('0 expenses'), findsOneWidget);
        expect(find.text('EGP 0.00'), findsOneWidget);
        expect(find.text('Clear filters'), findsOneWidget);

        // Clear filters resets both search and category
        await tester.tap(find.text('Clear filters'));
        await tester.pump();

        expect(find.text('3 expenses'), findsOneWidget);
        expect(find.text('EGP 225.00'), findsOneWidget);
        expect(find.text('Uber to campus'), findsOneWidget);
      },
    );
  });

  group('HistoryPage month navigation', () {
    testWidgets(
      'navigates across months and year rollover, disables Next on current month, and jumps back via month label',
      (tester) async {
        final janNow = DateTime(2027, 1, 10, 12, 0);
        final items = <Expense>[
          _egpExpense(
            id: 'jan-1',
            title: 'January Coffee',
            amount: 50,
            category: ExpenseCategory.food,
            wallet: Wallet.cash,
            date: DateTime(2027, 1, 10, 9, 0),
          ),
          _egpExpense(
            id: 'dec-1',
            title: 'December Dinner',
            amount: 200,
            category: ExpenseCategory.food,
            wallet: Wallet.card,
            date: DateTime(2026, 12, 22, 20, 0),
          ),
        ];

        await tester.pumpWidget(
          _buildTestApp(
            now: janNow,
            expensesNotifier: _FakeExpensesNotifier(items),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('January 2027'), findsOneWidget);
        expect(find.text('January Coffee'), findsOneWidget);
        expect(find.text('December Dinner'), findsNothing);

        // Next month button is disabled on current month
        final nextButton = tester.widget<IconButton>(
          find.descendant(
            of: find.byTooltip('Next month'),
            matching: find.byType(IconButton),
          ),
        );
        expect(nextButton.onPressed, isNull);

        // Step back across year rollover: Jan 2027 -> Dec 2026
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();

        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('December Dinner'), findsOneWidget);
        expect(find.text('January Coffee'), findsNothing);

        // Next month button is now enabled
        final enabledNext = tester.widget<IconButton>(
          find.descendant(
            of: find.byTooltip('Next month'),
            matching: find.byType(IconButton),
          ),
        );
        expect(enabledNext.onPressed, isNotNull);

        // Tap month label to jump back to current month
        await tester.tap(find.text('December 2026'));
        await tester.pumpAndSettle();

        expect(find.text('January 2027'), findsOneWidget);
        expect(find.text('January Coffee'), findsOneWidget);

        // Step back again and use Next month arrow (>) to return
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(find.text('December 2026'), findsOneWidget);

        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();
        expect(find.text('January 2027'), findsOneWidget);
        expect(find.text('January Coffee'), findsOneWidget);
      },
    );
  });

  group('HistoryPage navigation, delete, and cross-tab safe undo', () {
    testWidgets('row tap pushes URI-encoded expense details route', (
      tester,
    ) async {
      final items = <Expense>[
        _egpExpense(
          id: 'exp/with space#1',
          title: 'Special ID Expense',
          amount: 80,
          category: ExpenseCategory.other,
          wallet: Wallet.cash,
          date: DateTime(2026, 12, 18, 10, 0),
        ),
      ];

      await tester.pumpWidget(
        _buildTestApp(expensesNotifier: _FakeExpensesNotifier(items)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Special ID Expense'));
      await tester.pumpAndSettle();

      expect(find.text('Details:exp/with space#1'), findsOneWidget);
    });

    testWidgets(
      'deduplicates rapid double-tap delete and Undo restores even after HistoryPage is unmounted',
      (tester) async {
        final router = GoRouter(
          initialLocation: AppRoutes.history,
          routes: <RouteBase>[
            ShellRoute(
              builder: (context, state, child) => Scaffold(body: child),
              routes: <RouteBase>[
                GoRoute(
                  path: AppRoutes.history,
                  builder: (context, state) => const HistoryPage(),
                ),
                GoRoute(
                  path: AppRoutes.home,
                  builder: (context, state) =>
                      const Center(child: Text('HomeTab')),
                ),
              ],
            ),
          ],
        );
        final pastExpense = _egpExpense(
          id: 'nov-1',
          title: 'November Jacket',
          amount: 450,
          category: ExpenseCategory.other,
          wallet: Wallet.card,
          date: DateTime(2026, 11, 12, 17, 0),
        );
        final notifier = _FakeExpensesNotifier(<Expense>[pastExpense])
          ..deleteGate = Completer<void>();

        await tester.pumpWidget(
          _buildTestApp(expensesNotifier: notifier, router: router),
        );
        await tester.pumpAndSettle();

        // Navigate to previous month to also verify past-month delete + undo
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(find.text('November Jacket'), findsOneWidget);

        // Rapid double-tap Delete while first delete is still awaiting
        final deleteButton = find.descendant(
          of: find.byType(ExpenseRow),
          matching: find.byTooltip('Delete'),
        );
        await tester.tap(deleteButton);
        await tester.tap(deleteButton);
        await tester.pump();

        expect(notifier.deletedIds, <String>['nov-1']);

        notifier.deleteGate!.complete();
        await tester.pumpAndSettle();

        expect(find.text('Deleted "November Jacket"'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // Switch away to Home tab (unmounting HistoryPage!) before tapping Undo
        router.go(AppRoutes.home);
        await tester.pumpAndSettle();
        expect(find.byType(HistoryPage), findsNothing);
        expect(find.text('HomeTab'), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(notifier.undone, <Expense>[pastExpense]);

        // Return to History and verify the past-month expense is restored
        router.go(AppRoutes.history);
        await tester.pumpAndSettle();
        expect(find.text('November Jacket'), findsOneWidget);
      },
    );
  });

  group('HistoryPage responsive overflow checks', () {
    final sampleItems = <Expense>[
      _egpExpense(
        id: 'r1',
        title: 'Very Long Expense Title That Should Ellipsize Cleanly',
        amount: 12345.67,
        category: ExpenseCategory.studyMaterials,
        wallet: Wallet.mobileWallet,
        date: DateTime(2026, 12, 18, 12, 30),
        note: 'Detailed purchase note for narrow viewport',
      ),
      _egpExpense(
        id: 'r2',
        title: 'Bus Ticket',
        amount: 15,
        category: ExpenseCategory.transport,
        wallet: Wallet.cash,
        date: DateTime(2026, 12, 17, 8, 15),
      ),
    ];

    for (final (modeName, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'zero overflow at 320px width and 2.0x text scale in $modeName mode (with and without open keyboard)',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          // Closed keyboard
          await tester.pumpWidget(
            _buildTestApp(
              expensesNotifier: _FakeExpensesNotifier(sampleItems),
              theme: theme,
              textScaler: const TextScaler.linear(2.0),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Dec 2026'), findsOneWidget);

          // Activate filter so Clear button renders in summary strip too
          await tester.enterText(find.byType(TextField), 'bus');
          await tester.pump();
          expect(tester.takeException(), isNull);

          // Open keyboard (260px bottom viewInset)
          await tester.pumpWidget(
            _buildTestApp(
              expensesNotifier: _FakeExpensesNotifier(sampleItems),
              theme: theme,
              textScaler: const TextScaler.linear(2.0),
              viewInsets: const EdgeInsets.only(bottom: 260),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('HistoryPage pull-to-refresh and Hero tags', () {
    testWidgets(
      'pull-to-refresh reloads settings and expenses while keeping active month, search, and category filters intact',
      (tester) async {
        final items = <Expense>[
          _egpExpense(
            id: 'nov-food',
            title: 'November Koshary',
            amount: 55,
            category: ExpenseCategory.food,
            wallet: Wallet.cash,
            date: DateTime(2026, 11, 14, 13, 0),
          ),
          _egpExpense(
            id: 'nov-bus',
            title: 'November Bus',
            amount: 15,
            category: ExpenseCategory.transport,
            wallet: Wallet.cash,
            date: DateTime(2026, 11, 14, 9, 0),
          ),
        ];
        final expensesNotifier = _FakeExpensesNotifier(items);
        final settingsNotifier = _FakeSettingsNotifier(
          AppSettings(monthlyBudget: 3000, allowanceDay: 1, isOnboarded: true),
        );

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: expensesNotifier,
            settingsNotifier: settingsNotifier,
          ),
        );
        await tester.pumpAndSettle();

        // Pull-to-refresh also works on an empty month (Dec 2026 has no items).
        expect(find.text('No expenses this month'), findsOneWidget);
        expect(find.byType(RefreshIndicator), findsOneWidget);
        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();
        expect(settingsNotifier.loadCalls, 1);
        expect(expensesNotifier.loadCalls, 1);

        // Switch to November 2026, set category filter and search query.
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(find.text('November 2026'), findsOneWidget);

        await tester.tap(find.text('Food'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Koshary');
        await tester.pumpAndSettle();

        expect(find.text('November Koshary'), findsOneWidget);
        expect(find.text('November Bus'), findsNothing);

        // Verify ExpenseRow carries matching Hero tag.
        final hero = tester.widget<Hero>(
          find.descendant(
            of: find.byType(ExpenseRow),
            matching: find.byType(Hero),
          ),
        );
        expect(hero.tag, 'expense-icon-nov-food');

        // Pull to refresh on filtered populated list.
        await tester.fling(
          find.byType(CustomScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        expect(settingsNotifier.loadCalls, 2);
        expect(expensesNotifier.loadCalls, 2);
        expect(find.text('November 2026'), findsOneWidget);
        expect(find.text('November Koshary'), findsOneWidget);
        expect(find.text('November Bus'), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'Koshary',
        );
      },
    );
  });

  group('HistoryPage Arabic RTL', () {
    for (final (modeName, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'renders Arabic categories, dates, mirrored chevrons, and zero overflow at 320px and 2.0x text scale ($modeName)',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final expenses = <Expense>[
            _egpExpense(
              id: 'ar-hist-1',
              title: 'غداء كشري',
              amount: 55,
              category: ExpenseCategory.food,
              wallet: Wallet.cash,
              date: DateTime(2026, 12, 18, 13, 0),
            ),
            _egpExpense(
              id: 'ar-hist-2',
              title: 'مترو الجامعة',
              amount: 10,
              category: ExpenseCategory.transport,
              wallet: Wallet.card,
              date: DateTime(2026, 12, 17, 9, 0),
            ),
          ];

          await tester.pumpWidget(
            _buildTestApp(
              expensesNotifier: _FakeExpensesNotifier(expenses),
              theme: theme,
              locale: const Locale('ar'),
              textScaler: const TextScaler.linear(2.0),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            Directionality.of(tester.element(find.byType(HistoryPage))),
            TextDirection.rtl,
          );
          expect(find.text('الشهر الميلادي'), findsOneWidget);
          expect(find.text('السجل'), findsOneWidget);
          expect(find.text('ديسمبر 2026'), findsOneWidget);
          expect(find.text('الكل'), findsOneWidget);
          expect(find.text('أكل'), findsOneWidget);
          expect(find.text('مواصلات'), findsOneWidget);
          expect(find.text('مصروفان'), findsOneWidget);
          expect(find.text('أكل · كاش'), findsOneWidget);

          // In RTL, Previous month chevron points right and Next month points left.
          final prevButton = find.byTooltip('الشهر السابق');
          final nextButton = find.byTooltip('الشهر التالي');
          expect(
            find.descendant(
              of: prevButton,
              matching: find.byIcon(Icons.chevron_right_rounded),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: nextButton,
              matching: find.byIcon(Icons.chevron_left_rounded),
            ),
            findsOneWidget,
          );

          // Scroll down to verify the second grouped day's expense row.
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -350),
          );
          await tester.pumpAndSettle();
          expect(find.text('مواصلات · كارت'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/pages/expenses/add_edit_expense_page.dart';
import 'package:hasseb/providers/currency_provider.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/providers/today_provider.dart';
import 'package:hasseb/router.dart';
import 'package:hasseb/services/currency_service.dart';
import 'package:hasseb/services/storage_service.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/category_grid_picker.dart';
import 'package:hasseb/widgets/pill_button.dart';
import 'package:hasseb/widgets/state_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final DateTime _fixedNow = DateTime(2026, 12, 18, 10, 30);

class _FakeExpensesNotifier extends ExpensesNotifier {
  _FakeExpensesNotifier(this._items);

  List<Expense> _items;
  Completer<void>? saveGate;
  final List<Expense> added = <Expense>[];
  final List<Expense> edited = <Expense>[];

  @override
  Future<List<Expense>> build() async {
    return List<Expense>.unmodifiable(_items);
  }

  @override
  Future<void> add(Expense expense) async {
    added.add(expense);
    final gate = saveGate;
    if (gate != null) await gate.future;
    _items = <Expense>[..._items, expense];
    state = AsyncData<List<Expense>>(List<Expense>.unmodifiable(_items));
  }

  @override
  Future<void> edit(Expense expense) async {
    edited.add(expense);
    final gate = saveGate;
    if (gate != null) await gate.future;
    _items = <Expense>[
      for (final e in _items) e.id == expense.id ? expense : e,
    ];
    state = AsyncData<List<Expense>>(List<Expense>.unmodifiable(_items));
  }
}

class _LoadingExpensesNotifier extends ExpensesNotifier {
  @override
  Future<List<Expense>> build() => Completer<List<Expense>>().future;
}

class _RetryableExpensesNotifier extends ExpensesNotifier {
  int buildCalls = 0;
  final Expense expense;
  Completer<List<Expense>>? retryGate;

  _RetryableExpensesNotifier(this.expense);

  @override
  Future<List<Expense>> build() {
    buildCalls++;
    if (buildCalls == 1) {
      return Future<List<Expense>>.error(
        const AppException(AppErrorCode.storageRead, 'Read failed'),
      );
    }
    return (retryGate ??= Completer<List<Expense>>()).future;
  }
}

class _SwitchableRateAdapter implements HttpClientAdapter {
  bool offline = false;
  int calls = 0;
  Completer<void>? gate;
  double usdPerEgp = 0.02; // 1 USD = 50.00 EGP
  int timestampUnix =
      DateTime.utc(2026, 12, 18, 8, 0).millisecondsSinceEpoch ~/ 1000;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{
        'result': 'success',
        'time_last_update_unix': timestampUnix,
        'base_code': 'EGP',
        'rates': <String, dynamic>{
          'USD': usdPerEgp,
          'EUR': 0.0185,
          'SAR': 0.075,
          'AED': 0.073,
          'GBP': 0.0155,
        },
      }),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<CurrencyService> _createCurrencyService({
  required _SwitchableRateAdapter adapter,
  List<CurrencyRate> cached = const <CurrencyRate>[],
  DateTime Function()? clock,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final storage = await StorageService.create();
  if (cached.isNotEmpty) {
    await storage.cacheRates(cached);
  }
  return CurrencyService(
    storage,
    adapter: adapter,
    clock: clock ?? () => _fixedNow,
  );
}

Widget _buildTestApp({
  String? expenseId,
  required ExpensesNotifier expensesNotifier,
  CurrencyService? currencyService,
  ThemeData? theme,
  Locale? locale,
  double textScale = 1.0,
  EdgeInsets viewInsets = EdgeInsets.zero,
  DateTime Function()? clock,
}) {
  final initialLocation = expenseId == null
      ? AppRoutes.addExpense
      : '/expenses/${Uri.encodeComponent(expenseId)}/edit';
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('HomeScreen'))),
      ),
      GoRoute(
        path: AppRoutes.addExpense,
        builder: (context, state) => const AddEditExpensePage(),
      ),
      GoRoute(
        path: AppRoutes.editExpense,
        builder: (context, state) =>
            AddEditExpensePage(expenseId: state.pathParameters['id'] ?? ''),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(clock ?? () => _fixedNow),
      expensesProvider.overrideWith(() => expensesNotifier),
      if (currencyService != null)
        currencyServiceProvider.overrideWithValue(currencyService),
    ],
    child: MaterialApp.router(
      theme: theme ?? AppTheme.light,
      locale: locale,
      supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          viewInsets: viewInsets,
        ),
        child: child!,
      ),
    ),
  );
}

Finder _amountField() => find.byType(TextFormField).at(0);
Finder _titleField() => find.byType(TextFormField).at(1);
Finder _noteField() => find.byType(TextFormField).at(2);

Future<void> _selectCurrency(WidgetTester tester, String code) async {
  await tester.tap(find.bySemanticsLabel(RegExp(r'^Select currency,')));
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsLabel(RegExp('^$code,')));
  await tester.pumpAndSettle();
}

void main() {
  group('AddEditExpensePage - Add mode (EGP)', () {
    testWidgets(
      'validates inputs and saves EGP expense with Arabic digits, category, wallet, Yesterday, and note',
      (tester) async {
        final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Add expense'), findsOneWidget);
        expect(find.text('Default currency'), findsOneWidget);
        expect(find.text('Save expense'), findsOneWidget);
        expect(find.byType(CategoryGridPicker), findsOneWidget);

        // Empty submission triggers validation errors without adding.
        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();
        expect(find.text('Amount is required'), findsOneWidget);
        expect(find.text('Title is required'), findsOneWidget);
        expect(expensesNotifier.added, isEmpty);

        // Invalid amount (> 2 decimals).
        await tester.enterText(_amountField(), '12.345');
        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();
        expect(find.text('Use at most 2 decimal places'), findsOneWidget);
        expect(expensesNotifier.added, isEmpty);

        // Enter valid Arabic-Indic amount, title, category, wallet, Yesterday, and note.
        await tester.enterText(_amountField(), '١٢٥.٥');
        await tester.enterText(_titleField(), 'Koshary Abou Tarek');

        await tester.ensureVisible(find.text('Transport'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Transport'));
        await tester.pump();

        await tester.ensureVisible(find.text('Mobile Wallet'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mobile Wallet'));
        await tester.pump();

        await tester.ensureVisible(find.text('Yesterday'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yesterday'));
        await tester.pump();

        await tester.ensureVisible(_noteField());
        await tester.pumpAndSettle();
        await tester.enterText(_noteField(), 'Split with Omar');

        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();

        expect(expensesNotifier.added.length, 1);
        final saved = expensesNotifier.added.single;
        expect(saved.title, 'Koshary Abou Tarek');
        expect(saved.amount, 125.5);
        expect(saved.currencyCode, 'EGP');
        expect(saved.exchangeRate, 1);
        expect(saved.amountInEgp, 125.5);
        expect(saved.category, ExpenseCategory.transport);
        expect(saved.wallet, Wallet.mobileWallet);
        expect(saved.date.year, 2026);
        expect(saved.date.month, 12);
        expect(saved.date.day, 17);
        expect(saved.note, 'Split with Omar');
        // EGP never touches currency service.
        expect(adapter.calls, 0);
        // Safely navigated back to Home.
        expect(find.text('HomeScreen'), findsOneWidget);
      },
    );

    testWidgets('double-submit lock prevents duplicate add calls', (
      tester,
    ) async {
      final saveGate = Completer<void>();
      final expensesNotifier = _FakeExpensesNotifier(const <Expense>[])
        ..saveGate = saveGate;

      await tester.pumpWidget(
        _buildTestApp(expensesNotifier: expensesNotifier),
      );
      await tester.pumpAndSettle();

      await tester.enterText(_amountField(), '45');
      await tester.enterText(_titleField(), 'Coffee');

      await tester.tap(find.byType(PillButton));
      await tester.pump();
      expect(find.text('Saving...'), findsOneWidget);

      await tester.tap(find.byType(PillButton));
      await tester.pump();
      expect(expensesNotifier.added.length, 1);

      saveGate.complete();
      await tester.pumpAndSettle();
      expect(expensesNotifier.added.length, 1);
    });

    testWidgets(
      'date picker clamps lastDate to today and allows selecting past dates',
      (tester) async {
        final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);

        await tester.pumpWidget(
          _buildTestApp(expensesNotifier: expensesNotifier),
        );
        await tester.pumpAndSettle();

        // Open date picker chip ("Fri, Dec 18").
        final dateChip = find.bySemanticsLabel(RegExp(r'^Pick date,'));
        await tester.ensureVisible(dateChip);
        await tester.pumpAndSettle();
        await tester.tap(dateChip);
        await tester.pumpAndSettle();

        // CalendarDatePicker inside showDatePicker must clamp lastDate to today (Dec 18).
        final calendar = tester.widget<CalendarDatePicker>(
          find.byType(CalendarDatePicker),
        );
        expect(calendar.lastDate, DateTime(2026, 12, 18));

        // Selecting a past date (Dec 10) works and updates the chip.
        await tester.tap(find.text('10'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(find.text('Thu, Dec 10'), findsOneWidget);
      },
    );
  });

  group('AddEditExpensePage - Live Dio currency conversion', () {
    testWidgets(
      'shows Loading -> Live state, live EGP preview, smart wallet default, and saves foreign snapshot',
      (tester) async {
        final gate = Completer<void>();
        final adapter = _SwitchableRateAdapter()..gate = gate;
        final currencyService = await _createCurrencyService(adapter: adapter);
        final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        // Switch to USD -> smart wallet default flips Cash -> Bank Card.
        await tester.tap(find.bySemanticsLabel(RegExp(r'^Select currency,')));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel(RegExp(r'^USD,')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Loading state while Dio request is in flight.
        expect(find.text('Fetching live USD rate...'), findsOneWidget);

        // Complete live response (1 USD = 50.00 EGP).
        gate.complete();
        await tester.pumpAndSettle();

        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = 50.00 EGP'), findsOneWidget);
        expect(
          find.textContaining(CurrencyService.attributionText),
          findsOneWidget,
        );

        // Typing 10 updates live EGP equivalent to EGP 500.00.
        await tester.enterText(_amountField(), '10');
        await tester.pump();
        expect(find.text('≈ EGP 500.00'), findsOneWidget);

        await tester.enterText(_titleField(), 'Spotify');
        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();

        expect(expensesNotifier.added.length, 1);
        final saved = expensesNotifier.added.single;
        expect(saved.currencyCode, 'USD');
        expect(saved.amount, 10);
        expect(saved.exchangeRate, 50);
        expect(saved.amountInEgp, 500);
        // Smart wallet default applied Bank Card for foreign currency.
        expect(saved.wallet, Wallet.card);
      },
    );

    testWidgets(
      'manual wallet tap prevents currency switch from overriding user choice',
      (tester) async {
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);
        final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        // Manually pick Mobile Wallet before changing currency.
        await tester.ensureVisible(find.text('Mobile Wallet'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mobile Wallet'));
        await tester.pump();

        // Switch to USD; wallet must remain Mobile Wallet.
        await tester.ensureVisible(
          find.bySemanticsLabel(RegExp(r'^Select currency,')),
        );
        await tester.pumpAndSettle();
        await _selectCurrency(tester, 'USD');

        await tester.enterText(_amountField(), '5');
        await tester.enterText(_titleField(), 'App Store');
        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();

        expect(expensesNotifier.added.single.wallet, Wallet.mobileWallet);
      },
    );

    testWidgets('shows Cached state when offline with cached rate', (
      tester,
    ) async {
      final adapter = _SwitchableRateAdapter()..offline = true;
      final cachedRate = CurrencyRate(
        currencyCode: 'EUR',
        rate: 54.25,
        timestamp: DateTime.utc(2026, 12, 16, 12, 0),
      );
      final currencyService = await _createCurrencyService(
        adapter: adapter,
        cached: <CurrencyRate>[cachedRate],
      );
      final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);

      await tester.pumpWidget(
        _buildTestApp(
          expensesNotifier: expensesNotifier,
          currencyService: currencyService,
        ),
      );
      await tester.pumpAndSettle();

      await _selectCurrency(tester, 'EUR');

      expect(find.text('Cached'), findsOneWidget);
      expect(find.text('1 EUR = 54.25 EGP'), findsOneWidget);

      await tester.enterText(_amountField(), '2');
      await tester.pump();
      expect(find.text('≈ EGP 108.50'), findsOneWidget);
    });

    testWidgets(
      'shows Error + Retry state when offline with no cache and recovers on Retry',
      (tester) async {
        final adapter = _SwitchableRateAdapter()..offline = true;
        final currencyService = await _createCurrencyService(adapter: adapter);
        final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        await _selectCurrency(tester, 'USD');

        expect(
          find.text('No exchange rate is available right now.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);

        // Attempting to save while offline with no rate shows SnackBar & does not add.
        await tester.enterText(_amountField(), '10');
        await tester.enterText(_titleField(), 'Hosting');
        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();
        expect(expensesNotifier.added, isEmpty);

        // Come back online and tap Retry.
        adapter.offline = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = 50.00 EGP'), findsOneWidget);
        expect(find.text('≈ EGP 500.00'), findsOneWidget);
      },
    );
  });

  group('AddEditExpensePage - Edit mode', () {
    testWidgets('shows LoadingView while expensesProvider is loading', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestApp(
          expenseId: 'exp-1',
          expensesNotifier: _LoadingExpensesNotifier(),
        ),
      );
      await tester.pump();

      expect(find.text('Edit expense'), findsOneWidget);
      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.text('Loading expense...'), findsOneWidget);
    });

    testWidgets('shows ErrorView and recovers on Retry', (tester) async {
      final expense = Expense.egp(
        id: 'exp-1',
        title: 'Metro',
        amount: 12,
        category: ExpenseCategory.transport,
        wallet: Wallet.cash,
        date: DateTime(2026, 12, 18, 9, 0),
        savedAt: DateTime(2026, 12, 18, 9, 0),
      );
      final retryNotifier = _RetryableExpensesNotifier(expense);

      await tester.pumpWidget(
        _buildTestApp(expenseId: 'exp-1', expensesNotifier: retryNotifier),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('Could not read your saved data.'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();

      expect(retryNotifier.buildCalls, 2);
      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.byType(ErrorView), findsNothing);

      retryNotifier.retryGate!.complete(<Expense>[expense]);
      await tester.pumpAndSettle();

      expect(find.byType(LoadingView), findsNothing);
      expect(find.text('Metro'), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
    });

    testWidgets(
      'edit mode guards date picker when existing expense date is after today',
      (tester) async {
        final futureExpense = Expense.egp(
          id: 'exp-future',
          title: 'Prebooked ticket',
          amount: 120,
          category: ExpenseCategory.transport,
          wallet: Wallet.card,
          date: DateTime(2026, 12, 25, 12, 0),
          savedAt: DateTime(2026, 12, 18, 9, 0),
        );
        final expensesNotifier = _FakeExpensesNotifier(<Expense>[
          futureExpense,
        ]);

        await tester.pumpWidget(
          _buildTestApp(
            expenseId: 'exp-future',
            expensesNotifier: expensesNotifier,
          ),
        );
        await tester.pumpAndSettle();

        final dateChip = find.bySemanticsLabel(RegExp(r'^Pick date,'));
        await tester.ensureVisible(dateChip);
        await tester.pumpAndSettle();
        await tester.tap(dateChip);
        await tester.pumpAndSettle();

        // Must open cleanly without asserting initialDate <= lastDate.
        final calendar = tester.widget<CalendarDatePicker>(
          find.byType(CalendarDatePicker),
        );
        expect(calendar.initialDate, DateTime(2026, 12, 25));
        expect(calendar.lastDate, DateTime(2026, 12, 25));

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows EmptyView for missing expense ID and never displays null',
      (tester) async {
        await tester.pumpWidget(
          _buildTestApp(
            expenseId: 'missing-id',
            expensesNotifier: _FakeExpensesNotifier(const <Expense>[]),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EmptyView), findsOneWidget);
        expect(find.text('Expense not found'), findsOneWidget);
        expect(find.text('It may have been deleted.'), findsOneWidget);
        expect(find.textContaining('null'), findsNothing);

        await tester.tap(find.text('Go back'));
        await tester.pumpAndSettle();
        expect(find.text('HomeScreen'), findsOneWidget);
      },
    );

    testWidgets(
      'metadata-only edit on foreign expense preserves saved snapshot without calling API',
      (tester) async {
        final savedTimestamp = DateTime.utc(2026, 12, 10, 9, 0);
        final foreignExpense = Expense.foreign(
          id: 'exp-usd',
          title: 'Course',
          amount: 10,
          rate: CurrencyRate(
            currencyCode: 'USD',
            rate: 48.5,
            timestamp: savedTimestamp,
          ),
          category: ExpenseCategory.studyMaterials,
          wallet: Wallet.card,
          date: DateTime(2026, 12, 18, 11, 15),
          note: 'Old note',
        );
        final expensesNotifier = _FakeExpensesNotifier(<Expense>[
          foreignExpense,
        ]);
        // Adapter returns a DIFFERENT rate (50.00), must NOT be used on title-only edit!
        final adapter = _SwitchableRateAdapter()..usdPerEgp = 0.02;
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            expenseId: 'exp-usd',
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Edit expense'), findsOneWidget);
        expect(find.text('Saved rate'), findsOneWidget);
        expect(find.text('1 USD = 48.50 EGP'), findsOneWidget);
        expect(find.text('EGP 485.00'), findsOneWidget);
        expect(adapter.calls, 0);

        // Edit title and clear note only.
        await tester.enterText(_titleField(), 'Online course');
        await tester.ensureVisible(_noteField());
        await tester.pumpAndSettle();
        await tester.enterText(_noteField(), '');

        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();

        expect(adapter.calls, 0);
        expect(expensesNotifier.edited.length, 1);
        final updated = expensesNotifier.edited.single;
        expect(updated.id, 'exp-usd');
        expect(updated.title, 'Online course');
        expect(updated.note, isNull);
        expect(updated.exchangeRate, 48.5);
        expect(updated.amountInEgp, 485.0);
        expect(updated.exchangeRateTimestamp, savedTimestamp);
      },
    );

    testWidgets(
      'changing amount on foreign expense fetches fresh quote and updates snapshot',
      (tester) async {
        final foreignExpense = Expense.foreign(
          id: 'exp-usd-2',
          title: 'Cloud',
          amount: 10,
          rate: CurrencyRate(
            currencyCode: 'USD',
            rate: 48.5,
            timestamp: DateTime.utc(2026, 12, 10, 9, 0),
          ),
          category: ExpenseCategory.phoneInternet,
          wallet: Wallet.card,
          date: DateTime(2026, 12, 18, 11, 15),
        );
        final expensesNotifier = _FakeExpensesNotifier(<Expense>[
          foreignExpense,
        ]);
        final adapter = _SwitchableRateAdapter()..usdPerEgp = 0.02; // 50.00
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            expenseId: 'exp-usd-2',
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(_amountField(), '20');
        await tester.pumpAndSettle();

        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = 50.00 EGP'), findsOneWidget);
        expect(find.text('≈ EGP 1,000.00'), findsOneWidget);

        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();

        final updated = expensesNotifier.edited.single;
        expect(updated.id, 'exp-usd-2');
        expect(updated.amount, 20);
        expect(updated.exchangeRate, 50);
        expect(updated.amountInEgp, 1000);
      },
    );

    testWidgets(
      'tapping Refresh on saved foreign rate switches to live rate and cross-month date keeps same ID',
      (tester) async {
        final foreignExpense = Expense.foreign(
          id: 'exp-march-1',
          title: 'Books',
          amount: 10,
          rate: CurrencyRate(
            currencyCode: 'USD',
            rate: 48.5,
            timestamp: DateTime.utc(2026, 12, 10, 9, 0),
          ),
          category: ExpenseCategory.studyMaterials,
          wallet: Wallet.card,
          date: DateTime(2026, 12, 1, 13, 30),
        );
        final expensesNotifier = _FakeExpensesNotifier(<Expense>[
          foreignExpense,
        ]);
        final adapter = _SwitchableRateAdapter()
          ..usdPerEgp =
              0.02 // 50.00
          ..timestampUnix =
              DateTime.utc(2026, 12, 1, 10, 0).millisecondsSinceEpoch ~/ 1000;
        final currencyService = await _createCurrencyService(
          adapter: adapter,
          clock: () => DateTime(2026, 12, 1, 14, 0),
        );

        await tester.pumpWidget(
          _buildTestApp(
            expenseId: 'exp-march-1',
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
            clock: () => DateTime(2026, 12, 1, 14, 0),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Saved rate'), findsOneWidget);
        await tester.tap(find.text('Refresh'));
        await tester.pumpAndSettle();

        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = 50.00 EGP'), findsOneWidget);

        // Move date to Yesterday (Nov 30 -> previous month).
        await tester.ensureVisible(find.text('Yesterday'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yesterday'));
        await tester.pump();

        await tester.tap(find.byType(PillButton));
        await tester.pumpAndSettle();

        final updated = expensesNotifier.edited.single;
        expect(updated.id, 'exp-march-1');
        expect(updated.monthKey, 'expenses_2026_11');
        expect(updated.exchangeRate, 50);
        expect(updated.amountInEgp, 500);
      },
    );

    testWidgets(
      'ahead-of-clock live quote warns user and prompts confirmation before saving',
      (tester) async {
        final adapter = _SwitchableRateAdapter()
          // Quote timestamp 2 hours ahead of _fixedNow (10:30 local).
          ..timestampUnix =
              _fixedNow
                  .toUtc()
                  .add(const Duration(hours: 2))
                  .millisecondsSinceEpoch ~/
              1000;
        final currencyService = await _createCurrencyService(adapter: adapter);
        final expensesNotifier = _FakeExpensesNotifier(const <Expense>[]);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: expensesNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        await _selectCurrency(tester, 'USD');
        expect(
          find.text('Your phone clock appears behind this rate timestamp.'),
          findsOneWidget,
        );

        await tester.enterText(_amountField(), '10');
        await tester.enterText(_titleField(), 'Domain');
        await tester.tap(find.byType(PillButton));
        // Pump frames for quoteForSave() + dialog open (button spinner animates while dialog is open).
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Confirmation dialog appears; Cancel aborts save.
        expect(find.text('Check device clock'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(expensesNotifier.added, isEmpty);

        // Tap Save again and confirm -> saves expense.
        await tester.tap(find.byType(PillButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Use rate'));
        await tester.pumpAndSettle();
        expect(expensesNotifier.added.length, 1);
      },
    );
  });

  group('AddEditExpensePage - Responsive & Accessibility', () {
    testWidgets(
      'renders with zero overflow at 320px width, 2.0x text scale, open keyboard, in light and dark modes',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await tester.pumpWidget(
            _buildTestApp(
              expensesNotifier: _FakeExpensesNotifier(const <Expense>[]),
              currencyService: currencyService,
              theme: theme,
              textScale: 2.0,
              viewInsets: const EdgeInsets.only(bottom: 240),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Add expense'), findsOneWidget);
          expect(find.byType(PillButton), findsOneWidget);
        }
      },
    );
  });

  group('AddEditExpensePage Arabic RTL', () {
    for (final (modeName, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'renders Arabic labels, categories, wallets, validation, and zero overflow at 320px and 2.0x text scale ($modeName)',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            _buildTestApp(
              expensesNotifier: _FakeExpensesNotifier(const <Expense>[]),
              theme: theme,
              locale: const Locale('ar'),
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();

          expect(
            Directionality.of(tester.element(find.byType(AddEditExpensePage))),
            TextDirection.rtl,
          );
          expect(find.text('إضافة مصروف'), findsOneWidget);
          expect(find.text('المبلغ'), findsOneWidget);
          expect(find.text('العملة الافتراضية'), findsOneWidget);
          expect(find.text('العنوان'), findsOneWidget);
          expect(find.text('الفئة'), findsOneWidget);
          expect(find.text('أكل'), findsOneWidget);
          expect(find.text('أدوات دراسية'), findsOneWidget);
          expect(find.text('المحفظة'), findsOneWidget);
          expect(find.text('كاش'), findsOneWidget);
          expect(find.text('كارت بنك'), findsOneWidget);
          expect(find.text('محفظة موبايل'), findsOneWidget);
          expect(find.text('التاريخ'), findsOneWidget);
          expect(find.text('اليوم'), findsOneWidget);
          expect(find.text('أمس'), findsOneWidget);
          expect(find.text('حفظ المصروف'), findsOneWidget);

          // Trigger Arabic validation messages on empty submit.
          await tester.tap(find.text('حفظ المصروف'));
          await tester.pumpAndSettle();
          expect(find.text('المبلغ مطلوب'), findsOneWidget);
          expect(find.text('العنوان مطلوب'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}

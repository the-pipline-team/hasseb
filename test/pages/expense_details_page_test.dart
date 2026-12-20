import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/pages/expenses/expense_details_page.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/router.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/state_widgets.dart';
import 'package:material_ui/material_ui.dart';

class _LoadingExpensesNotifier extends ExpensesNotifier {
  @override
  Future<List<Expense>> build() => Completer<List<Expense>>().future;
}

class _RetryableExpensesNotifier extends ExpensesNotifier {
  _RetryableExpensesNotifier({this.resolvedItems = const <Expense>[]});

  final List<Expense> resolvedItems;
  int buildCalls = 0;
  Completer<List<Expense>>? retryGate;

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

class _FakeExpensesNotifier extends ExpensesNotifier {
  _FakeExpensesNotifier(this._items);

  List<Expense> _items;
  Completer<void>? deleteGate;
  AppException? deleteError;
  final List<String> deletedIds = <String>[];
  final List<Expense> undone = <Expense>[];

  List<Expense> get currentItems => List<Expense>.unmodifiable(_items);

  @override
  Future<List<Expense>> build() async {
    return List<Expense>.unmodifiable(_items);
  }

  @override
  Future<Expense> delete(String id) async {
    deletedIds.add(id);
    final gate = deleteGate;
    if (gate != null) await gate.future;
    final error = deleteError;
    if (error != null) throw error;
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

Widget _buildTestApp({
  required ExpensesNotifier expensesNotifier,
  required String initialLocation,
  ThemeData? theme,
  Locale? locale,
  TextScaler? textScaler,
  List<String>? pushedEditUris,
  GoRouter? router,
}) {
  final effectiveRouter =
      router ??
      GoRouter(
        initialLocation: initialLocation,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Text('HomeScreen'),
                    TextButton(
                      onPressed: () => context.push(
                        AppRoutes.expenseDetails.replaceFirst(
                          ':id',
                          Uri.encodeComponent('exp_push_target'),
                        ),
                      ),
                      child: const Text('Open pushed details'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.editExpense,
            builder: (context, state) {
              pushedEditUris?.add(state.uri.toString());
              return Scaffold(
                body: Center(
                  child: Text('EditScreen:${state.pathParameters['id']}'),
                ),
              );
            },
          ),
          GoRoute(
            path: AppRoutes.expenseDetails,
            builder: (context, state) =>
                ExpenseDetailsPage(expenseId: state.pathParameters['id'] ?? ''),
          ),
        ],
      );

  return ProviderScope(
    overrides: [expensesProvider.overrideWith(() => expensesNotifier)],
    child: MaterialApp.router(
      theme: theme ?? AppTheme.light,
      locale: locale,
      supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: effectiveRouter,
      builder: (context, child) {
        final content = child ?? const SizedBox.shrink();
        if (textScaler == null) return content;
        final data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(textScaler: textScaler),
          child: content,
        );
      },
    ),
  );
}

Expense _egpExpense({
  String id = 'exp_egp_1',
  String title = 'Koshary Abu Tarek',
  double amount = 85.5,
  ExpenseCategory category = ExpenseCategory.food,
  Wallet wallet = Wallet.cash,
  DateTime? date,
  String? note,
}) {
  final when = date ?? DateTime(2026, 12, 18, 13, 45);
  return Expense.egp(
    id: id,
    title: title,
    amount: amount,
    category: category,
    wallet: wallet,
    date: when,
    savedAt: when,
    note: note,
  );
}

Expense _foreignExpense({
  String id = 'exp_usd_1',
  String title = 'Cursor Pro Subscription',
  double amount = 12.0,
  String currencyCode = 'USD',
  double rate = 50.0,
  DateTime? rateTimestamp,
  ExpenseCategory category = ExpenseCategory.studyMaterials,
  Wallet wallet = Wallet.card,
  DateTime? date,
  String? note,
}) {
  final when = date ?? DateTime(2026, 11, 5, 19, 15);
  final quotedAt = rateTimestamp ?? DateTime(2026, 11, 5, 18, 30);
  return Expense.foreign(
    id: id,
    title: title,
    amount: amount,
    rate: CurrencyRate(
      currencyCode: currencyCode,
      rate: rate,
      timestamp: quotedAt,
    ),
    category: category,
    wallet: wallet,
    date: when,
    note: note,
  );
}

void main() {
  group('ExpenseDetailsPage async states', () {
    testWidgets('shows LoadingView while expenses are loading', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(
          expensesNotifier: _LoadingExpensesNotifier(),
          initialLocation: '/expenses/exp_egp_1',
        ),
      );
      await tester.pump();

      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.text('Loading expense...'), findsOneWidget);
      expect(find.text('Expense details'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Delete'), findsNothing);
    });

    testWidgets(
      'shows ErrorView on failure and Retry visibly returns to LoadingView',
      (tester) async {
        final expense = _egpExpense();
        final notifier = _RetryableExpensesNotifier(
          resolvedItems: <Expense>[expense],
        );

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: notifier,
            initialLocation: '/expenses/${expense.id}',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ErrorView), findsOneWidget);
        expect(find.text('Could not read your saved data.'), findsOneWidget);
        expect(notifier.buildCalls, 1);

        await tester.tap(find.text('Try again'));
        await tester.pump();

        expect(notifier.buildCalls, 2);
        expect(find.byType(LoadingView), findsOneWidget);
        expect(find.text('Loading expense...'), findsOneWidget);

        notifier.retryGate!.complete(<Expense>[expense]);
        await tester.pumpAndSettle();

        expect(find.byType(LoadingView), findsNothing);
        expect(find.text(expense.title), findsOneWidget);
        expect(find.text('EGP 85.50'), findsOneWidget);
      },
    );

    testWidgets(
      'missing expenseId shows Expense not found EmptyView and Go back navigates safely',
      (tester) async {
        final notifier = _FakeExpensesNotifier(<Expense>[_egpExpense()]);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: notifier,
            initialLocation: '/expenses/does_not_exist',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EmptyView), findsOneWidget);
        expect(find.text('Expense not found'), findsOneWidget);
        expect(
          find.text('This expense may have been deleted.'),
          findsOneWidget,
        );
        expect(find.text('null'), findsNothing);
        expect(find.text('Edit'), findsNothing);
        expect(find.text('Delete'), findsNothing);

        await tester.tap(find.text('Go back'));
        await tester.pumpAndSettle();

        expect(find.text('HomeScreen'), findsOneWidget);
      },
    );
  });

  group('ExpenseDetailsPage content rendering', () {
    testWidgets('plain EGP expense with note renders all EGP details cleanly', (
      tester,
    ) async {
      final expense = _egpExpense(
        title: 'Lunch with friends',
        amount: 245.0,
        category: ExpenseCategory.food,
        wallet: Wallet.mobileWallet,
        date: DateTime(2026, 12, 18, 14, 5),
        note: 'Split 3 ways · غداء مع الصحاب',
      );

      await tester.pumpWidget(
        _buildTestApp(
          expensesNotifier: _FakeExpensesNotifier(<Expense>[expense]),
          initialLocation: '/expenses/${expense.id}',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Expense details'), findsOneWidget);
      expect(find.text('Lunch with friends'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Dec 18, 14:05'), findsOneWidget);
      expect(find.text('Amount'), findsOneWidget);
      expect(find.text('EGP 245.00'), findsOneWidget);
      expect(find.text('Wallet'), findsOneWidget);
      expect(find.text('Mobile Wallet'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Fri, Dec 18, 2026 · 14:05'), findsOneWidget);
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Split 3 ways · غداء مع الصحاب'), findsOneWidget);

      // Must not show foreign snapshot elements for plain EGP expenses.
      expect(find.textContaining('Original amount'), findsNothing);
      expect(find.text('Saved EGP amount'), findsNothing);
      expect(find.text('Locked snapshot'), findsNothing);
      expect(find.text('Rate used'), findsNothing);
      expect(find.text('Rate timestamp'), findsNothing);
    });

    testWidgets(
      'plain EGP expense hides Note section when note is null and never shows "null"',
      (tester) async {
        final expense = _egpExpense(note: null);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: _FakeExpensesNotifier(<Expense>[expense]),
            initialLocation: '/expenses/${expense.id}',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(expense.title), findsOneWidget);
        expect(find.text('Amount'), findsOneWidget);
        expect(find.text('EGP 85.50'), findsOneWidget);
        expect(find.text('Cash'), findsOneWidget);
        expect(find.text('Note'), findsNothing);
        expect(find.text('null'), findsNothing);
        expect(find.textContaining('Original amount'), findsNothing);
        expect(find.text('Locked snapshot'), findsNothing);
      },
    );

    testWidgets(
      'foreign currency expense (including past month) renders snapshot card',
      (tester) async {
        final expense = _foreignExpense(
          id: 'exp_past_usd',
          title: 'GitHub Copilot',
          amount: 12.0,
          currencyCode: 'USD',
          rate: 50.0,
          date: DateTime(2026, 9, 10, 9, 20),
          rateTimestamp: DateTime(2026, 9, 10, 8, 15),
          wallet: Wallet.card,
          note: 'Monthly student renewal',
        );

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: _FakeExpensesNotifier(<Expense>[expense]),
            initialLocation: '/expenses/${expense.id}',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('GitHub Copilot'), findsOneWidget);
        expect(find.text('Study Materials'), findsOneWidget);
        expect(find.text('Original amount USD 12.00'), findsOneWidget);
        expect(find.text('Saved EGP amount'), findsOneWidget);
        expect(find.text('EGP 600.00'), findsOneWidget);
        expect(find.text('Amount'), findsNothing);

        expect(find.text('Rate used'), findsOneWidget);
        expect(find.text('1 USD = EGP 50.00'), findsOneWidget);
        expect(find.text('Rate timestamp'), findsOneWidget);
        expect(find.text('Sep 10, 08:15'), findsOneWidget);
        expect(find.text('Locked snapshot'), findsOneWidget);
        expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);

        expect(find.text('Bank Card'), findsOneWidget);
        expect(find.text('Thu, Sep 10, 2026 · 09:20'), findsOneWidget);
        expect(find.text('Monthly student renewal'), findsOneWidget);
      },
    );
  });

  group('ExpenseDetailsPage actions', () {
    testWidgets('Edit button pushes URI-encoded AppRoutes.editExpense route', (
      tester,
    ) async {
      final expense = _egpExpense(id: 'exp/with space#1');
      final pushedUris = <String>[];

      await tester.pumpWidget(
        _buildTestApp(
          expensesNotifier: _FakeExpensesNotifier(<Expense>[expense]),
          initialLocation: '/expenses/${Uri.encodeComponent(expense.id)}',
          pushedEditUris: pushedUris,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(expense.title), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(pushedUris, hasLength(1));
      expect(pushedUris.single, '/expenses/exp%2Fwith%20space%231/edit');
      expect(find.text('EditScreen:exp/with space#1'), findsOneWidget);
    });

    testWidgets(
      'Delete dialog Cancel does not delete; Confirm deletes, pops back, and Undo restores after unmount',
      (tester) async {
        final expense = _egpExpense(
          id: 'exp_push_target',
          title: 'Metro Ticket',
          amount: 20.0,
        );
        final notifier = _FakeExpensesNotifier(<Expense>[expense]);

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: notifier,
            initialLocation: AppRoutes.home,
          ),
        );
        await tester.pumpAndSettle();

        // Push ExpenseDetailsPage on top of Home so pop() unmounts it.
        await tester.tap(find.text('Open pushed details'));
        await tester.pumpAndSettle();

        expect(find.byType(ExpenseDetailsPage), findsOneWidget);
        expect(find.text('Metro Ticket'), findsOneWidget);

        // 1. Open dialog and tap Cancel.
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Delete expense?'), findsOneWidget);
        expect(
          find.text('Remove "Metro Ticket" (EGP 20.00) from your expenses?'),
          findsOneWidget,
        );

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(notifier.deletedIds, isEmpty);
        expect(find.byType(ExpenseDetailsPage), findsOneWidget);

        // 2. Open dialog and confirm Delete.
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pumpAndSettle();

        // ExpenseDetailsPage is popped and unmounted; HomeScreen is visible.
        expect(notifier.deletedIds, <String>['exp_push_target']);
        expect(notifier.currentItems, isEmpty);
        expect(find.byType(ExpenseDetailsPage), findsNothing);
        expect(find.text('HomeScreen'), findsOneWidget);

        // Floating Undo SnackBar survives across pop.
        expect(find.text('Deleted "Metro Ticket"'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // 3. Tap Undo even though ExpenseDetailsPage is already unmounted.
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(notifier.undone, <Expense>[expense]);
        expect(notifier.currentItems, <Expense>[expense]);
      },
    );

    testWidgets('shows error SnackBar and re-enables actions if delete fails', (
      tester,
    ) async {
      final expense = _egpExpense(title: 'Failed Delete Item');
      final notifier = _FakeExpensesNotifier(<Expense>[expense])
        ..deleteError = const AppException(
          AppErrorCode.storageWrite,
          'Disk write failed',
        );

      await tester.pumpWidget(
        _buildTestApp(
          expensesNotifier: notifier,
          initialLocation: '/expenses/${expense.id}',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ExpenseDetailsPage), findsOneWidget);
      expect(find.text('Could not save. Please try again.'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets(
      'shows Deleting... and prevents double-submit while delete is in flight',
      (tester) async {
        final expense = _egpExpense(title: 'In-flight Delete');
        final gate = Completer<void>();
        final notifier = _FakeExpensesNotifier(<Expense>[expense])
          ..deleteGate = gate;

        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: notifier,
            initialLocation: '/expenses/${expense.id}',
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Deleting...'), findsOneWidget);
        expect(notifier.deletedIds, <String>[expense.id]);

        // Tapping Deleting... or Edit while in flight is ignored.
        await tester.tap(find.text('Deleting...'));
        await tester.tap(find.text('Edit'));
        await tester.pump();

        expect(notifier.deletedIds, hasLength(1));
        expect(find.byType(AlertDialog), findsNothing);

        gate.complete();
        await tester.pumpAndSettle();

        expect(find.text('HomeScreen'), findsOneWidget);
      },
    );
  });

  group('ExpenseDetailsPage responsive layout and themes', () {
    final stressExpense = _foreignExpense(
      id: 'exp_stress',
      title: 'Very Long International Textbook & Cloud Subscription Bundle Receipt Title',
      amount: 12345.67,
      currencyCode: 'USD',
      rate: 50.85,
      wallet: Wallet.mobileWallet,
      note:
          'Multi-line receipt note with English details and Arabic text:\n'
          'شراء كتب ومراجع للجامعة مع اشتراك شهري للمشروع.\n'
          'Order #998877665544332211 — split between team members.',
    );

    for (final (label, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'zero overflow at 320px width with TextScaler.linear(2.0) in $label mode',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final errors = <FlutterErrorDetails>[];
          final originalOnError = FlutterError.onError;
          FlutterError.onError = (details) => errors.add(details);
          addTearDown(() => FlutterError.onError = originalOnError);

          await tester.pumpWidget(
            _buildTestApp(
              expensesNotifier: _FakeExpensesNotifier(<Expense>[stressExpense]),
              initialLocation: '/expenses/${stressExpense.id}',
              theme: theme,
              textScaler: const TextScaler.linear(2.0),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Expense details'), findsOneWidget);
          expect(find.text('Locked snapshot'), findsOneWidget);
          expect(find.text('Edit'), findsOneWidget);
          expect(find.text('Delete'), findsOneWidget);

          // Scroll all the way down to ensure note and bottom content lay out cleanly.
          await tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -500),
          );
          await tester.pumpAndSettle();

          expect(find.text('Note'), findsOneWidget);
          expect(
            errors,
            isEmpty,
            reason: errors.map((e) => e.exceptionAsString()).join('\n'),
          );
        },
      );
    }

    testWidgets(
      'wraps receipt category icon badge in Hero with expense-icon tag',
      (tester) async {
        await tester.pumpWidget(
          _buildTestApp(
            expensesNotifier: _FakeExpensesNotifier(<Expense>[stressExpense]),
            initialLocation: '/expenses/${stressExpense.id}',
          ),
        );
        await tester.pumpAndSettle();

        final hero = tester.widget<Hero>(find.byType(Hero));
        expect(hero.tag, 'expense-icon-${stressExpense.id}');
      },
    );
  });

  group('ExpenseDetailsPage Arabic RTL', () {
    for (final (modeName, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'renders Arabic receipt, foreign snapshot, LTR rate expression, and zero overflow at 320px and 2.0x text scale ($modeName)',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final foreign = _foreignExpense(
            id: 'ar-details-usd',
            title: 'اشتراك كورس',
            amount: 12.0,
            currencyCode: 'USD',
            rate: 50.0,
            category: ExpenseCategory.studyMaterials,
            wallet: Wallet.card,
            date: DateTime(2026, 12, 18, 14, 30),
            note: 'اشتراك سنوي للجامعة',
          );

          await tester.pumpWidget(
            _buildTestApp(
              expensesNotifier: _FakeExpensesNotifier(<Expense>[foreign]),
              initialLocation: '/expenses/${foreign.id}',
              theme: theme,
              locale: const Locale('ar'),
              textScaler: const TextScaler.linear(2.0),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            Directionality.of(tester.element(find.byType(ExpenseDetailsPage))),
            TextDirection.rtl,
          );
          expect(find.text('تفاصيل المصروف'), findsOneWidget);
          expect(find.text('اشتراك كورس'), findsOneWidget);
          expect(find.text('أدوات دراسية'), findsOneWidget);
          expect(find.text('المبلغ المحفوظ بالجنيه'), findsOneWidget);
          expect(find.text('600.00 ج.م'), findsOneWidget);
          expect(find.text('السعر المستخدم'), findsOneWidget);
          expect(find.text('1 USD = EGP 50.00'), findsOneWidget);
          expect(
            Directionality.of(tester.element(find.text('1 USD = EGP 50.00'))),
            TextDirection.ltr,
          );
          expect(find.text('توقيت السعر'), findsOneWidget);
          expect(find.text('سعر مثبّت'), findsOneWidget);
          expect(find.text('المحفظة'), findsOneWidget);
          expect(find.text('كارت بنك'), findsOneWidget);
          expect(find.text('التاريخ'), findsOneWidget);
          expect(find.text('ملاحظة'), findsOneWidget);
          expect(find.text('تعديل'), findsOneWidget);
          expect(find.text('حذف'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}

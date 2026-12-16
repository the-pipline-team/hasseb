// test/providers/expenses_provider_test.dart
//
// P1-T4: expensesProvider on the real SharedPreferences over a platform
// store that can fail (test/support/failing_store.dart). "Cold reopen" =
// new SharedPreferences + new ProviderContainer over the same platform data.

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/providers/initial_load_provider.dart';

import '../support/failing_store.dart';

const march = 'expenses_2028_03';
const february = 'expenses_2028_02';

Expense lunch(
  String id,
  DateTime date, {
  String title = 'Lunch',
  double amount = 35,
}) => Expense.egp(
  id: id,
  title: title,
  amount: amount,
  category: ExpenseCategory.food,
  wallet: Wallet.cash,
  date: date,
  savedAt: date,
);

final mar1 = DateTime(2028, 3, 1, 13);
final mar2 = DateTime(2028, 3, 2, 13);
final feb29 = DateTime(2028, 2, 29, 13);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FailingStore store;
  late ProviderContainer c;

  ProviderContainer cold() {
    useStore(store);
    return ProviderContainer.test();
  }

  setUp(() {
    store = FailingStore();
    c = cold();
  });

  ExpensesNotifier n() => c.read(expensesProvider.notifier);
  List<Expense> now() => c.read(expensesProvider).requireValue;
  Future<List<Expense>> ready() => c.read(expensesProvider.future);
  Future<List<Expense>> reopened() => cold().read(expensesProvider.future);
  List<String> ids(List<Expense> list) => list.map((e) => e.id).toList();
  Matcher appError(AppErrorCode code) =>
      throwsA(isA<AppException>().having((e) => e.code, 'code', code));

  Future<void> seed(String key, List<Expense> records) => store.setValue(
    'String',
    'flutter.$key',
    jsonEncode([for (final e in records) e.toJson()]),
  );

  group('changes', () {
    test('first launch: no expenses', () async {
      expect(await ready(), isEmpty);
    });

    test('add → saved; a cold reopen returns the same record once', () async {
      await ready();
      final a = lunch('a', mar1);
      await n().add(a);
      expect(now(), [a]);
      expect(await reopened(), [a]);
    });

    test('add with an existing ID → invalidData, nothing written', () async {
      await ready();
      await n().add(lunch('a', mar1));
      await expectLater(
        n().add(lunch('a', feb29, title: 'Other')),
        appError(AppErrorCode.invalidData),
      );
      expect(ids(now()), ['a']);
      expect(await store.stored(february), isNull);
    });

    test('edit in the same month replaces the record in place', () async {
      await ready();
      await n().add(lunch('a', mar1));
      await n().add(lunch('b', mar2));
      final renamed = lunch('a', mar1, title: 'Dinner');
      await n().edit(renamed);
      expect(now(), [renamed, lunch('b', mar2)]);
      expect(await reopened(), now());
    });

    test('edit to another month moves it: old month key removed, new month '
        'has it once', () async {
      await ready();
      await n().add(lunch('a', mar1));
      final moved = lunch('a', feb29);
      await n().edit(moved);
      expect(now(), [moved]);
      expect(await store.stored(march), isNull);
      expect(await store.stored(february), isNotNull);
      expect(await reopened(), [moved]);
    });

    test('edit or delete of a missing ID → notFound', () async {
      await ready();
      await expectLater(
        n().edit(lunch('x', mar1)),
        appError(AppErrorCode.notFound),
      );
      await expectLater(n().delete('x'), appError(AppErrorCode.notFound));
    });

    test(
      'delete returns the record; undo puts back the same ID and data',
      () async {
        await ready();
        final a = lunch('a', feb29);
        await n().add(a);
        final deleted = await n().delete('a');
        expect(deleted, a);
        expect(now(), isEmpty);
        expect(await store.stored(february), isNull);
        expect(await n().undo(deleted), isTrue);
        expect(now(), [a]);
        expect(await reopened(), [a]);
      },
    );

    test(
      'court C7: two deletes, two undos → each restores its own row',
      () async {
        await ready();
        await n().add(lunch('a', mar1));
        await n().add(lunch('b', mar2));
        final da = await n().delete('a');
        final db = await n().delete('b');
        await n().undo(da);
        expect(ids(now()), ['a']);
        await n().undo(db);
        expect(ids(now())..sort(), ['a', 'b']);
      },
    );

    test('undo when the ID is stored again → false, nothing changes', () async {
      await ready();
      final a = lunch('a', mar1);
      await n().add(a);
      final deleted = await n().delete('a');
      final again = lunch('a', mar1, title: 'Re-added');
      await n().add(again);
      expect(await n().undo(deleted), isFalse);
      expect(now(), [again]);
    });
  });

  group('failed writes: the state always equals disk', () {
    for (final mode in ['refused', 'throws']) {
      test('$mode → error, old list kept, cold reopen agrees', () async {
        await ready();
        await n().add(lunch('a', mar1));
        (mode == 'refused' ? store.refuseSet : store.throwSet).add(march);
        await expectLater(
          n().add(lunch('b', mar2)),
          appError(AppErrorCode.storageWrite),
        );
        expect(ids(now()), ['a']);
        store.heal();
        expect(ids(await reopened()), ['a']);
      });
    }

    test(
      'cross-month move fails on the second month → nothing moved',
      () async {
        await ready();
        await n().add(lunch('a', mar1));
        store.refuseSet.add(february);
        await expectLater(
          n().edit(lunch('a', feb29)),
          appError(AppErrorCode.storageWrite),
        );
        expect(now(), [lunch('a', mar1)]);
        store.heal();
        expect(await reopened(), [lunch('a', mar1)]);
      },
    );

    test('court C9: platform saved it, then failed → state shows it', () async {
      await ready();
      store.persistThenThrow.add(march);
      await expectLater(
        n().add(lunch('a', mar1)),
        appError(AppErrorCode.storageWrite),
      );
      expect(ids(now()), ['a']);
      store.heal();
      expect(ids(await reopened()), ['a']);
    });

    test('failed write AND failed re-read → error state, changes refused '
        'until load() works', () async {
      await ready();
      await n().add(lunch('a', mar1));
      store.refuseSet.add(march);
      store.failReads = true;
      await expectLater(
        n().add(lunch('b', mar2)),
        appError(AppErrorCode.storageWrite),
      );
      expect(c.read(expensesProvider).hasError, isTrue);
      store.refuseSet.clear();
      await expectLater(n().delete('a'), appError(AppErrorCode.storageRead));
      store.heal();
      await n().load();
      expect(ids(now()), ['a']);
    });
  });

  group('ordering', () {
    test('two adds to the same month started together → both saved', () async {
      await ready();
      await Future.wait([n().add(lunch('a', mar1)), n().add(lunch('b', mar2))]);
      expect(ids(now())..sort(), ['a', 'b']);
      expect(ids(await reopened())..sort(), ['a', 'b']);
    });

    test('court C1: reload after changes, then add → nothing lost', () async {
      await ready();
      await n().add(lunch('a', mar1));
      await n().load();
      c.invalidate(expensesProvider);
      await ready();
      await n().add(lunch('b', mar2));
      expect(ids(await reopened())..sort(), ['a', 'b']);
    });

    test('court C2: an add started during a reload is kept', () async {
      await ready();
      await n().add(lunch('a', mar1));
      await Future.wait([n().load(), n().add(lunch('b', mar2))]);
      expect(ids(now())..sort(), ['a', 'b']);
      expect(ids(await reopened())..sort(), ['a', 'b']);
    });
  });

  group('audit 9: recovery never publishes a partial picture', () {
    Future<void> expectBoth(List<String> want) async {
      for (var i = 0; i < 2; i++) {
        final all = ids(await reopened())..sort();
        expect(all, want, reason: 'cold reopen ${i + 1}');
      }
    }

    test('R9-1: failed delete + unreadable storage; load() fails until '
        'storage heals, then shows the record; a later add keeps it', () async {
      await seed(march, [lunch('original', mar1)]);
      await ready();
      store.refuseRemove.add(march);
      store.failReadsWhenRemoveRefused = true;
      await expectLater(
        n().delete('original'),
        appError(AppErrorCode.storageWrite),
      );
      expect(c.read(expensesProvider).hasError, isTrue);
      store.refuseRemove.clear();
      // Still unreadable: every reload fails, changes stay refused.
      for (var i = 0; i < 2; i++) {
        await expectLater(n().load(), throwsA(isA<AppException>()));
        expect(c.read(expensesProvider).hasError, isTrue);
        await expectLater(
          n().add(lunch('next', mar2)),
          appError(AppErrorCode.storageRead),
        );
      }
      store.heal();
      await n().load();
      expect(ids(now()), ['original']);
      await n().add(lunch('next', mar2));
      await expectBoth(['next', 'original']);
    });

    test('R9-1 with two months: the hidden month is listed again', () async {
      await seed(february, [lunch('feb', feb29)]);
      await seed(march, [lunch('original', mar1)]);
      await ready();
      store.refuseRemove.add(march);
      store.failReadsWhenRemoveRefused = true;
      await expectLater(
        n().delete('original'),
        appError(AppErrorCode.storageWrite),
      );
      store.heal();
      await n().load();
      expect(ids(now()), ['feb', 'original']);
      await n().add(lunch('next', mar2));
      await expectBoth(['feb', 'next', 'original']);
    });

    for (final target in ['February', 'March']) {
      test('R9-2: move fails and its rollback fails; after healing, an add '
          'to $target keeps the original exactly once', () async {
        await seed(march, [lunch('original', mar1)]);
        await ready();
        store.refuseSet.addAll([february, march]);
        await expectLater(
          n().edit(lunch('original', feb29)),
          appError(AppErrorCode.storageWrite),
        );
        expect(
          await store.stored('pending_write'),
          isNotNull,
          reason: 'the rollback failed, so the journal stays',
        );
        expect(c.read(expensesProvider).hasError, isTrue);
        store.heal();
        await expectLater(
          n().add(lunch('next', target == 'February' ? feb29 : mar2)),
          appError(AppErrorCode.storageRead),
          reason: 'no change is planned on a picture taken mid-recovery',
        );
        await n().load();
        expect(ids(now()), ['original']);
        await n().add(lunch('next', target == 'February' ? feb29 : mar2));
        expect(ids(now())..sort(), ['next', 'original']);
        await expectBoth(['next', 'original']);
      });
    }
  });

  group('court C5: repair on load', () {
    test('an ID stored in two months → kept once (first month), the other '
        'copy removed from disk; delete then really deletes', () async {
      await seed(february, [lunch('a', feb29)]);
      await seed(march, [lunch('a', mar1, title: 'Copy'), lunch('b', mar2)]);
      final startup = await c.read(initialLoadProvider.future);
      expect(startup.warnings, hasLength(1));
      expect(now(), [lunch('a', feb29), lunch('b', mar2)]);
      expect(await reopened(), now(), reason: 'disk was repaired');

      await n().delete('a');
      expect(ids(await reopened()), ['b']);
    });

    test('a record stored under the wrong month key → moved home', () async {
      await seed(march, [lunch('a', mar1), lunch('x', feb29)]);
      await ready();
      expect(ids(now()), ['x', 'a'], reason: 'February first');
      expect(jsonDecode(await store.stored(february) as String), hasLength(1));
      // Writing March later never drops x.
      await n().add(lunch('b', mar2));
      expect(ids(await reopened())..sort(), ['a', 'b', 'x']);
    });

    test(
      'repair cannot be written → load fails (Retry), disk unchanged',
      () async {
        await seed(february, [lunch('a', feb29)]);
        await seed(march, [lunch('a', mar1)]);
        store.refuseSet.add(march);
        store.refuseRemove.add(march);
        await expectLater(ready(), throwsA(isA<AppException>()));
        store.heal();
        c.read(initialLoadProvider.notifier).retry();
        await c.read(initialLoadProvider.future);
        expect(now(), [lunch('a', feb29)]);
      },
    );
  });
}

// test/services/storage_platform_failure_test.dart
//
// Audit 6 (R6-1, R6-2): failures BELOW the SharedPreferences class.
//
// SharedPreferences (legacy API, 2.5.x) changes its in-memory copy BEFORE
// the platform confirms a write or remove. A refused or failed platform
// call leaves that copy different from what is really stored. These tests
// use the real SharedPreferences class over a platform store that refuses
// or throws, and "restart" by opening a NEW SharedPreferences from the same
// platform store (never by copying the old in-memory values).

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/constants/app_constants.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

const march = 'expenses_2028_03';
const february = 'expenses_2028_02';
const journal = AppConstants.pendingWriteKey;
const rates = AppConstants.currencyCacheKey;

/// The device's storage. Keys are app keys (without `flutter.`).
class FailingStore extends SharedPreferencesStorePlatform {
  final InMemorySharedPreferencesStore _disk =
      InMemorySharedPreferencesStore.empty();

  final Set<String> refuseSet = {}; // setValue returns false
  final Set<String> throwSet = {}; // setValue throws
  final Set<String> refuseRemove = {};
  final Set<String> throwRemove = {};
  bool refuseAllWrites = false;
  bool failReads = false; // getAll throws (reload fails)

  static String _app(String key) => key.substring('flutter.'.length);

  void heal() {
    refuseSet.clear();
    throwSet.clear();
    refuseRemove.clear();
    throwRemove.clear();
    refuseAllWrites = false;
    failReads = false;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (throwSet.contains(_app(key))) throw StateError('disk error');
    if (refuseAllWrites || refuseSet.contains(_app(key))) return false;
    return _disk.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (throwRemove.contains(_app(key))) throw StateError('disk error');
    if (refuseAllWrites || refuseRemove.contains(_app(key))) return false;
    return _disk.remove(key);
  }

  @override
  Future<bool> clear() => _disk.clear();

  @override
  Future<Map<String, Object>> getAll() async {
    if (failReads) throw StateError('read error');
    return _disk.getAll();
  }

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    if (failReads) throw StateError('read error');
    return _disk.getAllWithParameters(parameters);
  }

  /// What is really stored, read directly from the platform.
  Future<Object?> stored(String key) async =>
      (await _disk.getAll())['flutter.$key'];
}

late FailingStore store;

/// A new app process: new SharedPreferences over the same device storage.
Future<StorageService> open() {
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = store;
  return StorageService.create();
}

Expense expense(String id, DateTime date) => Expense.egp(
  id: id,
  title: 'Lunch',
  amount: 35,
  category: ExpenseCategory.food,
  wallet: Wallet.cash,
  date: date,
  savedAt: date,
);

Future<List<String>> ids(StorageService s) async =>
    (await s.loadAllExpenses()).value.map((e) => e.id).toList()..sort();

CurrencyRate usd(double rate, int day) => CurrencyRate(
  currencyCode: 'USD',
  rate: rate,
  timestamp: DateTime.utc(2028, 3, day),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => store = FailingStore());

  group('R6-1: a journal the platform kept is never replayed over later '
      'saves', () {
    for (final mode in ['refused', 'throws']) {
      test(
        'final journal cleanup $mode → later save survives restarts',
        () async {
          var s = await open();
          await s.saveMonth(march, [expense('exp-1', DateTime(2028, 3, 1))]);

          (mode == 'refused' ? store.refuseRemove : store.throwRemove).add(
            journal,
          );
          // Two months: journal, both months, then the cleanup fails. The
          // months are written, so the save succeeded (commit point, R5-2).
          await s.saveMonths({
            march: [expense('exp-1', DateTime(2028, 3, 1))],
            february: [expense('other', DateTime(2028, 2, 10))],
          });
          expect(await store.stored(journal), isNotNull);

          store.heal();
          await s.saveMonth(march, [
            expense('exp-1', DateTime(2028, 3, 1)),
            expense('later', DateTime(2028, 3, 2)),
          ]);
          expect(await ids(s), ['exp-1', 'later', 'other']);
          expect(await store.stored(journal), isNull);

          for (var restart = 0; restart < 2; restart++) {
            s = await open();
            expect(await ids(s), ['exp-1', 'later', 'other']);
            expect(s.recoveryWarnings, isEmpty);
          }
        },
      );
    }

    test(
      'journal still stuck → the next save is rejected before any change',
      () async {
        final s = await open();
        store.refuseRemove.add(journal);
        await s.saveMonths({
          march: [expense('exp-1', DateTime(2028, 3, 1))],
          february: [expense('other', DateTime(2028, 2, 10))],
        });
        await expectLater(
          s.saveMonth(march, [expense('later', DateTime(2028, 3, 2))]),
          throwsA(isA<AppException>()),
        );
        expect(await ids(s), ['exp-1', 'other']);
        // A restart that cannot finish the journal shows startup's Retry.
        await expectLater(
          open(),
          throwsA(
            isA<AppException>().having(
              (e) => e.code,
              'code',
              AppErrorCode.storageRead,
            ),
          ),
        );
        store.heal();
        expect(await ids(await open()), ['exp-1', 'other']);
        expect(await store.stored(journal), isNull);
      },
    );

    test('cleanup fails AND re-reading fails → next save rejected until '
        'storage can be read again', () async {
      final s = await open();
      store.refuseRemove.add(journal);
      store.failReads = true;
      await s.saveMonths({
        march: [expense('exp-1', DateTime(2028, 3, 1))],
        february: [expense('other', DateTime(2028, 2, 10))],
      });
      store.refuseRemove.clear();
      await expectLater(
        s.saveMonth(march, [expense('later', DateTime(2028, 3, 2))]),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.storageWrite,
          ),
        ),
      );
      expect(await store.stored(march), isNotNull);

      store.heal();
      await s.saveMonth(march, [
        expense('exp-1', DateTime(2028, 3, 1)),
        expense('later', DateTime(2028, 3, 2)),
      ]);
      expect(await ids(await open()), ['exp-1', 'later', 'other']);
    });

    test('failed save + rollback + stuck journal → nothing re-applied after '
        'a later save and two restarts', () async {
      var s = await open();
      await s.saveMonth(march, [expense('exp-1', DateTime(2028, 3, 1))]);
      store.refuseSet.add(february);
      store.refuseRemove.add(journal);
      await expectLater(
        s.saveMonths({
          march: const [],
          february: [expense('exp-1', DateTime(2028, 2, 10))],
        }),
        throwsA(isA<AppException>()),
      );
      expect(await ids(s), ['exp-1']);
      expect(
        (await s.loadMonth(march)).value.single.date,
        DateTime(2028, 3, 1),
      );

      store.heal();
      await s.saveMonth(march, [
        expense('exp-1', DateTime(2028, 3, 1)),
        expense('later', DateTime(2028, 3, 2)),
      ]);
      for (var restart = 0; restart < 2; restart++) {
        s = await open();
        expect(await ids(s), ['exp-1', 'later']);
        expect((await s.loadMonth(february)).value, isEmpty);
      }
    });
  });

  group('R6-2: a failed write is never readable', () {
    for (final mode in ['refused', 'throws']) {
      test('expense month ($mode)', () async {
        final s = await open();
        await s.saveMonth(march, [expense('exp-1', DateTime(2028, 3, 1))]);
        (mode == 'refused' ? store.refuseSet : store.throwSet).add(march);
        await expectLater(
          s.saveMonth(march, [expense('phantom', DateTime(2028, 3, 2))]),
          throwsA(isA<AppException>()),
        );
        expect(await ids(s), ['exp-1']);
        expect(await ids(await open()), ['exp-1']);
      });

      test('month delete ($mode)', () async {
        final s = await open();
        await s.saveMonth(march, [expense('exp-1', DateTime(2028, 3, 1))]);
        (mode == 'refused' ? store.refuseRemove : store.throwRemove).add(march);
        await expectLater(
          s.saveMonth(march, const []),
          throwsA(isA<AppException>()),
        );
        expect(await ids(s), ['exp-1']);
        expect(s.storedMonthKeys(), [march]);
      });

      test('settings ($mode)', () async {
        final s = await open();
        final saved = AppSettings(
          monthlyBudget: 3100,
          allowanceDay: 1,
          isOnboarded: true,
        );
        await s.saveSettings(saved);
        (mode == 'refused' ? store.refuseSet : store.throwSet).add(
          AppConstants.settingsKey,
        );
        await expectLater(
          s.saveSettings(
            AppSettings(
              monthlyBudget: 9999,
              allowanceDay: 5,
              isOnboarded: true,
            ),
          ),
          throwsA(isA<AppException>()),
        );
        expect((await s.loadSettings()).value.monthlyBudget, 3100);
        expect((await (await open()).loadSettings()).value.monthlyBudget, 3100);
      });

      test('rate cache write ($mode)', () async {
        final s = await open();
        await s.cacheRate(usd(50, 1));
        (mode == 'refused' ? store.refuseSet : store.throwSet).add(rates);
        await expectLater(
          s.cacheRate(usd(55, 2)),
          throwsA(isA<AppException>()),
        );
        expect(s.readCachedRate('USD')!.rate, 50);
        expect((await open()).readCachedRate('USD')!.rate, 50);
      });

      test('rate cache clear ($mode)', () async {
        final s = await open();
        await s.cacheRate(usd(50, 1));
        (mode == 'refused' ? store.refuseRemove : store.throwRemove).add(rates);
        await expectLater(s.clearCurrencyCache(), throwsA(isA<AppException>()));
        expect(s.readCachedRate('USD')!.rate, 50);
      });
    }

    test('failed write AND failed re-read → reads fail or show no cached '
        'rate instead of the rejected value; recover when readable', () async {
      final s = await open();
      await s.saveMonth(march, [expense('exp-1', DateTime(2028, 3, 1))]);
      await s.cacheRate(usd(50, 1));
      store.refuseAllWrites = true;
      store.failReads = true;
      await expectLater(
        s.saveMonth(march, [expense('phantom', DateTime(2028, 3, 2))]),
        throwsA(isA<AppException>()),
      );
      await expectLater(s.cacheRate(usd(55, 2)), throwsA(isA<AppException>()));
      await expectLater(
        s.loadAllExpenses(),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.storageRead,
          ),
        ),
      );
      expect(s.readCachedRate('USD'), isNull, reason: 'never the unsaved 55');

      store.heal();
      expect(await ids(s), ['exp-1']);
      expect(s.readCachedRate('USD')!.rate, 50);
    });
  });
}

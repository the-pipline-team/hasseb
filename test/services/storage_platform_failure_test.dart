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

import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/constants/app_constants.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/services/currency_service.dart';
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
  /// A refused remove also makes the re-read that follows it fail.
  bool failReadsWhenRemoveRefused = false;

  /// setValue for these keys waits for the completer (a slow platform).
  final Map<String, Completer<void>> gates = {};

  static String _app(String key) => key.substring('flutter.'.length);

  void heal() {
    refuseSet.clear();
    throwSet.clear();
    refuseRemove.clear();
    throwRemove.clear();
    refuseAllWrites = false;
    failReads = false;
    failReadsWhenRemoveRefused = false;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final gate = gates[_app(key)];
    if (gate != null) await gate.future;
    if (throwSet.contains(_app(key))) throw StateError('disk error');
    if (refuseAllWrites || refuseSet.contains(_app(key))) return false;
    return _disk.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (throwRemove.contains(_app(key))) throw StateError('disk error');
    if (refuseAllWrites || refuseRemove.contains(_app(key))) {
      if (failReadsWhenRemoveRefused) failReads = true;
      return false;
    }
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

/// Startup Retry in the SAME process: the SharedPreferences singleton (and
/// its in-memory copy) is kept, unlike [open].
Future<StorageService> retry() => StorageService.create();

/// No network: every request fails like a phone in airplane mode.
class OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => throw DioException(
    requestOptions: options,
    type: DioExceptionType.connectionError,
  );

  @override
  void close({bool force = false}) {}
}

/// Noon UTC, 2 March 2028: USD quotes from that day are fresh.
final noon = DateTime.utc(2028, 3, 2, 12);

CurrencyService offlineCurrency(StorageService s) =>
    CurrencyService(s, adapter: OfflineAdapter(), clock: () => noon);

CurrencyRate usdAt(double rate, int hour) => CurrencyRate(
  currencyCode: 'USD',
  rate: rate,
  timestamp: DateTime.utc(2028, 3, 2, hour),
);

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

  group('R7-1: startup Retry in the same process', () {
    test('a refused journal removal at startup is seen again by Retry; the '
        'later save survives two cold restarts', () async {
      var s = await open();
      await s.saveMonth(march, [expense('a', DateTime(2028, 3, 1))]);
      store.refuseRemove.add(journal);
      await s.saveMonths({
        march: [expense('a', DateTime(2028, 3, 1))],
        february: [expense('b', DateTime(2028, 2, 10))],
      });
      expect(await store.stored(journal), isNotNull);

      // Cold start: recovery replays the journal, its removal is refused
      // and the re-read after it fails → startup Retry screen.
      store.failReadsWhenRemoveRefused = true;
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
      s = await retry(); // same SharedPreferences instance
      expect(await store.stored(journal), isNull);
      await s.saveMonth(march, [
        expense('a', DateTime(2028, 3, 1)),
        expense('new', DateTime(2028, 3, 3)),
      ]);
      expect(await ids(s), ['a', 'b', 'new']);
      for (var restart = 0; restart < 2; restart++) {
        s = await open();
        expect(await ids(s), ['a', 'b', 'new']);
      }
    });

    test('Retry while storage still cannot be read fails again, writes '
        'nothing', () async {
      final s = await open();
      store.refuseRemove.add(journal);
      await s.saveMonths({
        march: [expense('a', DateTime(2028, 3, 1))],
        february: [expense('b', DateTime(2028, 2, 10))],
      });
      store.failReads = true;
      await expectLater(retry(), throwsA(isA<AppException>()));
      store.heal();
      expect(await ids(await retry()), ['a', 'b']);
      expect(await store.stored(journal), isNull);
    });
  });

  group('R7-2: offline lookup recovers once storage heals', () {
    test('failed unrelated write + failed re-read, then healed → the next '
        'offline lookup returns the saved USD 50', () async {
      final s = await open();
      await s.cacheRate(usdAt(50, 1));
      store.refuseSet.add(march);
      store.failReads = true;
      await expectLater(
        s.saveMonth(march, [expense('x', DateTime(2028, 3, 1))]),
        throwsA(isA<AppException>()),
      );
      final currency = offlineCurrency(s);

      // Still unreadable: no unconfirmed value, a clean typed error.
      await expectLater(
        currency.getRate('USD'),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.rateUnavailable,
          ),
        ),
      );

      store.heal(); // no other screen loads anything
      final quote = await currency.getRate('USD');
      expect((quote.rate.rate, quote.isCached), (50.0, true));
    });
  });

  group('R7-3: a rate write the platform has not confirmed is never '
      'returned as cached', () {
    for (final outcome in ['refused', 'throws', 'accepted']) {
      test(
        'save-time lookup during a slow USD 55 write that is $outcome',
        () async {
          final s = await open();
          await s.cacheRate(usdAt(50, 1));
          final currency = offlineCurrency(s);

          final gate = store.gates[rates] = Completer<void>();
          final write = s.cacheRate(usdAt(55, 6));
          final lookup = currency.getRate('USD', forSave: true);
          await Future<void>.delayed(Duration.zero);

          if (outcome == 'refused') store.refuseSet.add(rates);
          if (outcome == 'throws') store.throwSet.add(rates);
          gate.complete();
          if (outcome == 'accepted') {
            await write;
          } else {
            await expectLater(write, throwsA(isA<AppException>()));
          }

          final quote = await lookup;
          expect(quote.isCached, isTrue);
          expect(quote.rate.rate, outcome == 'accepted' ? 55 : 50);
          expect((await open()).readCachedRate('USD')!.rate, quote.rate.rate);
        },
      );
    }
  });
}

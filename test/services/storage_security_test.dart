// test/services/storage_security_test.dart
//
// Backend security fixes from the security audit (A3, A4, A5, S1) in P1's
// storage, exception and model code. Run with:
//   flutter test test/services/storage_security_test.dart

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/constants/app_constants.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/core/utils/strict_date_time.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const march = 'expenses_2028_03';
const february = 'expenses_2028_02';
const journalKey = AppConstants.pendingWriteKey;

Future<StorageService> open([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return StorageService.create();
}

Future<String?> raw(String key) async =>
    (await SharedPreferences.getInstance()).getString(key);

Expense expense(String id, DateTime date, {String? note}) => Expense.egp(
  id: id,
  title: 'Lunch',
  amount: 35,
  category: ExpenseCategory.food,
  wallet: Wallet.cash,
  date: date,
  savedAt: date,
  note: note,
);

final lunch = expense('exp-1', DateTime(2028, 3, 1, 13));
final moved = expense('exp-1', DateTime(2028, 2, 29, 13));

void main() {
  group('A3: a bad journal never changes a month', () {
    final bad = {
      'empty March + an unknown key': {march: <Object>[], 'bad_key': 'broken'},
      'a value that is not a list': {march: <Object>[], february: 'x'},
      'a broken record': {
        march: <Object>[],
        february: [
          {'id': 'x'},
        ],
      },
      'an expense in the wrong month': {
        march: <Object>[],
        february: [lunch.toJson()],
      },
      'the same ID twice': {
        march: [lunch.toJson()],
        february: [moved.toJson()],
      },
    };
    bad.forEach((name, journal) {
      test('$name → March kept, journal quarantined, warning', () async {
        final storage = await open({
          march: jsonEncode([lunch.toJson()]),
          journalKey: jsonEncode(journal),
        });
        expect((await storage.loadAllExpenses()).value, [lunch]);
        expect(await raw(journalKey), isNull);
        expect(
          await raw('${AppConstants.backupKeyPrefix}$journalKey'),
          jsonEncode(journal),
        );
        expect(storage.recoveryWarnings.single.code, AppErrorCode.corruptData);
      });
    });

    test('unreadable journal text → quarantined, months untouched', () async {
      final storage = await open({
        march: jsonEncode([lunch.toJson()]),
        journalKey: '{not json',
      });
      expect((await storage.loadAllExpenses()).value, [lunch]);
      expect(
        await raw('${AppConstants.backupKeyPrefix}$journalKey'),
        '{not json',
      );
      expect(storage.recoveryWarnings, hasLength(1));
    });

    test(
      'a valid journal is replayed, and replaying twice is the same',
      () async {
        final journal = jsonEncode({
          march: <Object>[],
          february: [moved.toJson()],
        });
        final storage = await open({
          march: jsonEncode([lunch.toJson()]),
          journalKey: journal,
        });
        expect(storage.recoveryWarnings, isEmpty);
        expect((await storage.loadAllExpenses()).value, [moved]);
        // Crash again before the journal was removed: same journal again.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(journalKey, journal);
        expect(await storage.recoverPendingWrite(), isTrue);
        expect((await storage.loadAllExpenses()).value, [moved]);
      },
    );

    test('overlapping saves do not interleave their journals', () async {
      final storage = await open();
      final a = expense('a', DateTime(2028, 3, 2));
      final b = expense('b', DateTime(2028, 2, 2));
      await Future.wait([
        storage.saveMonths({
          march: [a],
          february: <Expense>[],
        }),
        storage.saveMonths({
          february: [b],
          march: [a],
        }),
      ]);
      final all = (await storage.loadAllExpenses()).value;
      expect(all.map((e) => e.id).toSet(), {'a', 'b'});
      expect(await raw(journalKey), isNull);
    });
  });

  group('A4: warnings never carry stored text', () {
    const secret = 'PRIVATE_TEST_ONLY';

    test('an unreadable month: no note text in toString(), no cause', () async {
      final storage = await open({march: '[{"note":"$secret"'});
      final warning = (await storage.loadMonth(march)).warnings.single;
      expect(warning.toString(), isNot(contains(secret)));
      expect(warning.cause, isNull);
    });

    test('a broken record: no note text anywhere in the warning', () async {
      final record = {...lunch.toJson(), 'note': secret, 'amount': 'x'};
      final storage = await open({
        march: jsonEncode([lunch.toJson(), record]),
      });
      final result = await storage.loadMonth(march);
      expect(result.value, hasLength(1));
      final warning = result.warnings.single;
      expect(warning.toString(), isNot(contains(secret)));
      expect(warning.message, isNot(contains(secret)));
    });

    test('unreadable settings: no stored text in the warning', () async {
      final storage = await open({AppConstants.settingsKey: '{"x":"$secret"'});
      final warning = (await storage.loadSettings()).warnings.single;
      expect(warning.toString(), isNot(contains(secret)));
    });

    test('AppException.toString prints only the type of the cause', () {
      const e = AppException(
        AppErrorCode.unknown,
        'msg',
        cause: FormatException('bad', secret),
      );
      expect(e.toString(), isNot(contains(secret)));
      expect(e.toString(), contains('FormatException'));
    });

    test('a warning says when the backup FAILED', () async {
      SharedPreferences.setMockInitialValues({march: '[broken'});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(RefusingBackupPrefs(prefs));
      final warning = (await storage.loadMonth(march)).warnings.single;
      expect(warning.message, contains('backup FAILED'));
      expect(warning.message, isNot(contains('backup kept')));
    });
  });

  group('A5: impossible stored dates are rejected', () {
    test('strict reader: rolls nothing over', () {
      for (final bad in [
        '2026-11-45T00:00:00Z',
        '2026-13-01T00:00:00Z',
        '2027-02-29T00:00:00Z',
        '2026-04-31T00:00:00Z',
        '2026-12-15T24:00:00Z',
        '2026-12-15T10:60:00Z',
        '2026-12-15',
        'yesterday',
        '2026-12-15T10:00:00+25:00',
      ]) {
        expect(tryParseStrictDateTime(bad), isNull, reason: bad);
      }
      for (final good in [
        '2028-02-29T00:00:00Z',
        '2026-12-15T00:02:31.000Z',
        '2028-03-01T13:30:00.000',
        '2028-03-01T09:00:00+02:00',
        '2026-12-15T00:02:31.123456Z',
      ]) {
        expect(tryParseStrictDateTime(good), isNotNull, reason: good);
      }
    });

    test('what toJson writes always reads back (rates and expenses)', () {
      final rate = CurrencyRate(
        currencyCode: 'USD',
        rate: 54.26,
        timestamp: DateTime.utc(2026, 12, 15, 0, 2, 31),
      );
      expect(CurrencyRate.fromJson(rate.toJson()), rate);
      expect(Expense.fromJson(lunch.toJson()), lunch);
    });

    test(
      'a cached rate dated 2026-11-45 is skipped; the valid peer stays',
      () async {
        final storage = await open({
          AppConstants.currencyCacheKey: jsonEncode({
            'USD': {
              'currencyCode': 'USD',
              'rate': 50,
              'timestamp': '2026-11-45T00:00:00Z',
            },
            'EUR': {
              'currencyCode': 'EUR',
              'rate': 58,
              'timestamp': '2026-12-01T00:00:00.000Z',
            },
          }),
        });
        expect(storage.readCachedRate('USD'), isNull);
        expect(storage.readCachedRate('EUR'), isNotNull);
      },
    );

    test('an expense dated 2028-02-30 is skipped, others load', () async {
      final bad = {
        ...lunch.toJson(),
        'id': 'bad',
        'date': '2028-02-30T12:00:00',
      };
      final storage = await open({
        march: jsonEncode([lunch.toJson(), bad]),
      });
      final result = await storage.loadMonth(march);
      expect(result.value, [lunch]);
      expect(result.hasWarnings, isTrue);
    });
  });

  group('S1: cacheRates replacement rules', () {
    CurrencyRate usd(double rate, DateTime t) =>
        CurrencyRate(currencyCode: 'USD', rate: rate, timestamp: t);
    final future = usd(50, DateTime.utc(2027, 12, 1));
    final valid = usd(54, DateTime.utc(2026, 12, 15));

    test('isReplaceable true → an older quote replaces the bad one', () async {
      final storage = await open();
      await storage.cacheRates([future]);
      await storage.cacheRates([valid], isReplaceable: (_) => true);
      expect(storage.readCachedRate('USD'), valid);
    });

    test('isReplaceable false or absent → newer-only (as before)', () async {
      final storage = await open();
      await storage.cacheRates([future]);
      await storage.cacheRates([valid], isReplaceable: (_) => false);
      expect(storage.readCachedRate('USD'), future);
      await storage.cacheRates([valid]);
      expect(storage.readCachedRate('USD'), future);
    });

    test('only the bad currency is replaced; valid peers untouched', () async {
      final eur = CurrencyRate(
        currencyCode: 'EUR',
        rate: 58,
        timestamp: DateTime.utc(2026, 12, 10),
      );
      final storage = await open();
      await storage.cacheRates([future, eur]);
      await storage.cacheRates([
        valid,
        CurrencyRate(
          currencyCode: 'EUR',
          rate: 1,
          timestamp: DateTime.utc(2026, 1, 1),
        ),
      ], isReplaceable: (q) => q.currencyCode == 'USD');
      expect(storage.readCachedRate('USD'), valid);
      expect(storage.readCachedRate('EUR'), eur);
    });

    test('equal timestamp, different quote → replaced', () async {
      final storage = await open();
      await storage.cacheRates([usd(50, valid.timestamp)]);
      await storage.cacheRates([valid]);
      expect(storage.readCachedRate('USD'), valid);
    });

    test('overlapping writes for different currencies both land', () async {
      final storage = await open();
      await Future.wait([
        storage.cacheRates([valid]),
        storage.cacheRates([
          CurrencyRate(
            currencyCode: 'GBP',
            rate: 70,
            timestamp: DateTime.utc(2026, 12, 15),
          ),
        ]),
      ]);
      expect(storage.readCachedRates().keys.toSet(), {'USD', 'GBP'});
    });
  });

  group('reviewer #1: a failed save never leaves a stale journal', () {
    final dinner = expense('exp-2', DateTime(2028, 3, 3, 20));

    test(
      'failure mid-batch → rolled back, disk unchanged, no journal',
      () async {
        final (storage, prefs) = await openFlaky({
          march: jsonEncode([lunch.toJson()]),
        });
        prefs.failing.add(february);
        await expectLater(
          storage.saveMonths({
            march: <Expense>[],
            february: [moved],
          }),
          throwsA(isA<AppException>()),
        );
        expect(await raw(journalKey), isNull);
        expect((await storage.loadAllExpenses()).value, [lunch]);

        // The user keeps going, then restarts: nothing is lost.
        prefs.failing.clear();
        await storage.saveMonth(march, [lunch, dinner]);
        final restarted = await open(
          (await SharedPreferences.getInstance())
              .getKeys()
              .fold<Map<String, Object>>({}, (m, k) {
                m[k] = (prefs.get(k))!;
                return m;
              }),
        );
        final ids = (await restarted.loadAllExpenses()).value.map((e) => e.id);
        expect(ids.toSet(), {'exp-1', 'exp-2'});
      },
    );

    test('rollback fails too → the next save finishes the journal first, '
        'and a restart never erases newer data', () async {
      final (storage, prefs) = await openFlaky({
        march: jsonEncode([lunch.toJson()]),
      });
      prefs.failing.addAll({february, march});
      await expectLater(
        storage.saveMonths({
          march: <Expense>[],
          february: [moved],
        }),
        throwsA(isA<AppException>()),
      );
      expect(await raw(journalKey), isNotNull, reason: 'kept for recovery');

      prefs.failing.clear();
      // Audit 9 R9-2: finishing the journal changes March and February, so
      // a save planned before it is refused (nothing of it written) and
      // the caller reads again; the journal is finished meanwhile.
      await expectLater(
        storage.saveMonth(march, [dinner]),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.storageWrite,
          ),
        ),
      );
      expect(await raw(journalKey), isNull);
      expect(await raw(march), isNull, reason: 'stale plan not written');
      // Planned again on what is stored now: saved.
      await storage.saveMonth(march, [dinner]);
      // Restart replays nothing now.
      expect(await storage.recoverPendingWrite(), isFalse);
      final all = (await storage.loadAllExpenses()).value;
      expect(all.map((e) => e.id).toSet(), {'exp-1', 'exp-2'});
      expect(all.firstWhere((e) => e.id == 'exp-1').monthKey, february);
    });
  });

  group('reviewer #4/#5: backups and journal checks', () {
    test('a second, different corruption is copied too, and the warning '
        'names the copy that holds it', () async {
      final storage = await open({march: '[broken-1'});
      await storage.loadMonth(march);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(march, '[broken-2');
      final warning = (await storage.loadMonth(march)).warnings.single;
      expect(await raw('backup_$march'), '[broken-1');
      expect(await raw('backup_${march}_latest'), '[broken-2');
      expect(warning.message, contains('backup_${march}_latest'));
    });

    test('the same damage twice makes no new copy', () async {
      final storage = await open({march: '[broken-1'});
      await storage.loadMonth(march);
      await storage.loadMonth(march);
      final keys = (await SharedPreferences.getInstance()).getKeys();
      expect(keys.where((k) => k.startsWith('backup_')), ['backup_$march']);
    });

    test('clearBackups removes every backup and nothing else', () async {
      final storage = await open({
        march: jsonEncode([lunch.toJson()]),
        'backup_$march': 'old',
        'backup_${march}_latest': 'older',
      });
      await storage.clearBackups();
      final keys = (await SharedPreferences.getInstance()).getKeys();
      expect(keys, {march});
    });

    test('a quarantined journal is kept if its backup failed', () async {
      SharedPreferences.setMockInitialValues({
        march: jsonEncode([lunch.toJson()]),
        journalKey: '{not json',
      });
      final storage = StorageService(
        RefusingBackupPrefs(await SharedPreferences.getInstance()),
      );
      await storage.recoverPendingWrite();
      expect(await raw(journalKey), '{not json');
      expect(storage.recoveryWarnings.single.message, contains('FAILED'));
    });

    test(
      'a one-month journal is never replayed (it would delete March)',
      () async {
        final storage = await open({
          march: jsonEncode([lunch.toJson()]),
          journalKey: jsonEncode({march: <Object>[]}),
        });
        expect((await storage.loadAllExpenses()).value, [lunch]);
        expect(storage.recoveryWarnings, hasLength(1));
      },
    );
  });

  group('reviewer #9: serialization is really tested', () {
    test('overlapping cacheRates with slow writes both land', () async {
      final (storage, prefs) = await openFlaky();
      prefs.slow = true;
      await Future.wait([
        storage.cacheRates([
          CurrencyRate(
            currencyCode: 'USD',
            rate: 54,
            timestamp: DateTime.utc(2026, 12, 15),
          ),
        ]),
        storage.cacheRates([
          CurrencyRate(
            currencyCode: 'GBP',
            rate: 70,
            timestamp: DateTime.utc(2026, 12, 15),
          ),
        ]),
      ]);
      expect(storage.readCachedRates().keys.toSet(), {'USD', 'GBP'});
    });
  });

  group('reviewer #8: the rate cache is decoded once per stored text', () {
    final usd = CurrencyRate(
      currencyCode: 'USD',
      rate: 54,
      timestamp: DateTime.utc(2026, 12, 15),
    );

    test('repeated reads decode once; a change is seen at once', () async {
      final (storage, prefs) = await openFlaky();
      await storage.cacheRates([usd]);
      prefs.getStringCalls = 0;
      final first = storage.readCachedRate('USD');
      expect(first, usd);
      for (var i = 0; i < 9; i++) {
        // A decode builds new objects; the same instance means no decode.
        expect(identical(storage.readCachedRate('USD'), first), isTrue);
      }
      expect(prefs.getStringCalls, 10, reason: 'text checked every read');

      // Another writer changes the text behind the service's back.
      final eur = CurrencyRate(
        currencyCode: 'EUR',
        rate: 58,
        timestamp: DateTime.utc(2026, 12, 15),
      );
      await prefs.setString(
        AppConstants.currencyCacheKey,
        jsonEncode({'EUR': eur.toJson()}),
      );
      expect(storage.readCachedRate('USD'), isNull);
      expect(storage.readCachedRate('EUR'), eur);

      await storage.clearCurrencyCache();
      expect(storage.readCachedRate('EUR'), isNull);
    });

    test('readCachedRates returns a copy callers may change', () async {
      final storage = await open();
      await storage.cacheRates([usd]);
      storage.readCachedRates().clear();
      expect(storage.readCachedRate('USD'), usd);
    });
  });

  group('R5-1: a save uses the records it validated, at call time', () {
    final feb = expense('exp-9', DateTime(2028, 2, 10));

    test(
      'clearing the caller\'s list after saveMonth changes nothing',
      () async {
        final storage = await open();
        final draft = [lunch];
        final pending = storage.saveMonth(march, draft);
        draft.clear();
        await pending;
        expect((await storage.loadAllExpenses()).value, [lunch]);
      },
    );

    test('replacing a map entry after saveMonths changes nothing', () async {
      final storage = await open();
      final months = {
        march: [lunch],
        february: [feb],
      };
      final pending = storage.saveMonths(months);
      months[march] = <Expense>[];
      months.remove(february);
      await pending;
      final ids = (await storage.loadAllExpenses()).value.map((e) => e.id);
      expect(ids.toSet(), {'exp-1', 'exp-9'});
    });

    test('adding an invalid record after the call is not saved', () async {
      final storage = await open();
      final draft = [lunch];
      final pending = storage.saveMonth(march, draft);
      draft.add(feb); // belongs to February: would fail validation
      await pending;
      expect((await storage.loadAllExpenses()).value, [lunch]);
    });

    test('clearing the list passed to cacheRates changes nothing', () async {
      final storage = await open();
      final rates = [
        CurrencyRate(
          currencyCode: 'USD',
          rate: 54,
          timestamp: DateTime.utc(2026, 12, 15),
        ),
      ];
      final pending = storage.cacheRates(rates);
      rates.clear();
      await pending;
      expect(storage.readCachedRate('USD'), isNotNull);
    });
  });

  group('R5-2: journal cleanup failure never disagrees with the result', () {
    final dinner = expense('exp-2', DateTime(2028, 3, 3, 20));

    for (final mode in ['refused', 'throws']) {
      test('final cleanup $mode → save succeeds; later saves stay '
          'consistent; each ID once after restart', () async {
        final (storage, prefs) = await openFlaky({
          march: jsonEncode([lunch.toJson()]),
        });
        final block = mode == 'refused'
            ? prefs.refuseRemove
            : prefs.throwRemove;
        block.add(journalKey);

        // Committed: no error, both months written.
        await storage.saveMonths({
          march: <Expense>[],
          february: [moved],
        });
        expect((await storage.loadAllExpenses()).value, [moved]);
        expect(await raw(journalKey), isNotNull, reason: 'left for later');

        // A later save cannot remove the journal → fails BEFORE changing
        // anything.
        await expectLater(
          storage.saveMonth(march, [dinner]),
          throwsA(isA<AppException>()),
        );
        expect((await storage.loadAllExpenses()).value, [moved]);

        // Cleanup works again → the later save goes through.
        block.clear();
        await storage.saveMonth(march, [dinner]);
        expect(await raw(journalKey), isNull);
        expect(await storage.recoverPendingWrite(), isFalse);
        final all = (await storage.loadAllExpenses()).value;
        expect(all.map((e) => e.id).toList()..sort(), ['exp-1', 'exp-2']);
        expect(all.firstWhere((e) => e.id == 'exp-1').monthKey, february);
      });
    }

    test(
      'failed save, rollback done, journal cannot be removed → the '
      'journal is replaced by the restored state, never re-applied',
      () async {
        final (storage, prefs) = await openFlaky({
          march: jsonEncode([lunch.toJson()]),
        });
        prefs.failing.add(february);
        prefs.refuseRemove.add(journalKey);
        await expectLater(
          storage.saveMonths({
            march: <Expense>[],
            february: [moved],
          }),
          throwsA(isA<AppException>()),
        );
        expect((await storage.loadAllExpenses()).value, [lunch]);

        // Restart / next save finishes that journal: still no move.
        prefs.failing.clear();
        prefs.refuseRemove.clear();
        await storage.recoverPendingWrite();
        expect((await storage.loadAllExpenses()).value, [lunch]);
        expect(await raw(journalKey), isNull);
      },
    );
  });

  group('R5-4: clearing the cache is queued with writes', () {
    final usd = CurrencyRate(
      currencyCode: 'USD',
      rate: 50,
      timestamp: DateTime.utc(2026, 12, 15),
    );

    test('write then clear (not awaited in between) → empty', () async {
      final (storage, prefs) = await openFlaky();
      prefs.slow = true;
      final write = storage.cacheRate(usd);
      await storage.clearCurrencyCache();
      await write;
      expect(storage.readCachedRates(), isEmpty);
    });

    test('clear then write → the new rate stays', () async {
      final (storage, prefs) = await openFlaky();
      prefs.slow = true;
      await storage.cacheRate(usd);
      final clear = storage.clearCurrencyCache();
      await storage.cacheRate(usd);
      await clear;
      expect(storage.readCachedRate('USD'), usd);
    });
  });
}

/// SharedPreferences that refuses (returns false for) writes to backup keys,
/// like a full disk. Only the methods StorageService uses are forwarded.
class RefusingBackupPrefs implements SharedPreferences {
  RefusingBackupPrefs(this._inner);
  final SharedPreferences _inner;

  @override
  Future<bool> setString(String key, String value) async =>
      key.startsWith(AppConstants.backupKeyPrefix)
      ? false
      : _inner.setString(key, value);

  @override
  bool containsKey(String key) => _inner.containsKey(key);

  @override
  Object? get(String key) => _inner.get(key);

  @override
  String? getString(String key) => _inner.getString(key);

  @override
  Set<String> getKeys() => _inner.getKeys();

  @override
  Future<void> reload() => _inner.reload();

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// SharedPreferences whose writes can fail per key ([failing]: setString
/// throws, like a full disk) and land only after a delay ([slow]), so an
/// unserialized read-modify-write would lose an update (reviewer #9).
class FlakyPrefs implements SharedPreferences {
  FlakyPrefs(this._inner);
  final SharedPreferences _inner;
  final Set<String> failing = {};
  final Set<String> refuseRemove = {}; // remove returns false
  final Set<String> throwRemove = {}; // remove throws
  bool slow = false;
  int getStringCalls = 0;

  @override
  Future<bool> setString(String key, String value) async {
    if (failing.contains(key)) throw StateError('disk full');
    if (slow) await Future<void>.delayed(const Duration(milliseconds: 5));
    return _inner.setString(key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (throwRemove.contains(key)) throw StateError('disk error');
    if (refuseRemove.contains(key)) return false;
    if (slow) await Future<void>.delayed(const Duration(milliseconds: 5));
    return _inner.remove(key);
  }

  @override
  bool containsKey(String key) => _inner.containsKey(key);

  @override
  Object? get(String key) => _inner.get(key);

  @override
  String? getString(String key) {
    getStringCalls++;
    return _inner.getString(key);
  }

  @override
  Set<String> getKeys() => _inner.getKeys();

  @override
  Future<void> reload() => _inner.reload();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<(StorageService, FlakyPrefs)> openFlaky([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = FlakyPrefs(await SharedPreferences.getInstance());
  return (StorageService(prefs), prefs);
}

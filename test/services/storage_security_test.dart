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
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

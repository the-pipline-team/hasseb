// test/services/storage_service_test.dart
//
// Owner: P1 — Core and Data (task P1-T2 tests)
// Run with:  flutter test test/services/storage_service_test.dart
//
// `SharedPreferences.setMockInitialValues` replaces real device storage with
// an in-memory map, so these tests run on any computer without a phone.

import 'dart:convert';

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

const march = 'expenses_2028_03';
const february = 'expenses_2028_02';

/// Starts a fresh in-memory storage with [values] and opens the service.
Future<StorageService> openStorage([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return StorageService.create();
}

/// Simulates closing and reopening the app: copies everything currently
/// stored into a brand-new storage instance.
Future<StorageService> restart() async {
  final prefs = await SharedPreferences.getInstance();
  final snapshot = <String, Object>{
    for (final key in prefs.getKeys()) key: prefs.get(key)!,
  };
  return openStorage(snapshot);
}

Future<String?> rawValue(String key) async =>
    (await SharedPreferences.getInstance()).getString(key);

Expense expense(String id, DateTime date, {double amount = 35}) => Expense.egp(
  id: id,
  title: 'Lunch',
  amount: amount,
  category: ExpenseCategory.food,
  wallet: Wallet.cash,
  date: date,
  savedAt: DateTime(2028, 3, 1, 12),
);

final lunch = expense('exp-1', DateTime(2028, 3, 1, 13));

Matcher throwsAppError(AppErrorCode code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('settings', () {
    test('first launch returns initial settings without warnings', () async {
      final storage = await openStorage();
      final result = await storage.loadSettings();
      expect(result.value, AppSettings.initial());
      expect(result.hasWarnings, isFalse);
    });

    test('saved settings survive a restart', () async {
      final settings = AppSettings(
        monthlyBudget: 3100,
        allowanceDay: 1,
        isOnboarded: true,
      );
      await (await openStorage()).saveSettings(settings);
      final result = await (await restart()).loadSettings();
      expect(result.value, settings);
    });

    test('corrupt settings reset with a warning and a backup', () async {
      final storage = await openStorage({AppConstants.settingsKey: 'not json'});
      final result = await storage.loadSettings();
      expect(result.value, AppSettings.initial());
      expect(result.warnings.single.code, AppErrorCode.corruptData);
      expect(await rawValue('backup_settings'), 'not json');
    });

    test('settings stored with the wrong type do not crash', () async {
      final storage = await openStorage({AppConstants.settingsKey: 42});
      final result = await storage.loadSettings();
      expect(result.value.isOnboarded, isFalse);
      expect(result.hasWarnings, isTrue);
    });
  });

  group('expenses', () {
    test('an empty install has no expenses', () async {
      final result = await (await openStorage()).loadAllExpenses();
      expect(result.value, isEmpty);
      expect(result.hasWarnings, isFalse);
    });

    test('a saved expense survives restart with the same ID once', () async {
      await (await openStorage()).saveMonth(march, [lunch]);
      final storage = await restart();
      expect(storage.storedMonthKeys(), [march]);
      final result = await storage.loadAllExpenses();
      expect(result.value, [lunch]);
    });

    test(
      'saving one month leaves other months byte-for-byte unchanged',
      () async {
        final feb = expense('exp-feb', DateTime(2028, 2, 10));
        final storage = await openStorage();
        await storage.saveMonth(february, [feb]);
        final before = await rawValue(february);

        await storage.saveMonth(march, [lunch]);
        expect(await rawValue(february), before);
      },
    );

    test('one broken record is skipped; the rest of the month loads', () async {
      final storage = await openStorage({
        march: jsonEncode([
          lunch.toJson(),
          {'id': 'broken'},
        ]),
      });
      final result = await storage.loadMonth(march);
      expect(result.value, [lunch]);
      expect(result.warnings.single.code, AppErrorCode.corruptData);
      expect(await rawValue('backup_$march'), isNotNull);
    });

    test('an unreadable month does not affect other months', () async {
      final storage = await openStorage({
        february: '{{{ not json',
        march: jsonEncode([lunch.toJson()]),
      });
      final result = await storage.loadAllExpenses();
      expect(result.value, [lunch]);
      expect(result.warnings, hasLength(1));
      // The damaged month is preserved, not erased.
      expect(await rawValue(february), '{{{ not json');
    });

    test('an empty list removes the month key', () async {
      final storage = await openStorage();
      await storage.saveMonth(march, [lunch]);
      await storage.saveMonth(march, []);
      expect(storage.storedMonthKeys(), isEmpty);
    });

    test('rejects an expense saved under the wrong month', () async {
      final storage = await openStorage();
      await expectLater(
        () => storage.saveMonth(february, [lunch]),
        throwsAppError(AppErrorCode.invalidData),
      );
    });

    test('rejects the same ID in two months of one write', () async {
      final storage = await openStorage();
      final moved = lunch.copyWith(date: DateTime(2028, 2, 29));
      await expectLater(
        () => storage.saveMonths({
          march: [lunch],
          february: [moved],
        }),
        throwsAppError(AppErrorCode.invalidData),
      );
    });

    test('rejects an invalid month key', () async {
      final storage = await openStorage();
      await expectLater(
        () => storage.loadMonth('expenses_2028_13'),
        throwsAppError(AppErrorCode.invalidData),
      );
    });
  });

  group('cross-month move', () {
    final moved = lunch.copyWith(date: DateTime(2028, 2, 29));

    test('moving 1 March → 29 February leaves exactly one copy', () async {
      final storage = await openStorage();
      await storage.saveMonth(march, [lunch]);

      await storage.saveMonths({
        march: [],
        february: [moved],
      });

      final result = await (await restart()).loadAllExpenses();
      expect(result.value, [moved]);
      expect(result.value.single.id, lunch.id);
      expect(await rawValue(march), isNull);
      expect(await rawValue(AppConstants.pendingWriteKey), isNull);
    });

    test('an interrupted move is finished on the next start', () async {
      // State after a crash: March still has Lunch, February not written
      // yet, but the journal describes the intended result.
      final storage = await openStorage({
        march: jsonEncode([lunch.toJson()]),
        AppConstants.pendingWriteKey: jsonEncode({
          march: <Object>[],
          february: [moved.toJson()],
        }),
      });

      final result = await storage.loadAllExpenses();
      expect(result.value, [moved]);
      expect(await rawValue(AppConstants.pendingWriteKey), isNull);
    });

    test('an ID stored in two months loads once with a warning', () async {
      final storage = await openStorage({
        march: jsonEncode([lunch.toJson()]),
        february: jsonEncode([moved.toJson()]),
      });
      final result = await storage.loadAllExpenses();
      expect(result.value, hasLength(1));
      expect(result.hasWarnings, isTrue);
    });
  });

  group('currency cache', () {
    final older = CurrencyRate(
      currencyCode: 'USD',
      rate: 48,
      timestamp: DateTime.utc(2028, 3, 1, 9),
    );
    final newer = CurrencyRate(
      currencyCode: 'USD',
      rate: 49,
      timestamp: DateTime.utc(2028, 3, 2, 9),
    );

    test('a cached rate survives restart with its real timestamp', () async {
      await (await openStorage()).cacheRate(older);
      final cached = (await restart()).readCachedRate('usd');
      expect(cached, older);
      expect(cached!.timestamp, older.timestamp);
    });

    test('an older quote never replaces a newer one', () async {
      final storage = await openStorage();
      await storage.cacheRate(newer);
      await storage.cacheRate(older);
      expect(storage.readCachedRate('USD'), newer);
    });

    test(
      'a missing or corrupt cache returns null instead of crashing',
      () async {
        expect((await openStorage()).readCachedRate('EUR'), isNull);
        final storage = await openStorage({
          AppConstants.currencyCacheKey: 'garbage',
        });
        expect(storage.readCachedRate('USD'), isNull);
      },
    );
  });

  group('AppException', () {
    test('wrap keeps an existing AppException unchanged', () {
      const original = AppException(AppErrorCode.timeout, 'slow');
      final wrapped = AppException.wrap(original, StackTrace.current);
      expect(identical(wrapped, original), isTrue);
    });

    test('wrap converts other errors and keeps the cause', () {
      final error = StateError('boom');
      final wrapped = AppException.wrap(
        error,
        StackTrace.current,
        code: AppErrorCode.network,
      );
      expect(wrapped.code, AppErrorCode.network);
      expect(wrapped.cause, error);
      expect(wrapped.isRetryable, isTrue);
    });

    test('corrupt data is not retryable', () {
      const error = AppException(AppErrorCode.corruptData, 'bad');
      expect(error.isRetryable, isFalse);
      expect(error.userMessage, isNotEmpty);
    });
  });
}

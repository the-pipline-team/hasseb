// test/models/models_test.dart
//
// Owner: P1 — Core and Data (task P1-T1 tests)
// Run with:  flutter test test/models/models_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';

void main() {
  // Fixed dates from the shared offline acceptance scenario (TASKS.md).
  final march1 = DateTime(2028, 3, 1, 13, 30);
  final savedAt = DateTime(2028, 3, 1, 13, 31);

  Expense lunch({String? note}) => Expense.egp(
    id: 'exp-1',
    title: 'Lunch',
    amount: 35,
    category: ExpenseCategory.food,
    wallet: Wallet.cash,
    date: march1,
    savedAt: savedAt,
    note: note,
  );

  group('enums', () {
    test('known values round-trip through JSON', () {
      for (final c in ExpenseCategory.values) {
        expect(ExpenseCategory.fromJson(c.toJson()), c);
      }
      for (final w in Wallet.values) {
        expect(Wallet.fromJson(w.toJson()), w);
      }
    });

    test('unknown non-empty values fall back safely', () {
      expect(ExpenseCategory.fromJson('crypto'), ExpenseCategory.other);
      expect(ExpenseCategory.tryParse(42), isNull);
      expect(Wallet.fromJson('gold'), Wallet.cash);
    });

    test('missing, null, empty or non-string values throw', () {
      for (final bad in <Object?>[null, '', '   ', 42, true]) {
        expect(() => ExpenseCategory.fromJson(bad), throwsFormatException);
        expect(() => Wallet.fromJson(bad), throwsFormatException);
      }
    });
  });

  group('Expense', () {
    test('EGP expense uses rate 1 and amountInEgp == amount', () {
      final e = lunch();
      expect(e.currencyCode, 'EGP');
      expect(e.exchangeRate, 1);
      expect(e.amountInEgp, 35);
      expect(e.isEgp, isTrue);
    });

    test('JSON round-trip keeps every field', () {
      final e = lunch(note: 'with friends');
      expect(Expense.fromJson(e.toJson()), e);
    });

    test('whole numbers in JSON are read as doubles', () {
      final json = lunch().toJson()
        ..['amount'] = 35
        ..['amountInEgp'] = 35;
      expect(Expense.fromJson(json).amount, 35.0);
    });

    test('nullable note: null, empty and missing all mean no note', () {
      expect(lunch().toJson()['note'], isNull);
      expect(lunch(note: '   ').note, isNull);
      final json = lunch().toJson()..remove('note');
      expect(Expense.fromJson(json).note, isNull);
    });

    test('copyWith(clearNote: true) removes the note', () {
      expect(lunch(note: 'x').copyWith(clearNote: true).note, isNull);
    });

    test('unknown category in stored data becomes other, not an error', () {
      final json = lunch().toJson()..['category'] = 'unknown_future_value';
      expect(Expense.fromJson(json).category, ExpenseCategory.other);
    });

    test('missing or null category/wallet throw FormatException', () {
      for (final field in ['category', 'wallet']) {
        final missing = lunch().toJson()..remove(field);
        final nulled = lunch().toJson()..[field] = null;
        final wrongType = lunch().toJson()..[field] = 7;
        expect(() => Expense.fromJson(missing), throwsFormatException);
        expect(() => Expense.fromJson(nulled), throwsFormatException);
        expect(() => Expense.fromJson(wrongType), throwsFormatException);
      }
    });

    test('unknown wallet in stored data becomes cash, not an error', () {
      final json = lunch().toJson()..['wallet'] = 'crypto_wallet';
      expect(Expense.fromJson(json).wallet, Wallet.cash);
    });

    test('missing or wrongly typed fields throw FormatException', () {
      final missingId = lunch().toJson()..remove('id');
      final badAmount = lunch().toJson()..['amount'] = 'thirty five';
      final badDate = lunch().toJson()..['date'] = 'yesterday';
      expect(() => Expense.fromJson(missingId), throwsFormatException);
      expect(() => Expense.fromJson(badAmount), throwsFormatException);
      expect(() => Expense.fromJson(badDate), throwsFormatException);
    });

    test('contract violations throw FormatException when loading', () {
      final negative = lunch().toJson()
        ..['amount'] = -5
        ..['amountInEgp'] = -5;
      final egpWrongRate = lunch().toJson()..['exchangeRate'] = 2;
      expect(() => Expense.fromJson(negative), throwsFormatException);
      expect(() => Expense.fromJson(egpWrongRate), throwsFormatException);
    });

    test('foreign expense snapshots the rate and its timestamp', () {
      final quote = CurrencyRate(
        currencyCode: 'usd',
        rate: 48.5,
        timestamp: DateTime.utc(2028, 3, 1, 9),
      );
      final e = Expense.foreign(
        id: 'exp-2',
        title: 'Course',
        amount: 10,
        rate: quote,
        category: ExpenseCategory.studyMaterials,
        wallet: Wallet.card,
        date: march1,
      );
      expect(e.currencyCode, 'USD');
      expect(e.exchangeRate, 48.5);
      expect(e.amountInEgp, 485);
      expect(e.exchangeRateTimestamp, quote.timestamp);
      // Purchase date and rate timestamp stay separate.
      expect(e.date, march1);

      // A title-only edit keeps the original snapshot.
      final edited = e.copyWith(title: 'Online course');
      expect(edited.exchangeRate, 48.5);
      expect(edited.amountInEgp, 485);
      expect(edited.exchangeRateTimestamp, quote.timestamp);
      expect(edited.id, e.id);
    });

    test('monthKey follows the purchase date', () {
      expect(lunch().monthKey, 'expenses_2028_03');
      final moved = lunch().copyWith(date: DateTime(2028, 2, 29));
      expect(moved.monthKey, 'expenses_2028_02');
      expect(moved.id, 'exp-1');
    });
  });

  group('CurrencyRate', () {
    test('round-trips and rejects impossible values', () {
      final quote = CurrencyRate(
        currencyCode: 'EUR',
        rate: 52.1,
        timestamp: DateTime.utc(2028, 3, 1),
      );
      expect(CurrencyRate.fromJson(quote.toJson()), quote);
      expect(
        () => CurrencyRate.fromJson({...quote.toJson(), 'rate': 0}),
        throwsFormatException,
      );
      expect(
        () => CurrencyRate.fromJson({...quote.toJson(), 'currencyCode': 'X'}),
        throwsFormatException,
      );
    });
  });

  group('AppSettings', () {
    test('initial settings are not onboarded', () {
      final s = AppSettings.initial();
      expect(s.isOnboarded, isFalse);
      expect(s.themeMode, AppThemeMode.system);
    });

    test('round-trip and theme fallback', () {
      final s = AppSettings(
        monthlyBudget: 3100,
        allowanceDay: 1,
        isOnboarded: true,
        themeMode: AppThemeMode.dark,
      );
      expect(AppSettings.fromJson(s.toJson()), s);
      final json = s.toJson()..['themeMode'] = 'purple';
      expect(AppSettings.fromJson(json).themeMode, AppThemeMode.system);
    });

    test('allowance day must be 1–28', () {
      expect(AppSettings.isValidAllowanceDay(28), isTrue);
      expect(AppSettings.isValidAllowanceDay(29), isFalse);
      final json = {
        'monthlyBudget': 3100,
        'allowanceDay': 29,
        'isOnboarded': true,
      };
      expect(() => AppSettings.fromJson(json), throwsFormatException);
    });

    test(
      'AppLocale serialization, RTL flag, and backward-compatible default',
      () {
        expect(AppLocale.en.code, 'en');
        expect(AppLocale.en.isRtl, isFalse);
        expect(AppLocale.en.toLocale().languageCode, 'en');

        expect(AppLocale.ar.code, 'ar');
        expect(AppLocale.ar.isRtl, isTrue);
        expect(AppLocale.ar.toLocale().languageCode, 'ar');

        expect(AppLocale.fromJson('en'), AppLocale.en);
        expect(AppLocale.fromJson('ar'), AppLocale.ar);
        expect(AppLocale.fromJson(null), AppLocale.en);
        expect(AppLocale.fromJson('fr'), AppLocale.en);
        expect(AppLocale.fromJson(123), AppLocale.en);

        expect(AppSettings.initial().locale, AppLocale.en);

        final arSettings = AppSettings(
          monthlyBudget: 3100,
          allowanceDay: 5,
          isOnboarded: true,
          themeMode: AppThemeMode.dark,
          locale: AppLocale.ar,
        );
        expect(AppSettings.fromJson(arSettings.toJson()), arSettings);
        expect(
          arSettings == arSettings.copyWith(locale: AppLocale.en),
          isFalse,
        );

        // Legacy JSON without a `locale` key defaults safely to AppLocale.en.
        final legacyJson = arSettings.toJson()..remove('locale');
        final decodedLegacy = AppSettings.fromJson(legacyJson);
        expect(decodedLegacy.locale, AppLocale.en);
        expect(decodedLegacy.monthlyBudget, 3100);
        expect(decodedLegacy.themeMode, AppThemeMode.dark);
      },
    );
  });
}

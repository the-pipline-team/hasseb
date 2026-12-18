// test/core/expense_validator_test.dart
//
// Run with:  flutter test test/core/expense_validator_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/validators/expense_validator.dart';

void main() {
  group('title', () {
    test('valid title passes', () {
      expect(ExpenseValidator.title('Lunch'), null);
    });

    test('empty, null, or whitespace fails', () {
      expect(ExpenseValidator.title(null), 'Title is required');
      expect(ExpenseValidator.title(''), 'Title is required');
      expect(ExpenseValidator.title('   '), 'Title is required');
    });

    test('too long fails', () {
      expect(
        ExpenseValidator.title('a' * (ExpenseValidator.maxTitleLength + 1)),
        'Title must be at most 100 characters',
      );
      expect(
        ExpenseValidator.title('a' * ExpenseValidator.maxTitleLength),
        null,
      );
    });
  });

  group('amount', () {
    test('valid amounts pass', () {
      expect(ExpenseValidator.amount('35'), null);
      expect(ExpenseValidator.amount('12.50'), null);
      expect(ExpenseValidator.amount('0.5'), null);
      expect(ExpenseValidator.amount('١٢٠'), null); // Arabic-Indic digits
      expect(ExpenseValidator.amount('١٢٥٫٥٠'), null); // Arabic decimal mark
    });

    test('required', () {
      expect(ExpenseValidator.amount(null), 'Amount is required');
      expect(ExpenseValidator.amount(''), 'Amount is required');
      expect(ExpenseValidator.amount('   '), 'Amount is required');
    });

    test('zero or negative fails', () {
      expect(ExpenseValidator.amount('0'), 'Enter an amount greater than 0');
      expect(ExpenseValidator.amount('-5'), 'Enter an amount greater than 0');
    });

    test('more than 2 decimals fails', () {
      expect(ExpenseValidator.amount('1.234'), 'Use at most 2 decimal places');
      expect(ExpenseValidator.amount('١٫٢٣٤'), 'Use at most 2 decimal places');
      expect(ExpenseValidator.amount('12.5'), null);
    });

    test('non-numeric fails', () {
      expect(ExpenseValidator.amount('abc'), 'Enter a valid amount');
    });

    test('too large fails', () {
      expect(
        ExpenseValidator.amount((ExpenseValidator.maxAmount + 1).toString()),
        'Amount is too large',
      );
    });
  });

  group('parseAmount', () {
    test('parses valid numbers', () {
      expect(ExpenseValidator.parseAmount('35'), 35);
      expect(ExpenseValidator.parseAmount('12.5'), 12.5);
      expect(ExpenseValidator.parseAmount('١٢٠'), 120);
      expect(ExpenseValidator.parseAmount('١٢٥٫٧٥'), 125.75);
    });

    test('returns null for empty or invalid', () {
      expect(ExpenseValidator.parseAmount(null), null);
      expect(ExpenseValidator.parseAmount(''), null);
      expect(ExpenseValidator.parseAmount('abc'), null);
    });
  });

  group('monthlyBudget', () {
    test('valid budget passes', () {
      expect(ExpenseValidator.monthlyBudget('500'), null);
      expect(ExpenseValidator.monthlyBudget('2500.50'), null);
      expect(ExpenseValidator.monthlyBudget('٢٥٠٠٫٥'), null);
    });

    test('required and positive', () {
      expect(ExpenseValidator.monthlyBudget(null), 'Budget is required');
      expect(
        ExpenseValidator.monthlyBudget('0'),
        'Enter a budget greater than 0',
      );
      expect(ExpenseValidator.monthlyBudget('abc'), 'Enter a valid budget');
    });

    test('more than 2 decimals fails', () {
      expect(
        ExpenseValidator.monthlyBudget('2500.555'),
        'Use at most 2 decimal places',
      );
      expect(
        ExpenseValidator.monthlyBudget('٢٥٠٠٫٥٥٥'),
        'Use at most 2 decimal places',
      );
    });

    test('too large fails', () {
      expect(
        ExpenseValidator.monthlyBudget(
          (ExpenseValidator.maxAmount + 1).toString(),
        ),
        'Budget is too large',
      );
    });
  });

  group('allowanceDay', () {
    test('valid days pass', () {
      expect(ExpenseValidator.allowanceDay('1'), null);
      expect(ExpenseValidator.allowanceDay('15'), null);
      expect(ExpenseValidator.allowanceDay('28'), null);
    });

    test('required', () {
      expect(ExpenseValidator.allowanceDay(null), 'Day is required');
      expect(ExpenseValidator.allowanceDay(''), 'Day is required');
    });

    test('0 and 29 fail', () {
      expect(
        ExpenseValidator.allowanceDay('0'),
        'Day must be between 1 and 28',
      );
      expect(
        ExpenseValidator.allowanceDay('29'),
        'Day must be between 1 and 28',
      );
    });

    test('non-integer fails', () {
      expect(ExpenseValidator.allowanceDay('1.5'), 'Enter a whole day');
      expect(ExpenseValidator.allowanceDay('abc'), 'Enter a whole day');
    });
  });

  group('note', () {
    test('optional: null and empty pass', () {
      expect(ExpenseValidator.note(null), null);
      expect(ExpenseValidator.note(''), null);
    });

    test('short note passes', () {
      expect(ExpenseValidator.note('Bought with cash'), null);
    });

    test('too long fails', () {
      expect(
        ExpenseValidator.note('a' * (ExpenseValidator.maxNoteLength + 1)),
        'Note must be at most 500 characters',
      );
    });
  });
}

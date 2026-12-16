// test/logic/quick_add_parser_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T2 / P2-T5)
// Run with:  flutter test test/logic/quick_add_parser_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/logic/quick_add_parser.dart';

void main() {
  test('English: "lunch 35"', () {
    final result = parseQuickAdd('lunch 35')!;
    expect(result.title, 'lunch');
    expect(result.amount, 35);
    expect(result.category, ExpenseCategory.food);
    expect(result.isComplete, isTrue);
  });

  test('amount first: "35 lunch"', () {
    final result = parseQuickAdd('35 lunch')!;
    expect(result.title, 'lunch');
    expect(result.amount, 35);
  });

  test('Arabic digits: "اوبر ١٢٠"', () {
    final result = parseQuickAdd('اوبر ١٢٠')!;
    expect(result.amount, 120);
    expect(result.category, ExpenseCategory.transport);
  });

  test('Persian digits and Arabic decimal mark: "قهوة ۲۵٫۵"', () {
    final result = parseQuickAdd('قهوة ۲۵٫۵')!;
    expect(result.amount, 25.5);
    expect(result.category, ExpenseCategory.food);
  });

  test('Arabic "ال" prefix: "الأكل 50"', () {
    expect(parseQuickAdd('الأكل 50')!.category, ExpenseCategory.food);
  });

  test('thousands comma: "rent 1,500"', () {
    final result = parseQuickAdd('rent 1,500')!;
    expect(result.amount, 1500);
    expect(result.category, ExpenseCategory.bills);
  });

  test('case does not matter: "UBER 80"', () {
    expect(parseQuickAdd('UBER 80')!.category, ExpenseCategory.transport);
  });

  test('unknown word → category null, so P4 opens the form', () {
    final result = parseQuickAdd('gift 50')!;
    expect(result.category, isNull);
    expect(result.isComplete, isFalse);
  });

  test('only a number → empty title, not complete', () {
    final result = parseQuickAdd('35')!;
    expect(result.title, '');
    expect(result.isComplete, isFalse);
  });

  test('leading dot: "lunch .5" and Arabic "قهوة ٫٥" → 0.5', () {
    expect(parseQuickAdd('lunch .5')!.amount, 0.5);
    expect(parseQuickAdd('قهوة ٫٥')!.amount, 0.5);
  });

  test('doubtful input → amount found but the form must open', () {
    // Each row: input → expected amount. None may be saved directly.
    const doubtful = {
      'lunch \$35': 35.0, // foreign currency sign
      'coffee 35 usd': 35.0, // foreign currency code
      'coffee 35 USD': 35.0, // case does not matter
      'coffee 35 dollars': 35.0, // plural
      'lunch 35 بالدولار': 35.0, // Arabic with prefix
      'lunch 12.345': 12.345, // more than 2 decimals
      'lunch 1.2,345': 1.2345, // broken grouping
      'lunch 1.2,300': 1.23, // broken grouping, trailing zeros
      'lunch 35%': 35.0, // percent sign
    };
    doubtful.forEach((input, amount) {
      final result = parseQuickAdd(input);
      expect(result, isNotNull, reason: input);
      expect(result!.amount, amount, reason: input);
      expect(result.isComplete, isFalse, reason: input);
    });
  });

  test('normal decimals stay complete: "lunch 1.15"', () {
    // 1.15 * 100 is 114.999... as a double; decimals are counted on the text.
    expect(parseQuickAdd('lunch 1.15')!.isComplete, isTrue);
    expect(parseQuickAdd('lunch 35.')!.title, 'lunch');
  });

  test('no valid amount → null', () {
    expect(parseQuickAdd('lunch'), isNull);
    expect(parseQuickAdd(''), isNull);
    expect(parseQuickAdd('lunch 0'), isNull);
    expect(parseQuickAdd('lunch 99999999'), isNull);
    expect(parseQuickAdd('lunch 0.004'), isNull); // less than 1 piastre
  });

  test('negative amount → null', () {
    expect(parseQuickAdd('lunch -35'), isNull);
    expect(parseQuickAdd('-35 lunch'), isNull);
  });

  test('hyphen separator: "bus-35"', () {
    final result = parseQuickAdd('bus-35')!;
    expect(result.title, 'bus');
    expect(result.amount, 35);
    expect(result.isComplete, isTrue);
  });

  test('two numbers → not complete, user checks the form', () {
    final result = parseQuickAdd('2 coffee 15')!;
    expect(result.amount, 2);
    expect(result.isComplete, isFalse);
    expect(parseQuickAdd('uber 50 + metro 10')!.isComplete, isFalse);
  });

  test('decimal comma is never read as thousands: "lunch 12,50"', () {
    final result = parseQuickAdd('lunch 12,50')!;
    expect(result.amount, 12);
    expect(result.isComplete, isFalse);
  });

  test('Arabic thousands mark: "ايجار ١٬٥٠٠"', () {
    final result = parseQuickAdd('ايجار ١٬٥٠٠')!;
    expect(result.amount, 1500);
    expect(result.isComplete, isTrue);
  });

  // Security audit #1, A2: the amount is checked as typed.
  test('ambiguous amounts → form, with the best-guess amount', () {
    const doubtful = {
      'lunch.35': 0.35, // dot joined to the word
      'قهوة٫٣٥': 0.35, // Arabic decimal mark joined to the word
      'lunch ,5': 5.0, // leading comma
      'lunch 0,500': 500.0, // not a valid thousands group
      'lunch - 35': 35.0, // a lone dash stays in the title
      'lunch:-35': 35.0, // colon + dash
      'lunch --35': 35.0, // double dash
      'lunch 35k': 35.0, // suffix
      'coffee 35 bucks': 35.0, // words on both sides + currency slang
      'قهوة ٣٥ ريـال': 35.0, // tatweel inside a currency word
      'lunch 35 CAD': 35.0, // words on both sides
      'lunch 35.': 35.0, // trailing dot
    };
    doubtful.forEach((input, amount) {
      final result = parseQuickAdd(input);
      expect(result, isNotNull, reason: input);
      expect(result!.amount, amount, reason: input);
      expect(result.needsReview, isTrue, reason: input);
      expect(result.isComplete, isFalse, reason: input);
      expect(result.input, input, reason: 'original text kept for the form');
    });
  });

  test('clean controls still save directly', () {
    const clean = {
      'bus-35': 35.0,
      'lunch .5': 0.5,
      'lunch 1,000.50': 1000.5,
      'lunch 35': 35.0,
      '35 lunch': 35.0,
      'rent 1,500': 1500.0,
      'lunch 0.5': 0.5,
      'اوبر ١٢٠': 120.0,
    };
    clean.forEach((input, amount) {
      final result = parseQuickAdd(input);
      expect(result, isNotNull, reason: input);
      expect(result!.amount, amount, reason: input);
      expect(result.isComplete, isTrue, reason: input);
    });
  });

  test('tatweel alone does not trigger review', () {
    // "قـهوة" is not a currency word; it is unknown → form, but no review.
    final result = parseQuickAdd('قـهوة 35')!;
    expect(result.needsReview, isFalse);
  });

  test('Review round 2: currency units caught wherever they are', () {
    for (final input in [
      '35 coffee dhs', 'coffee 35 dhs', 'coffee dhs 35', //
      '35 lunch dolar', 'lunch dolar 35', //
      'lunch JPY 35', '35 lunch jpy', 'jpy lunch 35', //
      '35 قهوة ريـال', 'قهوة ريال 35', //
      '35 lunch usd', 'usd lunch 35', //
    ]) {
      final result = parseQuickAdd(input);
      expect(result, isNotNull, reason: input);
      expect(result!.amount, 35, reason: input);
      expect(result.isComplete, isFalse, reason: input);
      expect(result.input, input, reason: input);
    }
  });

  test('words that only contain a short code stay EGP', () {
    // "rs" in "drinks", "dh" in "dhal", "sr" in "srv": whole words only.
    for (final input in ['drinks 35', 'dhal 35', 'lunch 35']) {
      expect(parseQuickAdd(input)!.needsReview, isFalse, reason: input);
    }
  });

  test('Review round 3: codes glued to Arabic and unsupported ISO codes', () {
    for (final input in [
      'قهوة بالـUSD ٣٥', '٣٥ قهوة بالـUSD', //
      'lunch بالUSD 35', '35 lunch بالUSD', //
      'coffee TRY 35', '35 coffee TRY', //
      'lunch MXN 35', '35 lunch mxn', //
      'coffee 35 BRL', 'كشري بالجنيه بالـEUR 35', //
    ]) {
      final result = parseQuickAdd(input);
      expect(result, isNotNull, reason: input);
      expect(result!.amount, 35, reason: input);
      expect(result.isComplete, isFalse, reason: input);
      expect(result.input, input, reason: input);
    }
  });

  test('EGP and ordinary words stay eligible', () {
    for (final input in [
      '35 coffee EGP', 'coffee egp 35', 'drinks 35', 'dhal 35', //
      'coffee cup 35', 'top up 35', 'pen 35', 'lunch 35',
    ]) {
      expect(parseQuickAdd(input)!.needsReview, isFalse, reason: input);
    }
  });

  test('Review round 4: XCG, ZWG and unknown capital codes → review', () {
    for (final input in [
      'coffee XCG 35', '35 coffee XCG', 'coffee xcg 35', //
      'coffee ZWG 35', '35 coffee ZWG', 'coffee zwg 35', //
      'قهوة بالXCG ٣٥', 'lunch QQQ 35', //
    ]) {
      final result = parseQuickAdd(input);
      expect(result!.isComplete, isFalse, reason: input);
      expect(result.input, input, reason: input);
    }
    for (final input in ['35 coffee EGP', 'coffee cup 35', 'drinks 35']) {
      expect(parseQuickAdd(input)!.needsReview, isFalse, reason: input);
    }
  });

  group('reviewer #2: plurals and other currency words open the form', () {
    for (final line in [
      'قهوة بالدراهم 35',
      'دراهم قهوة 35',
      '35 دراهم قهوة',
      '٣٥ دنانير أكل',
      'أكل 35 دنانير',
      'ليرات قهوة 35',
      '35 قهوة ليرات',
      'rial coffee 35',
      'coffee 35 rial',
      'ryal lunch 35',
      '35 rials lunch',
      'pesos lunch 35',
      'lunch 35 peso',
      '35 ين قهوة',
      'قهوة 35 ين',
      'يوان قهوة 35',
      '35 فرنك أكل',
      'روبية أكل 35',
    ]) {
      test(line, () {
        final r = parseQuickAdd(line)!;
        expect(r.isComplete, isFalse, reason: 'must not save as EGP');
      });
    }

    for (final line in ['trial 35', 'material 35', 'tutorial 35']) {
      test('$line is not flagged as a currency (no false hit)', () {
        expect(parseQuickAdd(line)!.needsReview, isFalse);
      });
    }
  });
}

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

  test('no valid amount → null', () {
    expect(parseQuickAdd('lunch'), isNull);
    expect(parseQuickAdd(''), isNull);
    expect(parseQuickAdd('lunch 0'), isNull);
    expect(parseQuickAdd('lunch 99999999'), isNull);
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
}

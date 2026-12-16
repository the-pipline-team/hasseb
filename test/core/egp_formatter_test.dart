// test/core/egp_formatter_test.dart
//
// Run with:  flutter test test/core/egp_formatter_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/formatters/egp_formatter.dart';

void main() {
  test('EGP 2 decimals with thousands separator', () {
    expect(EgpFormatter.egp(1550), 'EGP 1,550.00');
  });

  test('EGP rounds to 2 decimals', () {
    expect(EgpFormatter.egp(12.5), 'EGP 12.50');
    expect(EgpFormatter.egp(12.556), 'EGP 12.56');
  });

  test('EGP zero', () {
    expect(EgpFormatter.egp(0), 'EGP 0.00');
  });

  test('EGP negative shows minus before prefix', () {
    expect(EgpFormatter.egp(-20), '-EGP 20.00');
    expect(EgpFormatter.egp(-1234.5), '-EGP 1,234.50');
  });

  test('any currency code with money()', () {
    expect(EgpFormatter.money(12, 'USD'), 'USD 12.00');
    expect(EgpFormatter.money(12, 'usd'), 'USD 12.00');
    expect(EgpFormatter.money(1234.5, 'EGP'), 'EGP 1,234.50');
  });

  test('compact drops decimals', () {
    expect(EgpFormatter.compact(1550), 'EGP 1,550');
    expect(EgpFormatter.compact(1550.75), 'EGP 1,551');
    expect(EgpFormatter.compact(-20), '-EGP 20');
  });

  test('large thousands', () {
    expect(EgpFormatter.egp(1234567.89), 'EGP 1,234,567.89');
    expect(EgpFormatter.compact(1234567), 'EGP 1,234,567');
  });
}

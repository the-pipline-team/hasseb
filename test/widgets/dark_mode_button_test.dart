import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/theme/theme.dart';

double _relativeLuminance(Color c) {
  double lin(double v) {
    return v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4) as double;
  }

  return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final light = math.max(la, lb);
  final dark = math.min(la, lb);
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  test('dark ElevatedButton background is colorScheme.primary with >= 4.5 contrast vs surface', () {
    final darkTheme = AppTheme.dark;
    final scheme = darkTheme.colorScheme;

    final resolved = darkTheme.elevatedButtonTheme.style?.backgroundColor
        ?.resolve(const <WidgetState>{});
    expect(resolved, scheme.primary);

    expect(
      _contrastRatio(scheme.primary, scheme.surface),
      greaterThanOrEqualTo(4.5),
    );
  });

  test(
    'light mode ElevatedButton background is unchanged colorScheme.primary',
    () {
      final lightTheme = AppTheme.light;
      final scheme = lightTheme.colorScheme;

      final resolved = lightTheme.elevatedButtonTheme.style?.backgroundColor
          ?.resolve(const <WidgetState>{});
      expect(resolved, scheme.primary);
      expect(resolved, isNot(equals(Colors.transparent)));
    },
  );
}

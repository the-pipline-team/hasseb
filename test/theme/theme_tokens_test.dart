import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/theme/theme.dart';

void main() {
  test('light and dark expose distinct semantic tokens', () {
    expect(AppColors.light.surface, isNot(AppColors.dark.surface));
    expect(AppColors.light.onSurface, isNot(AppColors.dark.onSurface));
    expect(AppColors.light.glass, isNot(AppColors.dark.glass));
  });

  test('AppColors lerp preserves endpoints and midpoint', () {
    final atLight = AppColors.light.lerp(AppColors.dark, 0);
    final atDark = AppColors.light.lerp(AppColors.dark, 1);
    final midpoint = AppColors.light.lerp(AppColors.dark, 0.5);

    expect(atLight.surface, AppColors.light.surface);
    expect(atLight.onSurface, AppColors.light.onSurface);
    expect(atDark.surface, AppColors.dark.surface);
    expect(atDark.onSurface, AppColors.dark.onSurface);
    expect(
      midpoint.surface,
      Color.lerp(AppColors.light.surface, AppColors.dark.surface, 0.5),
    );
  });

  test('chart shades have four colors and survive lerp', () {
    expect(AppColors.light.chartShades, hasLength(4));
    expect(AppColors.dark.chartShades, hasLength(4));
    expect(AppColors.light.lerp(AppColors.dark, 0.5).chartShades, hasLength(4));
  });

  test('chartShades lerp is length-safe for unequal-length ramps', () {
    final short = AppColors.light.copyWith(
      chartShades: <Color>[Color(0xFF111218)],
    );
    final long = AppColors.light.copyWith(
      chartShades: <Color>[
        Color(0xFF111218),
        Color(0xFF3E4552),
        Color(0xFFD6DCE4),
        Color(0xFFEEF2F6),
        Color(0xFF5FBF9F),
      ],
    );
    // Unequal-length ramps must interpolate the min length and keep the excess
    // from the nearer endpoint, exactly like skyGradient, without throwing.
    expect(() => short.lerp(long, 0.5), returnsNormally);
    expect(() => long.lerp(short, 0.5), returnsNormally);
    expect(() => short.lerp(long, 1.0), returnsNormally);
    expect(short.lerp(long, 0.5).chartShades, hasLength(5));
    expect(long.lerp(short, 0.5).chartShades, hasLength(5));
  });

  test('AppTheme caches light and dark instances', () {
    expect(AppTheme.light, same(AppTheme.light));
    expect(AppTheme.dark, same(AppTheme.dark));
  });

  test('snackbar uses inverse-surface token colors', () {
    for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
      final scheme = theme.colorScheme;
      expect(theme.snackBarTheme.backgroundColor, scheme.inverseSurface);
      expect(
        theme.snackBarTheme.contentTextStyle?.color,
        scheme.onInverseSurface,
      );
      expect(theme.snackBarTheme.actionTextColor, scheme.onInverseSurface);
    }
  });
}

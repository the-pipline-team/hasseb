// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_radius.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static const Duration stateChange = Duration(milliseconds: 120);
  static const Duration surfaceEnter = Duration(milliseconds: 250);
  static const Duration ringDraw = Duration(milliseconds: 500);
  static const Curve easeOut = Curves.easeOut;

  static final ThemeData light = _build(
    brightness: Brightness.light,
    colors: AppColors.light,
  );
  static final ThemeData dark = _build(
    brightness: Brightness.dark,
    colors: AppColors.dark,
  );

  static ThemeData _build({
    required Brightness brightness,
    required AppColors colors,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      // INTERIM pending Figma dark export
      primary: brightness == Brightness.dark
          ? colors.onSurface
          : colors.primary,
      onPrimary: brightness == Brightness.dark
          ? colors.primary
          : colors.onPrimary,
      secondary: colors.success,
      onSecondary: colors.onMint,
      tertiary: colors.glassTint,
      onTertiary: colors.onGlass,
      error: colors.danger,
      onError: colors.onCoral,
      surface: colors.surface,
      onSurface: colors.onSurface,
      inverseSurface: brightness == Brightness.light
          ? const Color(0xFF111218)
          : const Color(0xFFF4F5FA),
      onInverseSurface: brightness == Brightness.light
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF111218),
    );

    final textTheme = TextTheme(
      displayLarge: AppTypography.displayLgMobile.copyWith(
        color: colors.onSurface,
      ),
      displayMedium: AppTypography.displayLg.copyWith(color: colors.onSurface),
      headlineLarge: AppTypography.headlineLg.copyWith(color: colors.onSurface),
      headlineMedium: AppTypography.headlineMd.copyWith(
        color: colors.onSurface,
      ),
      titleMedium: AppTypography.titleMd.copyWith(color: colors.onSurface),
      titleLarge: AppTypography.titleMd.copyWith(color: colors.onSurface),
      bodyLarge: AppTypography.bodyMd.copyWith(color: colors.onSurface),
      bodyMedium: AppTypography.bodyMd.copyWith(color: colors.onSurface),
      bodySmall: AppTypography.bodySm.copyWith(color: colors.onSurface),
      labelLarge: AppTypography.labelLg.copyWith(color: colors.onSurface),
      labelSmall: AppTypography.labelSm.copyWith(color: colors.onSurfaceMuted),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppTypography.fontFamily,
      colorScheme: colorScheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: colors.surface,
      cardColor: colors.glass,
      dividerColor: colors.glassBorder,
      iconTheme: IconThemeData(color: colors.onSurface),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.glass,
        hintStyle: AppTypography.bodyMd.copyWith(color: colors.onSurfaceMuted),
        labelStyle: AppTypography.labelSm.copyWith(
          color: colors.onSurfaceMuted,
        ),
        errorStyle: AppTypography.labelSm.copyWith(color: colors.coralText),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide(color: colors.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide(color: colors.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide(color: colors.onSurface, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide(color: colors.coralText),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide(color: colors.coralText, width: 2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          minimumSize: const Size(48, 48),
          textStyle: AppTypography.labelLg,
          shape: const StadiumBorder(),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          minimumSize: const Size(48, 48),
          textStyle: AppTypography.labelLg,
          side: BorderSide(color: colors.glassBorder),
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.onSurface,
          textStyle: AppTypography.labelLg,
          shape: const StadiumBorder(),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: AppTypography.bodyMd.copyWith(
          color: colorScheme.onInverseSurface,
        ),
        actionTextColor: colorScheme.onInverseSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.base),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      extensions: <ThemeExtension<dynamic>>[colors],
    );
  }
}

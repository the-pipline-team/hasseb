import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_radius.dart';

abstract final class AppGlass {
  // Figma px is mapped to Flutter blur sigma; 40px ~= sigma 20.
  static const double backdropBlur = 20;

  static ImageFilter backdropFilter({double sigma = backdropBlur}) =>
      ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);

  static BoxDecoration decoration({
    required AppColors colors,
    double radius = AppRadius.lg,
    bool elevated = true,
    Color? color,
  }) {
    return BoxDecoration(
      color: color ?? colors.glass,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: colors.glassBorder, width: 1),
      boxShadow: elevated
          ? <BoxShadow>[
              BoxShadow(
                color: colors.shadow,
                blurRadius: 40,
                offset: const Offset(0, 16),
                spreadRadius: -12,
              ),
            ]
          : null,
    );
  }

  static BoxDecoration nested({
    required AppColors colors,
    double radius = AppRadius.md,
  }) => decoration(
    colors: colors,
    radius: radius,
    elevated: false,
    color: colors.glass.a > 0.55
        ? colors.glass.withValues(alpha: 0.55)
        : colors.glass,
  );
}

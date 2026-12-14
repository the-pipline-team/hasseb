// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppGradients {
  static final LinearGradient light = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: AppColors.light.skyGradient,
    stops: const <double>[0, 1],
  );

  static final LinearGradient dark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: AppColors.dark.skyGradient,
    stops: const <double>[0, 0.55, 1],
  );

  static LinearGradient forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

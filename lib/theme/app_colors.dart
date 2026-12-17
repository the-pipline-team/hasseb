import 'package:material_ui/material_ui.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.primary,
    required this.onPrimary,
    required this.success,
    required this.onMint,
    required this.danger,
    required this.onCoral,
    required this.background,
    required this.surface,
    required this.onSurface,
    required this.onSurfaceMuted,
    required this.glass,
    required this.onGlass,
    required this.glassTint,
    required this.glassBorder,
    required this.track,
    required this.coralText,
    required this.mintText,
    required this.shadow,
    required this.skyGradient,
    required this.chartShades,
  });

  /// Brand ink tone kept constant across themes. Interactive dark-mode
  /// button and chip fills should use `Theme.of(context).colorScheme.primary` /
  /// `onPrimary` rather than `context.colors.primary`.
  final Color primary;
  final Color onPrimary;
  final Color success;
  final Color onMint;
  final Color danger;
  final Color onCoral;
  final Color background;
  final Color surface;
  final Color onSurface;
  final Color onSurfaceMuted;
  final Color glass;
  final Color onGlass;
  final Color glassTint;
  final Color glassBorder;
  final Color track;
  final Color coralText;
  final Color mintText;
  final Color shadow;
  final List<Color> skyGradient;
  // Interim neutral ramp pending Figma chart/dark export; P6 must
  // consume context.colors.chartShades and never hardcode ring colors.
  final List<Color> chartShades;

  static const AppColors light = AppColors(
    primary: Color(0xFF111218),
    onPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF5FBF9F),
    onMint: Color(0xFF0B1026),
    danger: Color(0xFFF2766B),
    onCoral: Color(0xFF111218),
    background: Color(0xFFF2F3F6),
    surface: Color(0xFFF2F3F6),
    onSurface: Color(0xFF111218),
    onSurfaceMuted: Color(0xFF3E4552),
    glass: Color(0xB3FFFFFF),
    onGlass: Color(0xFF111218),
    glassTint: Color(0xFFEEF2F6),
    glassBorder: Color(0x66FFFFFF),
    track: Color(0xFFD6DCE4),
    coralText: Color(0xFF932820),
    mintText: Color(0xFF12543F),
    shadow: Color(0x1A111218),
    skyGradient: <Color>[Color(0xFF8FA9B8), Color(0xFFF2F3F6)],
    chartShades: <Color>[
      Color(0xFF111218),
      Color(0xFF3E4552),
      Color(0xFFD6DCE4),
      Color(0xFFEEF2F6),
    ],
  );

  static const AppColors dark = AppColors(
    primary: Color(0xFF111218),
    onPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF5FBF9F),
    onMint: Color(0xFF0B1026),
    danger: Color(0xFFF2766B),
    onCoral: Color(0xFF111218),
    background: Color(0xFF0A0F1C),
    surface: Color(0xFF141C2E),
    onSurface: Color(0xFFF3F6FC),
    onSurfaceMuted: Color(0xFFA6B4C8),
    glass: Color(0x1CE2ECFF),
    onGlass: Color(0xFFF3F6FC),
    glassTint: Color(0x28E2ECFF),
    glassBorder: Color(0x2EFFFFFF),
    track: Color(0x26CBD8EE),
    coralText: Color(0xFFFFD4D0),
    mintText: Color(0xFFB5F2DC),
    shadow: Color(0x1A111218),
    skyGradient: <Color>[
      Color(0xFF090E1A),
      Color(0xFF132038),
      Color(0xFF0A0F1C),
    ],
    chartShades: <Color>[
      Color(0xFFF4F5FA),
      Color(0xFFE7EBF5),
      Color(0xFF2F3A66),
      Color(0xFF202A52),
    ],
  );

  @override
  AppColors copyWith({
    Color? primary,
    Color? onPrimary,
    Color? success,
    Color? onMint,
    Color? danger,
    Color? onCoral,
    Color? background,
    Color? surface,
    Color? onSurface,
    Color? onSurfaceMuted,
    Color? glass,
    Color? onGlass,
    Color? glassTint,
    Color? glassBorder,
    Color? track,
    Color? coralText,
    Color? mintText,
    Color? shadow,
    List<Color>? skyGradient,
    List<Color>? chartShades,
  }) {
    return AppColors(
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      success: success ?? this.success,
      onMint: onMint ?? this.onMint,
      danger: danger ?? this.danger,
      onCoral: onCoral ?? this.onCoral,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceMuted: onSurfaceMuted ?? this.onSurfaceMuted,
      glass: glass ?? this.glass,
      onGlass: onGlass ?? this.onGlass,
      glassTint: glassTint ?? this.glassTint,
      glassBorder: glassBorder ?? this.glassBorder,
      track: track ?? this.track,
      coralText: coralText ?? this.coralText,
      mintText: mintText ?? this.mintText,
      shadow: shadow ?? this.shadow,
      skyGradient: skyGradient ?? this.skyGradient,
      chartShades: chartShades ?? this.chartShades,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }

    final maxLength = skyGradient.length > other.skyGradient.length
        ? skyGradient.length
        : other.skyGradient.length;
    final interpolatedGradient = List<Color>.generate(maxLength, (index) {
      final from = index < skyGradient.length
          ? skyGradient[index]
          : skyGradient.last;
      final to = index < other.skyGradient.length
          ? other.skyGradient[index]
          : other.skyGradient.last;
      return Color.lerp(from, to, t) ?? from;
    });
    final maxChartLength = chartShades.length > other.chartShades.length
        ? chartShades.length
        : other.chartShades.length;
    final interpolatedChart = List<Color>.generate(maxChartLength, (index) {
      final from = index < chartShades.length
          ? chartShades[index]
          : chartShades.last;
      final to = index < other.chartShades.length
          ? other.chartShades[index]
          : other.chartShades.last;
      return Color.lerp(from, to, t) ?? from;
    });

    return AppColors(
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      success: Color.lerp(success, other.success, t)!,
      onMint: Color.lerp(onMint, other.onMint, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onCoral: Color.lerp(onCoral, other.onCoral, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceMuted: Color.lerp(onSurfaceMuted, other.onSurfaceMuted, t)!,
      glass: Color.lerp(glass, other.glass, t)!,
      onGlass: Color.lerp(onGlass, other.onGlass, t)!,
      glassTint: Color.lerp(glassTint, other.glassTint, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      track: Color.lerp(track, other.track, t)!,
      coralText: Color.lerp(coralText, other.coralText, t)!,
      mintText: Color.lerp(mintText, other.mintText, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      skyGradient: interpolatedGradient,
      chartShades: interpolatedChart,
    );
  }
}

extension AppColorsContext on BuildContext {
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppColors.dark
          : AppColors.light);
}

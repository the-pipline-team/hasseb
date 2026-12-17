import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_glass.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

/// A rounded glass card with an optional tap handler.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.radius = AppRadius.lg,
    this.elevated = true,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool elevated;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(radius);
    final decoration = AppGlass.decoration(
      colors: colors,
      radius: radius,
      elevated: false,
    );
    final content = Padding(padding: padding, child: child);
    final surface = onTap == null
        ? DecoratedBox(decoration: decoration, child: content)
        : Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: decoration,
              child: InkWell(
                onTap: onTap,
                borderRadius: borderRadius,
                child: content,
              ),
            ),
          );
    final glass = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(filter: AppGlass.backdropFilter(), child: surface),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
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
      ),
      child: glass,
    );
  }
}

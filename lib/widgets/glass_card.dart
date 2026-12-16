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
    final card = Padding(padding: padding, child: child);
    final glass = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: AppGlass.backdropFilter(),
        child: Container(
          decoration: AppGlass.decoration(
            colors: colors,
            radius: radius,
            elevated: false,
          ),
          child: card,
        ),
      ),
    );
    final shadowed = DecoratedBox(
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
    if (onTap == null) {
      return shadowed;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: shadowed,
    );
  }
}

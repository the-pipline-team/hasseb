import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

enum PillButtonStyle { primary, glass, danger }

/// A fully rounded pill button with primary, glass, and danger variants.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = PillButtonStyle.primary,
    this.icon,
    this.meta,
  });

  final String label;
  final VoidCallback? onPressed;
  final PillButtonStyle style;
  final Widget? icon;
  final String? meta;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final config = _StyleConfig.forStyle(style, colors, colorScheme);
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    final button = Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          color: config.background,
          borderRadius: borderRadius,
          border: config.border,
        ),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: borderRadius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: _Content(
              label: label,
              icon: icon,
              meta: meta,
              labelColor: config.labelColor,
              metaColor: config.metaColor,
            ),
          ),
        ),
      ),
    );
    return Opacity(opacity: enabled ? 1 : 0.4, child: button);
  }
}

class _StyleConfig {
  const _StyleConfig({
    required this.background,
    this.border,
    required this.labelColor,
    required this.metaColor,
  });

  final Color background;
  final Border? border;
  final Color labelColor;
  final Color metaColor;

  static _StyleConfig forStyle(
    PillButtonStyle style,
    AppColors colors,
    ColorScheme colorScheme,
  ) {
    switch (style) {
      case PillButtonStyle.primary:
        return _StyleConfig(
          background: colorScheme.primary,
          labelColor: colorScheme.onPrimary,
          metaColor: colorScheme.onPrimary.withValues(alpha: 0.72),
        );
      case PillButtonStyle.glass:
        return _StyleConfig(
          background: colors.glass,
          border: Border.all(color: colors.glassBorder),
          labelColor: colors.onGlass,
          metaColor: colors.onGlass.withValues(alpha: 0.72),
        );
      case PillButtonStyle.danger:
        return _StyleConfig(
          background: Colors.transparent,
          border: Border.all(color: colors.coralText),
          labelColor: colors.coralText,
          metaColor: colors.coralText.withValues(alpha: 0.72),
        );
    }
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.label,
    this.icon,
    this.meta,
    required this.labelColor,
    required this.metaColor,
  });

  final String label;
  final Widget? icon;
  final String? meta;
  final Color labelColor;
  final Color metaColor;

  @override
  Widget build(BuildContext context) {
    if (meta == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            _IconCircle(color: labelColor, child: icon!),
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTypography.labelLg.copyWith(color: labelColor),
            ),
          ),
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(
          child: Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                _IconCircle(color: labelColor, child: icon!),
                const SizedBox(width: AppSpacing.sm),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.labelLg.copyWith(color: labelColor),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 96),
          child: Text(
            meta!,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: AppTypography.labelSm.copyWith(color: metaColor),
          ),
        ),
      ],
    );
  }
}

class _IconCircle extends StatelessWidget {
  const _IconCircle({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IconTheme.merge(
      data: IconThemeData(color: color),
      child: SizedBox(width: 20, height: 20, child: child),
    );
  }
}

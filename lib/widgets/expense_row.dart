import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// A tappable row summarising a single expense.
class ExpenseRow extends StatelessWidget {
  const ExpenseRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amountText,
    this.secondaryAmountText,
    required this.icon,
    this.iconHeroTag,
    this.onTap,
    this.onDelete,
    this.deleteTooltip = 'Delete',
  });

  final String title;
  final String subtitle;
  final String amountText;
  final String? secondaryAmountText;
  final IconData icon;
  final Object? iconHeroTag;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final String deleteTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(AppRadius.base);
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          color: colors.glass,
          borderRadius: borderRadius,
          border: Border.all(color: colors.glassBorder),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          child: Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              14,
              AppSpacing.sm,
              onDelete != null ? 6 : 14,
              AppSpacing.sm,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final reservedChrome =
                    40 +
                    10 +
                    AppSpacing.sm +
                    (onDelete != null ? AppSpacing.xs + 36 : 0);
                final maxAmountWidth = constraints.hasBoundedWidth
                    ? math.min(
                        136.0,
                        math.max(
                          0.0,
                          (constraints.maxWidth - reservedChrome) * 0.48,
                        ),
                      )
                    : 136.0;
                return Row(
                  children: <Widget>[
                    _LeadingIcon(icon: icon, heroTag: iconHeroTag),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _TitleColumn(title: title, subtitle: subtitle),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxAmountWidth),
                      child: _AmountColumn(
                        amountText: amountText,
                        secondaryAmountText: secondaryAmountText,
                      ),
                    ),
                    if (onDelete != null) ...<Widget>[
                      const SizedBox(width: AppSpacing.xs),
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: IconButton(
                          onPressed: onDelete,
                          tooltip: deleteTooltip,
                          icon: const Icon(Icons.delete_outline),
                          iconSize: 20,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          style: IconButton.styleFrom(
                            foregroundColor: colors.coralText,
                            minimumSize: const Size(36, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LeadingIcon extends StatelessWidget {
  const _LeadingIcon({required this.icon, this.heroTag});

  final IconData icon;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final badge = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: colors.glassTint,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 20, color: colors.onGlass),
    );
    if (heroTag == null) return badge;
    return Hero(
      tag: heroTag!,
      child: Material(type: MaterialType.transparency, child: badge),
    );
  }
}

class _TitleColumn extends StatelessWidget {
  const _TitleColumn({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelLg.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: AppSpacing.xs / 2),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.labelSm.copyWith(color: colors.onSurfaceMuted),
        ),
      ],
    );
  }
}

class _AmountColumn extends StatelessWidget {
  const _AmountColumn({
    required this.amountText,
    required this.secondaryAmountText,
  });

  final String amountText;
  final String? secondaryAmountText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerEnd,
          child: Text(
            amountText,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.end,
            style: AppTypography.tabular(AppTypography.labelLg)
                .copyWith(color: colors.onSurface),
          ),
        ),
        if (secondaryAmountText != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs / 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: Text(
              secondaryAmountText!,
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.end,
              style: AppTypography.tabular(AppTypography.labelSm)
                  .copyWith(color: colors.onSurfaceMuted),
            ),
          ),
        ],
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Compact frosted strip displaying days left until the next allowance date.
class AllowanceCountdown extends StatelessWidget {
  const AllowanceCountdown({
    super.key,
    required this.daysLeft,
    required this.nextAllowanceDateText,
    this.customLabel,
  });

  final int daysLeft;
  final String nextAllowanceDateText;
  final String? customLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final safeDays = daysLeft < 0 ? 0 : daysLeft;
    final label =
        customLabel ??
        'Next allowance in $safeDays ${safeDays == 1 ? 'day' : 'days'}';

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 10,
      ),
      decoration: AppGlass.nested(colors: colors, radius: AppRadius.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final stack = constraints.maxWidth < 260 && textScale > 1.35;
          if (stack) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySm.copyWith(
                    color: colors.onSurfaceMuted,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    nextAllowanceDateText,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTypography.labelLg.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            );
          }
          return Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySm.copyWith(
                    color: colors.onSurfaceMuted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                fit: FlexFit.loose,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    nextAllowanceDateText,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTypography.labelLg.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

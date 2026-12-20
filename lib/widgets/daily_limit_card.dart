import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'glass_card.dart';
import 'pill_button.dart';

/// Visual tone for the daily limit hero card.
enum DailyLimitTone { onTrack, caution, overBudget }

/// Frosted hero card showing today's available budget, daily target, spent
/// today, remaining cycle progress deck, and optional countdown footer.
class DailyLimitCard extends StatelessWidget {
  const DailyLimitCard({
    super.key,
    required this.availableText,
    required this.statusLabel,
    required this.tone,
    required this.dailyTargetText,
    required this.spentTodayText,
    required this.onAddExpense,
    this.availableLabel = 'Available to spend now',
    this.dailyTargetLabel = 'Daily target',
    this.spentTodayLabel = 'Spent today',
    this.remainingCycleLabel = 'Remaining cycle budget',
    this.addButtonLabel = 'Add expense',
    this.addButtonMeta = '30 sec',
    required this.remainingCycleText,
    required this.cycleProgress,
    this.footer,
  });

  final String availableText;
  final String statusLabel;
  final DailyLimitTone tone;
  final String dailyTargetText;
  final String spentTodayText;
  final VoidCallback onAddExpense;
  final String availableLabel;
  final String dailyTargetLabel;
  final String spentTodayLabel;
  final String remainingCycleLabel;
  final String addButtonLabel;
  final String? addButtonMeta;
  final String remainingCycleText;
  final double cycleProgress;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final clampedProgress = cycleProgress.isFinite
        ? cycleProgress.clamp(0.0, 1.0)
        : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _CardTopRow(
                availableLabel: availableLabel,
                statusLabel: statusLabel,
                tone: tone,
              ),
              const SizedBox(height: AppSpacing.sm),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: AlignmentDirectional.centerStart,
                  children: <Widget>[...previousChildren, ?currentChild],
                ),
                transitionBuilder: (child, animation) {
                  final slide = Tween<Offset>(
                    begin: const Offset(0, 0.14),
                    end: Offset.zero,
                  ).animate(animation);
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(position: slide, child: child),
                  );
                },
                child: FittedBox(
                  key: ValueKey<String>(availableText),
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    availableText,
                    maxLines: 1,
                    softWrap: false,
                    style: AppTypography.tabular(AppTypography.displayLgMobile)
                        .copyWith(
                          color: tone == DailyLimitTone.overBudget
                              ? colors.coralText
                              : colors.onSurface,
                        ),
                  ),
                ),
              ),
              Divider(color: colors.glassBorder, height: AppSpacing.xl),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _MetricColumn(
                      label: dailyTargetLabel,
                      value: dailyTargetText,
                      alignment: CrossAxisAlignment.start,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _MetricColumn(
                      label: spentTodayLabel,
                      value: spentTodayText,
                      alignment: CrossAxisAlignment.end,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              PillButton(
                label: addButtonLabel,
                icon: const Icon(Icons.add_rounded, size: 18),
                meta: addButtonMeta,
                style: PillButtonStyle.primary,
                onPressed: onAddExpense,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: _CycleProgressDeck(
            label: remainingCycleLabel,
            remainingCycleText: remainingCycleText,
            progress: clampedProgress,
            isOverBudget: tone == DailyLimitTone.overBudget,
          ),
        ),
        if (footer != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: footer!,
          ),
        ],
      ],
    );
  }
}

class _CardTopRow extends StatelessWidget {
  const _CardTopRow({
    required this.availableLabel,
    required this.statusLabel,
    required this.tone,
  });

  final String availableLabel;
  final String statusLabel;
  final DailyLimitTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    return LayoutBuilder(
      builder: (context, constraints) {
        final stack = constraints.maxWidth < 260 && textScale > 1.35;
        final labelWidget = Text(
          availableLabel,
          maxLines: stack ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
        );
        final statusSwitcher = AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: stack
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            children: <Widget>[...previousChildren, ?currentChild],
          ),
          child: _StatusPill(
            key: ValueKey<String>(statusLabel),
            label: statusLabel,
            tone: tone,
          ),
        );

        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              labelWidget,
              const SizedBox(height: AppSpacing.xs),
              statusSwitcher,
            ],
          );
        }

        return Row(
          children: <Widget>[
            Expanded(child: labelWidget),
            const SizedBox(width: AppSpacing.sm),
            Flexible(fit: FlexFit.loose, child: statusSwitcher),
          ],
        );
      },
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({super.key, required this.label, required this.tone});

  final String label;
  final DailyLimitTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (
      Color dotColor,
      Color textColor,
      Color background,
      Color border,
    ) = switch (tone) {
      DailyLimitTone.onTrack => (
        colors.success,
        colors.mintText,
        colors.success.withValues(alpha: 0.14),
        colors.success.withValues(alpha: 0.35),
      ),
      DailyLimitTone.caution => (
        colors.onSurfaceMuted,
        colors.onSurface,
        colors.glassTint,
        colors.glassBorder,
      ),
      DailyLimitTone.overBudget => (
        colors.danger,
        colors.coralText,
        colors.danger.withValues(alpha: 0.14),
        colors.danger.withValues(alpha: 0.35),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: border),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: AppTypography.labelSm.copyWith(color: textColor),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricColumn extends StatelessWidget {
  const _MetricColumn({
    required this.label,
    required this.value,
    required this.alignment,
  });

  final String label;
  final String value;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isEnd = alignment == CrossAxisAlignment.end;
    final textAlign = isEnd ? TextAlign.end : TextAlign.start;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignment,
      children: <Widget>[
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: isEnd
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: Text(
            value,
            maxLines: 1,
            softWrap: false,
            textAlign: textAlign,
            style: AppTypography.tabular(AppTypography.titleMd)
                .copyWith(color: colors.onSurface),
          ),
        ),
      ],
    );
  }
}

class _CycleProgressDeck extends StatelessWidget {
  const _CycleProgressDeck({
    required this.label,
    required this.remainingCycleText,
    required this.progress,
    required this.isOverBudget,
  });

  final String label;
  final String remainingCycleText;
  final double progress;
  final bool isOverBudget;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fillColor = isOverBudget
        ? colors.danger
        : Theme.of(context).colorScheme.primary;

    return GlassCard(
      elevated: false,
      radius: AppRadius.md,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Flexible(
                flex: 2,
                child: Text(
                  label,
                  maxLines: 2,
                  softWrap: true,
                  style: AppTypography.bodySm.copyWith(
                    color: colors.onSurfaceMuted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                flex: 3,
                child: Text(
                  remainingCycleText,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.tabular(AppTypography.labelSm)
                      .copyWith(color: colors.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: progress.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              return ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: LinearProgressIndicator(
                  value: value.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: colors.track,
                  valueColor: AlwaysStoppedAnimation<Color>(fillColor),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

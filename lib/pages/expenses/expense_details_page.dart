import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters/egp_formatter.dart';
import '../../enums/category.dart';
import '../../l10n/app_strings.dart';
import '../../models/expense.dart';
import '../../providers/expenses_provider.dart';
import '../../router.dart';
import '../../theme/theme.dart';
import '../../widgets/floating_nav_bar.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pill_button.dart';
import '../../widgets/state_widgets.dart';
import '../shared/expense_ui_helpers.dart';

/// Full-screen receipt view for a single expense, showing its saved currency
/// conversion snapshot (when foreign), wallet/date/note metadata, and Edit /
/// Delete actions with cross-tab safe Undo.
class ExpenseDetailsPage extends ConsumerStatefulWidget {
  const ExpenseDetailsPage({super.key, required this.expenseId});

  final String expenseId;

  @override
  ConsumerState<ExpenseDetailsPage> createState() => _ExpenseDetailsPageState();
}

class _ExpenseDetailsPageState extends ConsumerState<ExpenseDetailsPage> {
  bool _isDeleting = false;

  void _safeBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  void _openEdit(BuildContext context, Expense expense) {
    if (_isDeleting) return;
    context.push(
      AppRoutes.editExpense.replaceFirst(
        ':id',
        Uri.encodeComponent(expense.id),
      ),
    );
  }

  Future<void> _confirmAndDelete(Expense expense) async {
    if (_isDeleting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        final s = AppStrings.of(dialogContext);
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            s.deleteExpenseTitle,
            style: AppTypography.titleMd.copyWith(color: colors.onSurface),
          ),
          content: Text(
            s.deleteExpenseBody(
              expense.title,
              s.formatEgp(expense.amountInEgp),
            ),
            style: AppTypography.bodyMd.copyWith(color: colors.onSurfaceMuted),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(foregroundColor: colors.coralText),
              child: Text(s.delete),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true || _isDeleting) return;

    setState(() => _isDeleting = true);

    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final s = AppStrings.of(context);
    final snackMargin = EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      FloatingNavBar.reservedHeight +
          MediaQuery.paddingOf(context).bottom +
          AppSpacing.sm,
    );

    try {
      final deleted = await container
          .read(expensesProvider.notifier)
          .delete(expense.id);
      if (messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              margin: snackMargin,
              duration: const Duration(seconds: 3),
              content: Text(s.deletedExpenseSnack(deleted.title)),
              action: SnackBarAction(
                label: s.undo,
                onPressed: () => _undoDelete(
                  container: container,
                  messenger: messenger,
                  deleted: deleted,
                  strings: s,
                  margin: snackMargin,
                ),
              ),
            ),
          );
      }
      if (!mounted) return;
      _safeBack(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isDeleting = false);
      if (messenger.mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              margin: snackMargin,
              content: Text(
                s.friendlyError(error, fallback: s.couldNotDeleteExpense),
              ),
            ),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final expensesAsync = ref.watch(expensesProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 360
        ? AppSpacing.md
        : AppSpacing.pageMargin;

    final isLoading =
        expensesAsync.isLoading &&
        (!expensesAsync.hasValue || expensesAsync.hasError);
    final hasError = !expensesAsync.isLoading && expensesAsync.hasError;

    final Expense? expense = (!isLoading && !hasError)
        ? findExpenseById(
            expensesAsync.value ?? const <Expense>[],
            widget.expenseId,
          )
        : null;

    final Widget body;
    if (isLoading) {
      body = ScrollableStateWrapper(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: LoadingView(message: s.loadingExpense),
        ),
      );
    } else if (hasError) {
      body = ScrollableStateWrapper(
        child: ErrorView(
          message: s.friendlyError(
            expensesAsync.error!,
            fallback: s.couldNotLoadExpense,
          ),
          retryLabel: s.tryAgain,
          onRetry: () => ref.invalidate(expensesProvider),
        ),
      );
    } else if (expense == null) {
      body = ScrollableStateWrapper(
        child: EmptyView(
          icon: Icons.receipt_long_outlined,
          title: s.expenseNotFound,
          subtitle: s.thisExpenseMayHaveBeenDeleted,
          actionLabel: s.goBack,
          onAction: () => _safeBack(context),
        ),
      );
    } else {
      body = SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          AppSpacing.sm,
          horizontalPadding,
          AppSpacing.xl,
        ),
        child: _ExpenseReceiptCard(
          expense: expense,
          compactCardPadding: screenWidth < 360,
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                AppSpacing.md,
                horizontalPadding,
                AppSpacing.sm,
              ),
              child: _DetailsHeader(onBack: () => _safeBack(context)),
            ),
            Expanded(child: body),
            if (expense != null)
              _BottomActionBar(
                isDeleting: _isDeleting,
                onEdit: () => _openEdit(context, expense),
                onDelete: () => _confirmAndDelete(expense),
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailsHeader extends StatelessWidget {
  const _DetailsHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return Row(
      children: <Widget>[
        Tooltip(
          message: s.back,
          child: Semantics(
            button: true,
            label: s.back,
            child: Material(
              type: MaterialType.transparency,
              child: Ink(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.glass,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.glassBorder),
                ),
                child: InkWell(
                  onTap: onBack,
                  customBorder: const CircleBorder(),
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 20,
                    color: colors.onGlass,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            s.expenseDetails,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTypography.headlineMd.copyWith(color: colors.onSurface),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        const SizedBox(width: 44, height: 44),
      ],
    );
  }
}

class _ExpenseReceiptCard extends StatelessWidget {
  const _ExpenseReceiptCard({
    required this.expense,
    required this.compactCardPadding,
  });

  final Expense expense;
  final bool compactCardPadding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final noteText = expense.note?.trim() ?? '';
    final hasNote = noteText.isNotEmpty;
    final shortDateTime = s.formatRateTimestamp(expense.date);
    final fullDateTime = s.formatFullDateTime(expense.date);

    return GlassCard(
      padding: EdgeInsets.all(
        compactCardPadding ? AppSpacing.md : AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _ReceiptHeaderRow(
            iconHeroTag: 'expense-icon-${expense.id}',
            category: expense.category,
            title: expense.title,
            shortDateTime: shortDateTime,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!expense.isEgp) ...<Widget>[
            Text(
              s.originalAmount(
                s.formatMoney(expense.amount, expense.currencyCode),
              ),
              style: AppTypography.tabular(AppTypography.bodySm)
                  .copyWith(color: colors.onSurfaceMuted),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              s.savedEgpAmount,
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          ] else
            Text(
              s.amount,
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              s.formatEgp(expense.amountInEgp),
              maxLines: 1,
              softWrap: false,
              style: AppTypography.tabular(AppTypography.displayLgMobile)
                  .copyWith(color: colors.onSurface),
            ),
          ),
          if (!expense.isEgp) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _ForeignSnapshotCard(expense: expense),
          ],
          Divider(color: colors.glassBorder, height: AppSpacing.xl * 1.25),
          _MetadataRow(
            label: s.walletLabelHeading,
            valueBuilder: (alignEnd) => Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: alignEnd
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              children: <Widget>[
                Icon(
                  walletIcon(expense.wallet),
                  size: 18,
                  color: colors.onSurfaceMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    s.walletLabel(expense.wallet),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: alignEnd ? TextAlign.end : TextAlign.start,
                    style: AppTypography.labelLg.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _MetadataRow(
            label: s.dateLabelHeading,
            valueBuilder: (alignEnd) => Text(
              fullDateTime,
              textAlign: alignEnd ? TextAlign.end : TextAlign.start,
              style: AppTypography.tabular(AppTypography.labelLg)
                  .copyWith(color: colors.onSurface),
            ),
          ),
          if (hasNote) ...<Widget>[
            Divider(color: colors.glassBorder, height: AppSpacing.xl),
            Text(
              s.note,
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              noteText,
              style: AppTypography.bodyMd.copyWith(color: colors.onSurface),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReceiptHeaderRow extends StatelessWidget {
  const _ReceiptHeaderRow({
    required this.iconHeroTag,
    required this.category,
    required this.title,
    required this.shortDateTime,
  });

  final Object iconHeroTag;
  final ExpenseCategory category;
  final String title;
  final String shortDateTime;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    final iconBadge = Hero(
      tag: iconHeroTag,
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: 44,
          height: 44,
          decoration: AppGlass.nested(colors: colors, radius: AppRadius.full),
          child: Icon(categoryIcon(category), size: 22, color: colors.onGlass),
        ),
      ),
    );

    final titleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.titleMd.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: 2),
        Text(
          AppStrings.of(context).categoryLabel(category),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
        ),
      ],
    );

    final timestampPill = DecoratedBox(
      decoration: AppGlass.nested(colors: colors, radius: AppRadius.pill),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            shortDateTime,
            maxLines: 1,
            softWrap: false,
            style: AppTypography.tabular(AppTypography.labelSm)
                .copyWith(color: colors.onSurfaceMuted),
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackPill = constraints.maxWidth < 290 || textScale > 1.35;
        if (stackPill) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  iconBadge,
                  const SizedBox(width: AppSpacing.md - 4),
                  Expanded(child: titleColumn),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              timestampPill,
            ],
          );
        }

        final maxPillWidth = constraints.hasBoundedWidth
            ? math.max(96.0, constraints.maxWidth * 0.36)
            : 120.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            iconBadge,
            const SizedBox(width: AppSpacing.md - 4),
            Expanded(child: titleColumn),
            const SizedBox(width: AppSpacing.sm),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxPillWidth),
              child: timestampPill,
            ),
          ],
        );
      },
    );
  }
}

class _ForeignSnapshotCard extends StatelessWidget {
  const _ForeignSnapshotCard({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final rateText =
        '1 ${expense.currencyCode} = EGP ${EgpFormatter.formatRate(expense.exchangeRate)}';
    final timestampText = s.formatRateTimestamp(expense.exchangeRateTimestamp);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: AppGlass.nested(colors: colors, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _MetadataRow(
            label: s.rateUsed,
            valueBuilder: (alignEnd) => Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                rateText,
                textAlign: alignEnd ? TextAlign.end : TextAlign.start,
                style: AppTypography.tabular(AppTypography.labelLg)
                    .copyWith(color: colors.onSurface),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _MetadataRow(
            label: s.rateTimestamp,
            valueBuilder: (alignEnd) => Text(
              timestampText,
              textAlign: alignEnd ? TextAlign.end : TextAlign.start,
              style: AppTypography.tabular(AppTypography.bodySm)
                  .copyWith(color: colors.onSurface),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.glassTint,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: colors.glassBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 14,
                      color: colors.onSurfaceMuted,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        s.lockedSnapshot,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelSm.copyWith(
                          color: colors.onSurfaceMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({required this.label, required this.valueBuilder});

  final String label;
  final Widget Function(bool alignEnd) valueBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    return LayoutBuilder(
      builder: (context, constraints) {
        final stack = constraints.maxWidth < 240 || textScale > 1.4;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                label,
                style: AppTypography.bodySm.copyWith(
                  color: colors.onSurfaceMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              valueBuilder(false),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Text(
              label,
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: valueBuilder(true),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  const _BottomActionBar({
    required this.isDeleting,
    required this.onEdit,
    required this.onDelete,
  });

  final bool isDeleting;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.glassBorder)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: PillButton(
              label: s.edit,
              style: PillButtonStyle.primary,
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: isDeleting ? null : onEdit,
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 4),
          Expanded(
            child: _DeleteActionButton(
              isDeleting: isDeleting,
              onPressed: isDeleting ? null : onDelete,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteActionButton extends StatelessWidget {
  const _DeleteActionButton({
    required this.isDeleting,
    required this.onPressed,
  });

  final bool isDeleting;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final enabled = onPressed != null;
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    final label = isDeleting ? s.deleting : s.delete;

    final button = Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: colors.danger.withValues(alpha: 0.12),
            borderRadius: borderRadius,
            border: Border.all(color: colors.danger),
          ),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: borderRadius,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (isDeleting)
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.coralText,
                        ),
                      )
                    else
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: colors.coralText,
                      ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTypography.labelLg.copyWith(
                        color: colors.coralText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Opacity(opacity: enabled ? 1 : 0.45, child: button);
  }
}

Future<void> _undoDelete({
  required ProviderContainer container,
  required ScaffoldMessengerState messenger,
  required Expense deleted,
  required AppStrings strings,
  required EdgeInsets margin,
}) async {
  try {
    await container.read(expensesProvider.notifier).undo(deleted);
  } catch (error) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: margin,
          content: Text(
            strings.friendlyError(
              error,
              fallback: strings.couldNotRestoreExpense,
            ),
          ),
        ),
      );
  }
}

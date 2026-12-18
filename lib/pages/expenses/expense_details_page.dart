import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/formatters/egp_formatter.dart';
import '../../enums/category.dart';
import '../../enums/wallet.dart';
import '../../models/expense.dart';
import '../../providers/expenses_provider.dart';
import '../../router.dart';
import '../../theme/theme.dart';
import '../../widgets/atmospheric_background.dart';
import '../../widgets/floating_nav_bar.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pill_button.dart';
import '../../widgets/state_widgets.dart';

final DateFormat _shortDateTimeFormat = DateFormat('MMM d, HH:mm', 'en_US');
final DateFormat _fullDateTimeFormat = DateFormat(
  'EEE, MMM d, yyyy · HH:mm',
  'en_US',
);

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
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'Delete expense?',
            style: AppTypography.titleMd.copyWith(color: colors.onSurface),
          ),
          content: Text(
            'Remove "${expense.title}" (${EgpFormatter.egp(expense.amountInEgp)}) from your expenses?',
            style: AppTypography.bodyMd.copyWith(color: colors.onSurfaceMuted),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(foregroundColor: colors.coralText),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true || _isDeleting) return;

    setState(() => _isDeleting = true);

    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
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
              content: Text('Deleted "${deleted.title}"'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => _undoDelete(
                  container: container,
                  messenger: messenger,
                  deleted: deleted,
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
              content: Text(_friendlyError(error, 'Could not delete expense.')),
            ),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
        ? _findExpense(
            expensesAsync.value ?? const <Expense>[],
            widget.expenseId,
          )
        : null;

    final Widget body;
    if (isLoading) {
      body = const _ScrollableStateContainer(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: LoadingView(message: 'Loading expense...'),
        ),
      );
    } else if (hasError) {
      body = _ScrollableStateContainer(
        child: ErrorView(
          message: _friendlyError(
            expensesAsync.error!,
            'Could not load expense.',
          ),
          onRetry: () => ref.invalidate(expensesProvider),
        ),
      );
    } else if (expense == null) {
      body = _ScrollableStateContainer(
        child: EmptyView(
          icon: Icons.receipt_long_outlined,
          title: 'Expense not found',
          subtitle: 'This expense may have been deleted.',
          actionLabel: 'Go back',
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
      body: AtmosphericBackground(
        child: SafeArea(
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
    return Row(
      children: <Widget>[
        Tooltip(
          message: 'Back',
          child: Semantics(
            button: true,
            label: 'Back',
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
            'Expense details',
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
    final noteText = expense.note?.trim() ?? '';
    final hasNote = noteText.isNotEmpty;
    final shortDateTime = _shortDateTimeFormat.format(expense.date.toLocal());
    final fullDateTime = _fullDateTimeFormat.format(expense.date.toLocal());

    return GlassCard(
      padding: EdgeInsets.all(
        compactCardPadding ? AppSpacing.md : AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _ReceiptHeaderRow(
            category: expense.category,
            title: expense.title,
            shortDateTime: shortDateTime,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!expense.isEgp) ...<Widget>[
            Text(
              'Original amount ${EgpFormatter.money(expense.amount, expense.currencyCode)}',
              style: AppTypography.tabular(AppTypography.bodySm)
                  .copyWith(color: colors.onSurfaceMuted),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Saved EGP amount',
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          ] else
            Text(
              'Amount',
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              EgpFormatter.egp(expense.amountInEgp),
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
            label: 'Wallet',
            valueBuilder: (alignEnd) => Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: alignEnd
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              children: <Widget>[
                Icon(
                  _walletIcon(expense.wallet),
                  size: 18,
                  color: colors.onSurfaceMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    expense.wallet.label,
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
            label: 'Date',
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
              'Note',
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
    required this.category,
    required this.title,
    required this.shortDateTime,
  });

  final ExpenseCategory category;
  final String title;
  final String shortDateTime;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    final iconBadge = Container(
      width: 44,
      height: 44,
      decoration: AppGlass.nested(colors: colors, radius: AppRadius.full),
      child: Icon(_categoryIcon(category), size: 22, color: colors.onGlass),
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
          category.label,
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
    final rateText =
        '1 ${expense.currencyCode} = EGP ${_formatRate(expense.exchangeRate)}';
    final timestampText = _shortDateTimeFormat.format(
      expense.exchangeRateTimestamp.toLocal(),
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: AppGlass.nested(colors: colors, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _MetadataRow(
            label: 'Rate used',
            valueBuilder: (alignEnd) => Text(
              rateText,
              textAlign: alignEnd ? TextAlign.end : TextAlign.start,
              style: AppTypography.tabular(AppTypography.labelLg)
                  .copyWith(color: colors.onSurface),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _MetadataRow(
            label: 'Rate timestamp',
            valueBuilder: (alignEnd) => Text(
              timestampText,
              textAlign: alignEnd ? TextAlign.end : TextAlign.start,
              style: AppTypography.tabular(AppTypography.bodySm)
                  .copyWith(color: colors.onSurface),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerRight,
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
                        'Locked snapshot',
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
                alignment: Alignment.centerRight,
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
              label: 'Edit',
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
    final enabled = onPressed != null;
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    final label = isDeleting ? 'Deleting...' : 'Delete';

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

class _ScrollableStateContainer extends StatelessWidget {
  const _ScrollableStateContainer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}

Future<void> _undoDelete({
  required ProviderContainer container,
  required ScaffoldMessengerState messenger,
  required Expense deleted,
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
          content: Text(_friendlyError(error, 'Could not restore expense.')),
        ),
      );
  }
}

Expense? _findExpense(List<Expense> expenses, String rawId) {
  for (final expense in expenses) {
    if (expense.id == rawId) return expense;
  }
  try {
    final decoded = Uri.decodeComponent(rawId);
    if (decoded != rawId) {
      for (final expense in expenses) {
        if (expense.id == decoded) return expense;
      }
    }
  } on ArgumentError {
    // Ignore malformed percent-encoding and treat as not found.
  }
  return null;
}

String _formatRate(double rate) => rate.toStringAsFixed(2);

IconData _categoryIcon(ExpenseCategory category) => switch (category) {
  ExpenseCategory.food => Icons.restaurant_outlined,
  ExpenseCategory.transport => Icons.directions_bus_outlined,
  ExpenseCategory.phoneInternet => Icons.wifi_outlined,
  ExpenseCategory.studyMaterials => Icons.menu_book_outlined,
  ExpenseCategory.outings => Icons.local_activity_outlined,
  ExpenseCategory.bills => Icons.receipt_outlined,
  ExpenseCategory.health => Icons.medical_services_outlined,
  ExpenseCategory.other => Icons.category_outlined,
};

IconData _walletIcon(Wallet wallet) => switch (wallet) {
  Wallet.cash => Icons.payments_outlined,
  Wallet.card => Icons.credit_card_outlined,
  Wallet.mobileWallet => Icons.smartphone_rounded,
};

String _friendlyError(Object error, String fallback) {
  if (error is AppException) return error.userMessage;
  return fallback;
}

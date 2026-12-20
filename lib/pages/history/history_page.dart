import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/date_cycle_utils.dart';
import '../../enums/category.dart';
import '../../l10n/app_strings.dart';
import '../../logic/history_filter.dart';
import '../../models/expense.dart';
import '../../providers/expenses_provider.dart';
import '../../providers/history_filter_provider.dart';
import '../../providers/history_providers.dart';
import '../../providers/p2_sources.dart';
import '../../providers/settings_provider.dart';
import '../../providers/today_provider.dart';
import '../../router.dart';
import '../../theme/theme.dart';
import '../../widgets/expense_row.dart';
import '../../widgets/floating_nav_bar.dart';
import '../../widgets/state_widgets.dart';
import '../shared/expense_ui_helpers.dart';

/// Calendar-month expense history with search, category filters, day grouping,
/// and cross-tab safe delete/undo.
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  late final TextEditingController _searchController;
  final FocusNode _searchFocusNode = FocusNode();
  final Set<String> _deletingIds = <String>{};

  @override
  void initState() {
    super.initState();
    final initialQuery = ref.read(historyFilterProvider).query;
    _searchController = TextEditingController(text: initialQuery);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    ref.read(historyFilterProvider.notifier).search(value);
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(historyFilterProvider.notifier).search('');
  }

  void _clearFilters() {
    _searchController.clear();
    ref.read(historyFilterProvider.notifier).clear();
  }

  void _selectCategory(ExpenseCategory? category) {
    ref.read(historyFilterProvider.notifier).selectCategory(category);
  }

  void _previousMonth() {
    ref.read(historyFilterProvider.notifier).previousMonth();
  }

  void _nextMonth() {
    ref.read(historyFilterProvider.notifier).nextMonth();
  }

  void _jumpToCurrentMonth(DateTime today) {
    ref.read(historyFilterProvider.notifier).showMonth(today.year, today.month);
  }

  void _retryLoad() {
    ref.invalidate(expensesProvider);
  }

  Future<void> _handleRefresh() async {
    try {
      await Future.wait<void>(<Future<void>>[
        ref.read(settingsProvider.notifier).load(),
        ref.read(expensesProvider.notifier).load(),
      ]);
    } on AppException catch (error) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      _presentSnackBar(
        ScaffoldMessenger.of(context),
        message: s.friendlyError(error, fallback: s.couldNotRefreshExpenses),
        margin: _snackBarMargin(context),
      );
    } catch (error) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      _presentSnackBar(
        ScaffoldMessenger.of(context),
        message: s.friendlyError(error, fallback: s.couldNotRefreshExpenses),
        margin: _snackBarMargin(context),
      );
    }
  }

  Future<void> _deleteExpense(Expense expense) async {
    if (!_deletingIds.add(expense.id)) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final fallbackMargin = _snackBarMargin(context);
    final initialStrings = AppStrings.of(context);
    try {
      final deleted = await container
          .read(expensesProvider.notifier)
          .delete(expense.id);
      if (!mounted) return;
      final s = AppStrings.of(context);
      final margin = _snackBarMargin(context);
      _presentSnackBar(
        messenger,
        message: s.deletedExpenseSnack(deleted.title),
        margin: margin,
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: s.undo,
          onPressed: () => _undoDelete(
            container: container,
            messenger: messenger,
            deleted: deleted,
            strings: s,
            fallbackMargin: fallbackMargin,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _presentSnackBar(
        messenger,
        message: initialStrings.friendlyError(
          error,
          fallback: initialStrings.couldNotDeleteExpense,
        ),
        margin: _snackBarMargin(context),
      );
    } finally {
      _deletingIds.remove(expense.id);
    }
  }

  Future<void> _undoDelete({
    required ProviderContainer container,
    required ScaffoldMessengerState messenger,
    required Expense deleted,
    required AppStrings strings,
    required EdgeInsets fallbackMargin,
  }) async {
    try {
      await container.read(expensesProvider.notifier).undo(deleted);
    } catch (error) {
      if (!messenger.mounted) return;
      final activeStrings = mounted ? AppStrings.of(context) : strings;
      final margin = mounted ? _snackBarMargin(context) : fallbackMargin;
      _presentSnackBar(
        messenger,
        message: activeStrings.friendlyError(
          error,
          fallback: activeStrings.couldNotRestoreExpense,
        ),
        margin: margin,
      );
    }
  }

  EdgeInsets _snackBarMargin(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (keyboardOpen) {
      return const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      );
    }
    return EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      FloatingNavBar.reservedHeight +
          MediaQuery.paddingOf(context).bottom +
          AppSpacing.sm,
    );
  }

  void _presentSnackBar(
    ScaffoldMessengerState messenger, {
    required String message,
    required EdgeInsets margin,
    Duration duration = const Duration(seconds: 4),
    SnackBarAction? action,
  }) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: margin,
          duration: duration,
          content: Text(message),
          action: action,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(historyFilterProvider.select((f) => f.query), (
      previous,
      next,
    ) {
      if (_searchController.text != next) {
        _searchController.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
      }
    });

    final today = ref.watch(todayProvider);
    final filter = ref.watch(historyFilterProvider);
    final expenseSourceAsync = ref.watch(expenseSourceProvider);
    final historyMonthAsync = ref.watch(historyMonthProvider);

    final isReloadingAfterError =
        expenseSourceAsync.isLoading &&
        (!expenseSourceAsync.hasValue || expenseSourceAsync.hasError);
    final error = isReloadingAfterError
        ? null
        : (!historyMonthAsync.isLoading && historyMonthAsync.hasError
              ? historyMonthAsync.error
              : null);
    final isLoading =
        isReloadingAfterError || (!historyMonthAsync.hasValue && error == null);

    final isCurrentMonth =
        filter.year == today.year && filter.month == today.month;
    final canGoNext =
        filter.year < today.year ||
        (filter.year == today.year && filter.month < today.month);
    final canGoPrevious = filter.year > 1 || filter.month > 1;

    final s = AppStrings.of(context);
    final fullMonthLabel = s.formatFullMonthYear(filter.year, filter.month);
    final compactMonthLabel = s.formatCompactMonthYear(
      filter.year,
      filter.month,
    );

    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final useCompactMonth = screenWidth < 360 || textScale > 1.3;
    final displayMonthLabel = useCompactMonth
        ? compactMonthLabel
        : fullMonthLabel;
    final horizontalPadding = screenWidth < 360
        ? AppSpacing.md
        : AppSpacing.pageMargin;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final navClearance =
        FloatingNavBar.reservedHeight + MediaQuery.paddingOf(context).bottom;
    final scrollBottomPadding = keyboardOpen
        ? AppSpacing.lg
        : navClearance + AppSpacing.lg;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: <Widget>[
            _buildBody(
              context: context,
              today: today,
              filter: filter,
              isLoading: isLoading,
              error: error,
              preparedMonth: historyMonthAsync.value,
              isCurrentMonth: isCurrentMonth,
              canGoPrevious: canGoPrevious,
              canGoNext: canGoNext,
              fullMonthLabel: fullMonthLabel,
              displayMonthLabel: displayMonthLabel,
              horizontalPadding: horizontalPadding,
              scrollBottomPadding: scrollBottomPadding,
              navClearance: navClearance,
            ),
            if (!keyboardOpen)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: BottomFadeScrim(height: navClearance + AppSpacing.md),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required DateTime today,
    required HistoryFilter filter,
    required bool isLoading,
    required Object? error,
    required HistoryMonth? preparedMonth,
    required bool isCurrentMonth,
    required bool canGoPrevious,
    required bool canGoNext,
    required String fullMonthLabel,
    required String displayMonthLabel,
    required double horizontalPadding,
    required double scrollBottomPadding,
    required double navClearance,
  }) {
    final s = AppStrings.of(context);
    final header = _HistoryHeader(
      monthLabel: displayMonthLabel,
      fullMonthLabel: fullMonthLabel,
      isCurrentMonth: isCurrentMonth,
      canGoPrevious: canGoPrevious,
      canGoNext: canGoNext,
      onPreviousMonth: _previousMonth,
      onNextMonth: _nextMonth,
      onJumpToCurrentMonth: () => _jumpToCurrentMonth(today),
    );

    if (isLoading) {
      return Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.sm,
            ),
            child: header,
          ),
          Expanded(
            child: ScrollableStateWrapper(
              bottomClearance: navClearance,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: LoadingView(message: s.loadingExpenses),
              ),
            ),
          ),
        ],
      );
    }

    if (error != null) {
      return Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.sm,
            ),
            child: header,
          ),
          Expanded(
            child: ScrollableStateWrapper(
              bottomClearance: navClearance,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ErrorView(
                message: s.friendlyError(
                  error,
                  fallback: s.couldNotLoadExpenses,
                ),
                retryLabel: s.tryAgain,
                onRetry: _retryLoad,
              ),
            ),
          ),
        ],
      );
    }

    final month = preparedMonth;
    if (month == null || month.items.isEmpty) {
      return Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.sm,
            ),
            child: header,
          ),
          Expanded(
            child: RefreshIndicator(
              color: Theme.of(context).colorScheme.primary,
              backgroundColor: context.colors.surface,
              onRefresh: _handleRefresh,
              child: ScrollableStateWrapper(
                physics: const AlwaysScrollableScrollPhysics(),
                bottomClearance: navClearance,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: EmptyView(
                  icon: Icons.receipt_long_outlined,
                  title: isCurrentMonth
                      ? s.noExpensesThisMonth
                      : s.noExpensesInMonth(fullMonthLabel),
                  subtitle: isCurrentMonth
                      ? s.logExpenseToStartHistory
                      : s.nothingRecordedDuringMonth,
                  actionLabel: isCurrentMonth
                      ? s.addExpense
                      : s.backToCurrentMonth,
                  onAction: isCurrentMonth
                      ? () => context.push(AppRoutes.addExpense)
                      : () => _jumpToCurrentMonth(today),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final allPages = math.max(1, (month.items.length / historyPageSize).ceil());
    final filtered = filterMonth(
      month,
      HistoryFilter(
        year: filter.year,
        month: filter.month,
        query: filter.query,
        category: filter.category,
        pages: allPages,
      ),
    ).items;

    final hasActiveFilter =
        filter.query.trim().isNotEmpty || filter.category != null;
    final filteredTotalPiastres = _sumPiastres(filtered);
    final entries = _buildGroupedEntries(filtered, today, s);

    return RefreshIndicator(
      color: Theme.of(context).colorScheme.primary,
      backgroundColor: context.colors.surface,
      onRefresh: _handleRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: <Widget>[
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              0,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  header,
                  const SizedBox(height: AppSpacing.md),
                  _SearchBar(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    hasText: filter.query.isNotEmpty,
                    onChanged: _onSearchChanged,
                    onClear: _clearSearch,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _CategoryFilterStrip(
              selectedCategory: filter.category,
              onSelect: _selectCategory,
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.sm,
              horizontalPadding,
              AppSpacing.md,
            ),
            sliver: SliverToBoxAdapter(
              child: _SummaryStrip(
                totalPiastres: filteredTotalPiastres,
                count: filtered.length,
                hasActiveFilter: hasActiveFilter,
                onClearFilters: _clearFilters,
              ),
            ),
          ),
          if (filtered.isEmpty)
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverToBoxAdapter(
                child: EmptyView(
                  icon: Icons.search_off_rounded,
                  title: s.noMatchingExpenses,
                  subtitle: s.tryDifferentKeyword,
                  actionLabel: s.clearFilters,
                  onAction: _clearFilters,
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverList.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  return switch (entry) {
                    _DayHeaderEntry() => Padding(
                      padding: EdgeInsets.only(
                        top: entry.isFirstGroup ? 0 : AppSpacing.md,
                        bottom: AppSpacing.sm,
                      ),
                      child: _DayHeaderPill(
                        label: entry.label,
                        totalPiastres: entry.totalPiastres,
                      ),
                    ),
                    _ExpenseEntry() => Padding(
                      padding: EdgeInsets.only(
                        bottom: entry.isLastInGroup ? 0 : AppSpacing.sm,
                      ),
                      child: ExpenseRow(
                        title: entry.expense.title,
                        subtitle: _expenseSubtitle(entry.expense, s),
                        amountText: s.formatEgp(entry.expense.amountInEgp),
                        secondaryAmountText: entry.expense.isEgp
                            ? null
                            : s.formatMoney(
                                entry.expense.amount,
                                entry.expense.currencyCode,
                              ),
                        icon: categoryIcon(entry.expense.category),
                        iconHeroTag: 'expense-icon-${entry.expense.id}',
                        deleteTooltip: s.delete,
                        onTap: () => context.push(
                          AppRoutes.expenseDetails.replaceFirst(
                            ':id',
                            Uri.encodeComponent(entry.expense.id),
                          ),
                        ),
                        onDelete: () => _deleteExpense(entry.expense),
                      ),
                    ),
                  };
                },
              ),
            ),
          SliverToBoxAdapter(child: SizedBox(height: scrollBottomPadding)),
        ],
      ),
    );
  }
}

class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({
    required this.monthLabel,
    required this.fullMonthLabel,
    required this.isCurrentMonth,
    required this.canGoPrevious,
    required this.canGoNext,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onJumpToCurrentMonth,
  });

  final String monthLabel;
  final String fullMonthLabel;
  final bool isCurrentMonth;
  final bool canGoPrevious;
  final bool canGoNext;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onJumpToCurrentMonth;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxSwitcherWidth = constraints.hasBoundedWidth
            ? math.max(120.0, constraints.maxWidth * 0.62)
            : 220.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    s.calendarMonth,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySm.copyWith(
                      color: colors.onSurfaceMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      s.history,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTypography.headlineLg.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxSwitcherWidth),
              child: _MonthSwitcherPill(
                monthLabel: monthLabel,
                fullMonthLabel: fullMonthLabel,
                isCurrentMonth: isCurrentMonth,
                canGoPrevious: canGoPrevious,
                canGoNext: canGoNext,
                onPreviousMonth: onPreviousMonth,
                onNextMonth: onNextMonth,
                onJumpToCurrentMonth: onJumpToCurrentMonth,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MonthSwitcherPill extends StatelessWidget {
  const _MonthSwitcherPill({
    required this.monthLabel,
    required this.fullMonthLabel,
    required this.isCurrentMonth,
    required this.canGoPrevious,
    required this.canGoNext,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onJumpToCurrentMonth,
  });

  final String monthLabel;
  final String fullMonthLabel;
  final bool isCurrentMonth;
  final bool canGoPrevious;
  final bool canGoNext;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onJumpToCurrentMonth;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final previousIcon = isRtl
        ? Icons.chevron_right_rounded
        : Icons.chevron_left_rounded;
    final nextIcon = isRtl
        ? Icons.chevron_left_rounded
        : Icons.chevron_right_rounded;

    return DecoratedBox(
      decoration: AppGlass.decoration(
        colors: colors,
        radius: AppRadius.pill,
        elevated: false,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _MonthArrowButton(
              icon: previousIcon,
              label: s.previousMonth,
              enabled: canGoPrevious,
              onPressed: onPreviousMonth,
            ),
            Flexible(
              child: Tooltip(
                message: isCurrentMonth ? fullMonthLabel : s.backToCurrentMonth,
                child: Semantics(
                  button: !isCurrentMonth,
                  label: isCurrentMonth
                      ? fullMonthLabel
                      : s.tapToJumpCurrentMonth(fullMonthLabel),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: isCurrentMonth ? null : onJumpToCurrentMonth,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            monthLabel,
                            maxLines: 1,
                            softWrap: false,
                            style: AppTypography.labelLg.copyWith(
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _MonthArrowButton(
              icon: nextIcon,
              label: s.nextMonth,
              enabled: canGoNext,
              onPressed: onNextMonth,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthArrowButton extends StatelessWidget {
  const _MonthArrowButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: SizedBox(
          width: 34,
          height: 34,
          child: IconButton(
            onPressed: enabled ? onPressed : null,
            icon: Icon(icon, size: 20),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            style: IconButton.styleFrom(
              foregroundColor: colors.onGlass,
              disabledForegroundColor: colors.onSurfaceMuted.withValues(
                alpha: 0.35,
              ),
              minimumSize: const Size(34, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.hasText,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      style: AppTypography.bodyMd.copyWith(color: colors.onSurface),
      decoration: InputDecoration(
        hintText: s.searchHint,
        prefixIcon: Icon(Icons.search_rounded, color: colors.onSurfaceMuted),
        suffixIcon: hasText
            ? IconButton(
                onPressed: onClear,
                tooltip: s.clearSearch,
                icon: Icon(Icons.close_rounded, color: colors.onSurfaceMuted),
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
      ),
    );
  }
}

class _CategoryFilterStrip extends StatelessWidget {
  const _CategoryFilterStrip({
    required this.selectedCategory,
    required this.onSelect,
  });

  final ExpenseCategory? selectedCategory;
  final ValueChanged<ExpenseCategory?> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Row(
        children: <Widget>[
          _CategoryChip(
            label: s.allCategories,
            selected: selectedCategory == null,
            onTap: () => onSelect(null),
          ),
          for (final category in ExpenseCategory.values) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            _CategoryChip(
              label: s.categoryLabel(category),
              selected: selectedCategory == category,
              onTap: () => onSelect(category),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    final decoration = selected
        ? BoxDecoration(
            color: colorScheme.primary,
            borderRadius: borderRadius,
            border: Border.all(color: colorScheme.primary),
          )
        : AppGlass.nested(colors: colors, radius: AppRadius.pill);
    final textColor = selected ? colorScheme.onPrimary : colors.onGlass;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: decoration,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style: AppTypography.labelLg.copyWith(color: textColor),
                child: Text(label, maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({
    required this.totalPiastres,
    required this.count,
    required this.hasActiveFilter,
    required this.onClearFilters,
  });

  final int totalPiastres;
  final int count;
  final bool hasActiveFilter;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final totalText = s.formatEgp(totalPiastres / 100);
    final countText = s.expenseCount(count);

    final clearButton = hasActiveFilter
        ? TextButton(
            onPressed: onClearFilters,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              minimumSize: const Size(44, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              s.clear,
              maxLines: 1,
              softWrap: false,
              style: AppTypography.labelLg.copyWith(color: colors.coralText),
            ),
          )
        : null;

    return DecoratedBox(
      decoration: AppGlass.nested(colors: colors, radius: AppRadius.base),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final stackVertically =
                constraints.maxWidth < 360 && textScale > 1.35;

            if (stackVertically) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            totalText,
                            maxLines: 1,
                            softWrap: false,
                            style: AppTypography.tabular(AppTypography.labelLg)
                                .copyWith(color: colors.onSurface),
                          ),
                        ),
                      ),
                      if (clearButton != null) ...<Widget>[
                        const SizedBox(width: AppSpacing.xs),
                        clearButton,
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs / 2),
                  Text(
                    countText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySm.copyWith(
                      color: colors.onSurfaceMuted,
                    ),
                  ),
                ],
              );
            }

            final maxCountWidth = constraints.hasBoundedWidth
                ? math.min(148.0, constraints.maxWidth * 0.45)
                : 148.0;

            return Row(
              children: <Widget>[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      totalText,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTypography.tabular(AppTypography.labelLg)
                          .copyWith(color: colors.onSurface),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxCountWidth),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      countText,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.end,
                      style: AppTypography.bodySm.copyWith(
                        color: colors.onSurfaceMuted,
                      ),
                    ),
                  ),
                ),
                if (clearButton != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  clearButton,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DayHeaderPill extends StatelessWidget {
  const _DayHeaderPill({required this.label, required this.totalPiastres});

  final String label;
  final int totalPiastres;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final totalText = AppStrings.of(context).formatEgp(totalPiastres / 100);
    return DecoratedBox(
      decoration: AppGlass.nested(colors: colors, radius: AppRadius.base),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxTotalWidth = constraints.hasBoundedWidth
                ? math.min(148.0, constraints.maxWidth * 0.45)
                : 148.0;
            return Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelLg.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxTotalWidth),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      totalText,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTypography.tabular(AppTypography.labelLg)
                          .copyWith(color: colors.onSurfaceMuted),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

sealed class _HistoryListEntry {
  const _HistoryListEntry();
}

final class _DayHeaderEntry extends _HistoryListEntry {
  const _DayHeaderEntry({
    required this.label,
    required this.totalPiastres,
    required this.isFirstGroup,
  });

  final String label;
  final int totalPiastres;
  final bool isFirstGroup;
}

final class _ExpenseEntry extends _HistoryListEntry {
  const _ExpenseEntry({required this.expense, required this.isLastInGroup});

  final Expense expense;
  final bool isLastInGroup;
}

List<_HistoryListEntry> _buildGroupedEntries(
  List<Expense> expenses,
  DateTime today,
  AppStrings s,
) {
  if (expenses.isEmpty) return const <_HistoryListEntry>[];

  final byDay = <DateTime, List<Expense>>{};
  for (final expense in expenses) {
    final day = dateOnly(expense.date);
    (byDay[day] ??= <Expense>[]).add(expense);
  }

  final sortedDays = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  final todayDay = dateOnly(today);
  final yesterdayDay = DateTime(
    todayDay.year,
    todayDay.month,
    todayDay.day - 1,
  );

  final entries = <_HistoryListEntry>[];
  for (var groupIndex = 0; groupIndex < sortedDays.length; groupIndex++) {
    final day = sortedDays[groupIndex];
    final items = byDay[day]!..sort(newestFirst);
    final dayTotalPiastres = _sumPiastres(items);
    final dateStr = s.formatHeaderDate(day);
    final label = day == todayDay
        ? '${s.today} · $dateStr'
        : day == yesterdayDay
        ? '${s.yesterday} · $dateStr'
        : dateStr;

    entries.add(
      _DayHeaderEntry(
        label: label,
        totalPiastres: dayTotalPiastres,
        isFirstGroup: groupIndex == 0,
      ),
    );
    for (var i = 0; i < items.length; i++) {
      entries.add(
        _ExpenseEntry(expense: items[i], isLastInGroup: i == items.length - 1),
      );
    }
  }
  return entries;
}

int _toPiastres(double egp) => (egp * 100).round();

int _sumPiastres(Iterable<Expense> expenses) {
  var total = 0;
  for (final expense in expenses) {
    total += _toPiastres(expense.amountInEgp);
  }
  return total;
}

String _expenseSubtitle(Expense expense, AppStrings s) =>
    '${s.categoryLabel(expense.category)} · ${s.shortWalletLabel(expense.wallet)}';

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/date_cycle_utils.dart';
import '../../core/utils/expense_id_generator.dart';
import '../../core/validators/expense_validator.dart';
import '../../enums/category.dart';
import '../../enums/wallet.dart';
import '../../l10n/app_strings.dart';
import '../../logic/daily_limit.dart';
import '../../logic/quick_add_parser.dart';
import '../../models/app_settings.dart';
import '../../models/expense.dart';
import '../../providers/daily_limit_providers.dart';
import '../../providers/expenses_provider.dart';
import '../../providers/initial_load_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/today_provider.dart';
import '../../router.dart';
import '../../theme/theme.dart';
import '../../widgets/allowance_countdown.dart';
import '../../widgets/daily_limit_card.dart';
import '../../widgets/expense_row.dart';
import '../../widgets/floating_nav_bar.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/quick_add_field.dart';
import '../../widgets/state_widgets.dart';
import '../shared/expense_ui_helpers.dart';

/// Main Home screen showing today's dynamic daily limit, allowance countdown,
/// today's expenses, and quick-add expense bar.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final Set<String> _deletingIds = <String>{};
  bool _isDismissingWarnings = false;

  Future<void> _dismissWarnings() async {
    if (_isDismissingWarnings) return;
    setState(() => _isDismissingWarnings = true);
    try {
      await ref.read(initialLoadProvider.notifier).acknowledgeWarnings();
    } catch (error) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      _showSnackBar(
        s.friendlyError(error, fallback: s.couldNotDismissWarnings),
      );
    } finally {
      if (mounted) {
        setState(() => _isDismissingWarnings = false);
      }
    }
  }

  Future<bool> _handleQuickAdd(String rawInput) async {
    final s = AppStrings.of(context);
    final (:parsed, :needsReview) = _parseQuickAdd(rawInput);
    if (needsReview) {
      _showSnackBar(s.quickAddNeedsReview);
      return false;
    }
    if (parsed == null) {
      _showSnackBar(s.quickAddInvalid);
      return false;
    }

    final now = ref.read(clockProvider)();
    final today = ref.read(todayProvider);
    final purchaseDate = DateTime(
      today.year,
      today.month,
      today.day,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
      now.microsecond,
    );

    final expense = Expense.egp(
      id: nextExpenseId(now),
      title: parsed.title,
      amount: parsed.amount,
      category: parsed.category,
      wallet: Wallet.defaultWallet,
      date: purchaseDate,
      savedAt: now,
    );

    try {
      await ref.read(expensesProvider.notifier).add(expense);
      if (!mounted) return true;
      final currentStrings = AppStrings.of(context);
      _showSnackBar(
        currentStrings.addedExpenseSnack(
          expense.title,
          currentStrings.formatEgp(expense.amountInEgp),
        ),
      );
      return true;
    } catch (error) {
      if (!mounted) return false;
      final currentStrings = AppStrings.of(context);
      _showSnackBar(
        currentStrings.friendlyError(
          error,
          fallback: currentStrings.couldNotSaveExpense,
        ),
      );
      return false;
    }
  }

  Future<void> _deleteExpense(Expense expense) async {
    if (!_deletingIds.add(expense.id)) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final s = AppStrings.of(context);
    try {
      final deleted = await container
          .read(expensesProvider.notifier)
          .delete(expense.id);
      if (!mounted) return;
      final currentStrings = AppStrings.of(context);
      final fallbackMargin = _snackBarMargin(context);
      _showHomeSnackBar(
        context,
        messenger: messenger,
        message: currentStrings.deletedExpenseSnack(deleted.title),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: currentStrings.undo,
          onPressed: () => _undoDelete(
            container: container,
            messenger: messenger,
            deleted: deleted,
            strings: currentStrings,
            fallbackMargin: fallbackMargin,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _showSnackBar(s.friendlyError(error, fallback: s.couldNotDeleteExpense));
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

  void _retryLoad() {
    ref.invalidate(expensesProvider);
    ref.invalidate(settingsProvider);
  }

  Future<void> _handleRefresh() async {
    ref.read(todayProvider.notifier).refresh();
    try {
      await Future.wait<void>(<Future<void>>[
        ref.read(settingsProvider.notifier).load(),
        ref.read(expensesProvider.notifier).load(),
      ]);
    } on AppException catch (error) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      _showSnackBar(s.friendlyError(error, fallback: s.couldNotRefreshBudget));
    } catch (error) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      _showSnackBar(s.friendlyError(error, fallback: s.couldNotRefreshBudget));
    }
  }

  double _quickAddBottomOffset(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return keyboardOpen
        ? AppSpacing.sm
        : FloatingNavBar.reservedHeight + MediaQuery.paddingOf(context).bottom;
  }

  EdgeInsets _snackBarMargin(BuildContext context) {
    return EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      _quickAddBottomOffset(context) + 64,
    );
  }

  void _showSnackBar(String message) {
    _showHomeSnackBar(context, message: message);
  }

  void _showHomeSnackBar(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 4),
    SnackBarAction? action,
    ScaffoldMessengerState? messenger,
  }) {
    _presentSnackBar(
      messenger ?? ScaffoldMessenger.of(context),
      message: message,
      margin: _snackBarMargin(context),
      duration: duration,
      action: action,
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
    final today = ref.watch(todayProvider);
    final startupAsync = ref.watch(initialLoadProvider);
    final expensesAsync = ref.watch(expensesProvider);
    final dailyLimitAsync = ref.watch(dailyLimitProvider);
    final todayExpensesAsync = ref.watch(todayExpensesProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final daysLeftAsync = ref.watch(daysLeftProvider);

    final warnings = startupAsync.value?.warnings ?? const <AppException>[];
    final isReloadingAfterError =
        (expensesAsync.isLoading &&
            (!expensesAsync.hasValue || expensesAsync.hasError)) ||
        (settingsAsync.isLoading &&
            (!settingsAsync.hasValue || settingsAsync.hasError));
    final error = isReloadingAfterError
        ? null
        : _firstError(dailyLimitAsync, settingsAsync, todayExpensesAsync);
    final hasData =
        error == null &&
        dailyLimitAsync.hasValue &&
        settingsAsync.hasValue &&
        todayExpensesAsync.hasValue;

    final double? usageRatio;
    final bool isOverBudget;
    if (hasData) {
      final limit = dailyLimitAsync.requireValue;
      final budget = settingsAsync.requireValue.monthlyBudget;
      usageRatio = budget > 0 ? limit.cycleSpent / budget : 0.0;
      isOverBudget = limit.isOverBudget || usageRatio > 1.0;
    } else {
      usageRatio = null;
      isOverBudget = false;
    }

    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 360
        ? AppSpacing.md
        : AppSpacing.pageMargin;
    final bottomClearance = _quickAddBottomOffset(context);
    final bottomScrimHeight = bottomClearance + 76;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: <Widget>[
            _buildBody(
              context: context,
              today: today,
              warnings: warnings,
              error: error,
              hasData: hasData,
              usageRatio: usageRatio,
              isOverBudget: isOverBudget,
              dailyLimit: hasData ? dailyLimitAsync.requireValue : null,
              settings: hasData ? settingsAsync.requireValue : null,
              todayExpenses: hasData ? todayExpensesAsync.requireValue : null,
              daysLeft: hasData
                  ? (daysLeftAsync.value ??
                        dailyLimitAsync.requireValue.daysLeft)
                  : null,
              horizontalPadding: horizontalPadding,
              scrollBottomPadding: bottomScrimHeight,
            ),
            if (hasData) ...<Widget>[
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: BottomFadeScrim(
                  height: bottomScrimHeight,
                  midStop: 0.45,
                  midAlpha: 0.88,
                ),
              ),
              Positioned(
                left: horizontalPadding,
                right: horizontalPadding,
                bottom: bottomClearance,
                child: QuickAddField(
                  onSubmit: _handleQuickAdd,
                  hintText: AppStrings.of(context).quickAddHint,
                  sendTooltip: AppStrings.of(context).quickAddTooltip,
                  sendSemanticsLabel: AppStrings.of(context).quickAddSemantics,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required DateTime today,
    required List<AppException> warnings,
    required Object? error,
    required bool hasData,
    required double? usageRatio,
    required bool isOverBudget,
    required DailyLimit? dailyLimit,
    required AppSettings? settings,
    required List<Expense>? todayExpenses,
    required int? daysLeft,
    required double horizontalPadding,
    required double scrollBottomPadding,
  }) {
    final s = AppStrings.of(context);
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
            child: _HomeHeader(
              dateText: s.formatHeaderDate(today),
              usageRatio: null,
              isOverBudget: false,
              onOpenSettings: () => context.go(AppRoutes.settings),
            ),
          ),
          Expanded(
            child: ScrollableStateWrapper(
              bottomClearance:
                  FloatingNavBar.reservedHeight +
                  MediaQuery.paddingOf(context).bottom,
              child: ErrorView(
                message: s.friendlyError(error, fallback: s.couldNotLoadBudget),
                retryLabel: s.tryAgain,
                onRetry: _retryLoad,
              ),
            ),
          ),
        ],
      );
    }

    if (!hasData ||
        dailyLimit == null ||
        settings == null ||
        todayExpenses == null ||
        daysLeft == null) {
      return Column(
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.sm,
            ),
            child: _HomeHeader(
              dateText: s.formatHeaderDate(today),
              usageRatio: null,
              isOverBudget: false,
              onOpenSettings: () => context.go(AppRoutes.settings),
            ),
          ),
          Expanded(
            child: ScrollableStateWrapper(
              bottomClearance:
                  FloatingNavBar.reservedHeight +
                  MediaQuery.paddingOf(context).bottom,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: LoadingView(message: s.calculatingDailyTarget),
              ),
            ),
          ),
        ],
      );
    }

    final (tone, statusLabel) = _resolveLimitStatus(dailyLimit, settings, s);
    final remainingCycleText = s.remainingCycleSummary(
      remainingInCycle: dailyLimit.remainingInCycle,
      monthlyBudget: settings.monthlyBudget,
      daysLeft: daysLeft,
    );
    final cycleProgress = settings.monthlyBudget > 0
        ? (dailyLimit.cycleSpent / settings.monthlyBudget).clamp(0.0, 1.0)
        : 0.0;
    final nextDate = nextAllowanceDate(today, settings.allowanceDay);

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
                  _HomeHeader(
                    dateText: s.formatHeaderDate(today),
                    usageRatio: usageRatio,
                    isOverBudget: isOverBudget,
                    onOpenSettings: () => context.go(AppRoutes.settings),
                  ),
                  if (warnings.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.md),
                    _StartupWarningsBanner(
                      warnings: warnings,
                      isDismissing: _isDismissingWarnings,
                      onDismiss: _dismissWarnings,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  DailyLimitCard(
                    availableText: s.formatEgp(dailyLimit.availableNow),
                    statusLabel: statusLabel,
                    tone: tone,
                    dailyTargetText: s.formatEgp(dailyLimit.dailyTarget),
                    spentTodayText: s.formatEgp(dailyLimit.spentToday),
                    availableLabel: s.availableToSpendNow,
                    dailyTargetLabel: s.dailyTarget,
                    spentTodayLabel: s.spentToday,
                    remainingCycleLabel: s.remainingCycleBudget,
                    addButtonLabel: s.addExpense,
                    addButtonMeta: s.addButtonMeta,
                    onAddExpense: () => context.push(AppRoutes.addExpense),
                    remainingCycleText: remainingCycleText,
                    cycleProgress: cycleProgress,
                    footer: AllowanceCountdown(
                      daysLeft: daysLeft,
                      customLabel: s.nextAllowanceCountdown(daysLeft),
                      nextAllowanceDateText: s.formatShortMonthDay(nextDate),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  _SectionHeader(
                    onViewAll: () => context.go(AppRoutes.history),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            ),
          ),
          if (todayExpenses.isEmpty)
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverToBoxAdapter(
                child: EmptyView(
                  icon: Icons.receipt_long_outlined,
                  title: s.noExpensesTodayTitle,
                  subtitle: s.noExpensesTodaySubtitle,
                  actionLabel: s.addExpense,
                  onAction: () => context.push(AppRoutes.addExpense),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              sliver: SliverList.builder(
                itemCount: todayExpenses.length,
                itemBuilder: (context, index) {
                  final expense = todayExpenses[index];
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index < todayExpenses.length - 1
                          ? AppSpacing.sm
                          : 0,
                    ),
                    child: ExpenseRow(
                      title: expense.title,
                      subtitle: _expenseSubtitle(expense, s),
                      amountText: s.formatEgp(expense.amountInEgp),
                      secondaryAmountText: expense.isEgp
                          ? null
                          : s.formatMoney(expense.amount, expense.currencyCode),
                      icon: categoryIcon(expense.category),
                      iconHeroTag: 'expense-icon-${expense.id}',
                      deleteTooltip: s.delete,
                      onTap: () => context.push(
                        AppRoutes.expenseDetails.replaceFirst(
                          ':id',
                          Uri.encodeComponent(expense.id),
                        ),
                      ),
                      onDelete: () => _deleteExpense(expense),
                    ),
                  );
                },
              ),
            ),
          SliverToBoxAdapter(child: SizedBox(height: scrollBottomPadding)),
        ],
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.dateText,
    required this.usageRatio,
    required this.isOverBudget,
    required this.onOpenSettings,
  });

  final String dateText;
  final double? usageRatio;
  final bool isOverBudget;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                s.today,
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
                  dateText,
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
        if (usageRatio != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            fit: FlexFit.loose,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: _CycleUsagePill(
                usageRatio: usageRatio!,
                isOverBudget: isOverBudget,
              ),
            ),
          ),
        ],
        const SizedBox(width: AppSpacing.sm),
        _SettingsButton(onTap: onOpenSettings),
      ],
    );
  }
}

class _CycleUsagePill extends StatelessWidget {
  const _CycleUsagePill({required this.usageRatio, required this.isOverBudget});

  final double usageRatio;
  final bool isOverBudget;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final safeRatio = usageRatio.isFinite && usageRatio > 0 ? usageRatio : 0.0;
    final ringTarget = safeRatio.clamp(0.0, 1.0);
    final percentUsed = safeRatio * 100;
    final percentText = percentUsed > 999 ? '999%+' : '${percentUsed.round()}%';
    final ringColor = isOverBudget ? colors.danger : colorScheme.primary;
    final percentColor = isOverBudget ? colors.coralText : colors.onSurface;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.glass,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: colors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: ringTarget),
            duration: AppTheme.ringDraw,
            curve: AppTheme.easeOut,
            builder: (context, value, _) {
              return SizedBox(
                width: 18,
                height: 18,
                child: CustomPaint(
                  painter: _UsageRingPainter(
                    progress: value,
                    trackColor: colors.track,
                    progressColor: ringColor,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
          Text(
            percentText,
            maxLines: 1,
            softWrap: false,
            style: AppTypography.tabular(AppTypography.labelLg)
                .copyWith(color: percentColor),
          ),
          const SizedBox(width: 3),
          Text(
            AppStrings.of(context).used,
            maxLines: 1,
            softWrap: false,
            style: AppTypography.labelSm.copyWith(color: colors.onSurfaceMuted),
          ),
        ],
      ),
    );
  }
}

class _UsageRingPainter extends CustomPainter {
  const _UsageRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 2.6;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;
    final arcPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(_UsageRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor;
}

class _SettingsButton extends StatelessWidget {
  const _SettingsButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return Tooltip(
      message: s.settings,
      child: Semantics(
        button: true,
        label: s.settings,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.glass,
              shape: BoxShape.circle,
              border: Border.all(color: colors.glassBorder),
            ),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: Icon(Icons.tune_rounded, size: 20, color: colors.onGlass),
            ),
          ),
        ),
      ),
    );
  }
}

class _StartupWarningsBanner extends StatelessWidget {
  const _StartupWarningsBanner({
    required this.warnings,
    required this.isDismissing,
    required this.onDismiss,
  });

  final List<AppException> warnings;
  final bool isDismissing;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final uniqueMessages = <String>{
      for (final warning in warnings) s.errorMessage(warning.code),
    }.toList(growable: false);

    return GlassCard(
      elevated: false,
      radius: AppRadius.md,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: colors.coralText,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var i = 0; i < uniqueMessages.length; i++) ...<Widget>[
                  Text(
                    uniqueMessages[i],
                    style: AppTypography.bodySm.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  if (i < uniqueMessages.length - 1)
                    const SizedBox(height: AppSpacing.xs),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          TextButton(
            onPressed: isDismissing ? null : onDismiss,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              minimumSize: const Size(48, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              s.dismiss,
              style: AppTypography.labelLg.copyWith(color: colors.coralText),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.onViewAll});

  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            s.todaysExpenses,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.titleMd.copyWith(color: colors.onSurface),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        TextButton(
          onPressed: onViewAll,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            minimumSize: const Size(48, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            s.viewAll,
            style: AppTypography.labelLg.copyWith(color: colors.onSurfaceMuted),
          ),
        ),
      ],
    );
  }
}

class _ParsedQuickAdd {
  const _ParsedQuickAdd({
    required this.title,
    required this.amount,
    required this.category,
  });

  final String title;
  final double amount;
  final ExpenseCategory category;
}

({_ParsedQuickAdd? parsed, bool needsReview}) _parseQuickAdd(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return (parsed: null, needsReview: false);

  final result = parseQuickAdd(trimmed);
  if (result == null) return (parsed: null, needsReview: false);
  if (result.needsReview) return (parsed: null, needsReview: true);

  final title = result.title.trim();
  if (ExpenseValidator.title(title) != null) {
    return (parsed: null, needsReview: false);
  }

  final normalizedAmountText = result.amount.toStringAsFixed(2);
  if (ExpenseValidator.amount(normalizedAmountText) != null) {
    return (parsed: null, needsReview: false);
  }
  final parsedAmount = ExpenseValidator.parseAmount(normalizedAmountText);
  if (parsedAmount == null || parsedAmount <= 0) {
    return (parsed: null, needsReview: false);
  }

  return (
    parsed: _ParsedQuickAdd(
      title: title,
      amount: parsedAmount,
      category: result.category ?? ExpenseCategory.other,
    ),
    needsReview: false,
  );
}

(DailyLimitTone, String) _resolveLimitStatus(
  DailyLimit limit,
  AppSettings settings,
  AppStrings s,
) {
  if (limit.isOverBudget || limit.availableNow < 0) {
    return (DailyLimitTone.overBudget, s.statusOverBudget);
  }
  final tightDaily =
      limit.dailyTarget == 0 || limit.availableNow <= limit.dailyTarget * 0.25;
  final tightCycle =
      settings.monthlyBudget > 0 &&
      limit.remainingInCycle <= settings.monthlyBudget * 0.15;
  if (tightDaily || tightCycle) {
    return (DailyLimitTone.caution, s.statusTightBudget);
  }
  return (DailyLimitTone.onTrack, s.statusOnTrack);
}

String _expenseSubtitle(Expense expense, AppStrings s) {
  final timeText = s.formatTime(expense.date);
  return '${s.categoryLabel(expense.category)} · $timeText';
}

Object? _firstError(
  AsyncValue<dynamic> a,
  AsyncValue<dynamic> b,
  AsyncValue<dynamic> c,
) {
  if (!a.isLoading && a.hasError) return a.error;
  if (!b.isLoading && b.hasError) return b.error;
  if (!c.isLoading && c.hasError) return c.error;
  return null;
}

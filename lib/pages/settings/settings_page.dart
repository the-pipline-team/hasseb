import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/validators/expense_validator.dart';
import '../../models/app_settings.dart';
import '../../models/expense.dart';
import '../../providers/currency_provider.dart';
import '../../providers/expenses_provider.dart';
import '../../providers/history_filter_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/storage_provider.dart';
import '../../router.dart';
import '../../services/currency_service.dart';
import '../../theme/theme.dart';
import '../../widgets/atmospheric_background.dart';
import '../../widgets/floating_nav_bar.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/state_widgets.dart';

final DateFormat _rateTimestampFormat = DateFormat('MMM d, HH:mm', 'en_US');

/// Settings screen for monthly budget, allowance day, app theme, live Dio
/// exchange-rate status, and full local data reset.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const String _displayCurrencyCode = 'USD';

  final GlobalKey<FormState> _budgetFormKey = GlobalKey<FormState>();
  final TextEditingController _budgetController = TextEditingController();
  final FocusNode _budgetFocusNode = FocusNode();

  double? _lastSyncedBudget;
  bool _isSyncingBudget = false;
  bool _isSavingBudget = false;
  bool _isSavingAllowanceDay = false;
  bool _isSavingTheme = false;
  bool _isRefreshingRates = false;
  bool _isClearing = false;

  @override
  void initState() {
    super.initState();
    final initialBudget = ref.read(settingsProvider).value?.monthlyBudget;
    if (initialBudget != null) {
      _syncBudgetController(initialBudget);
    }
    _budgetController.addListener(_handleBudgetTextChanged);
  }

  @override
  void dispose() {
    _budgetController.removeListener(_handleBudgetTextChanged);
    _budgetController.dispose();
    _budgetFocusNode.dispose();
    super.dispose();
  }

  void _handleBudgetTextChanged() {
    if (_isSyncingBudget || !mounted) return;
    setState(() {});
  }

  void _syncBudgetController(double budget) {
    final formatted = _formatEditableBudget(budget);
    _lastSyncedBudget = budget;
    if (_budgetController.text == formatted) return;
    _isSyncingBudget = true;
    try {
      _budgetController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    } finally {
      _isSyncingBudget = false;
    }
  }

  bool _isBudgetDirty(double savedBudget) {
    final raw = _budgetController.text.trim();
    final savedFormatted = _formatEditableBudget(savedBudget);
    if (raw == savedFormatted) return false;
    final parsed = ExpenseValidator.parseAmount(raw);
    if (parsed != null && (parsed - savedBudget).abs() < 0.005) {
      return false;
    }
    return true;
  }

  Future<void> _saveBudget(double currentSavedBudget) async {
    if (_isSavingBudget || _isClearing) return;
    if (!(_budgetFormKey.currentState?.validate() ?? false)) return;

    final parsed = ExpenseValidator.parseAmount(_budgetController.text);
    if (parsed == null || parsed <= 0) return;

    FocusScope.of(context).unfocus();
    if ((parsed - currentSavedBudget).abs() < 0.005) {
      _syncBudgetController(currentSavedBudget);
      setState(() {});
      return;
    }

    setState(() => _isSavingBudget = true);
    try {
      await ref.read(settingsProvider.notifier).updateBudget(parsed);
      if (!mounted) return;
      _syncBudgetController(parsed);
      _showSnackBar('Monthly budget updated');
    } catch (error) {
      if (!mounted) return;
      _showSnackBar(_friendlyError(error, 'Could not update monthly budget.'));
    } finally {
      if (mounted) {
        setState(() => _isSavingBudget = false);
      }
    }
  }

  Future<void> _openAllowanceDayPicker(int currentDay) async {
    if (_isSavingAllowanceDay || _isClearing) return;
    FocusScope.of(context).unfocus();

    final picked = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _AllowanceDayPickerSheet(selectedDay: currentDay),
    );
    if (!mounted || picked == null || picked == currentDay) return;

    setState(() => _isSavingAllowanceDay = true);
    try {
      await ref.read(settingsProvider.notifier).updateAllowanceDay(picked);
      if (!mounted) return;
      _showSnackBar('Allowance day set to Day $picked');
    } catch (error) {
      if (!mounted) return;
      _showSnackBar(_friendlyError(error, 'Could not update allowance day.'));
    } finally {
      if (mounted) {
        setState(() => _isSavingAllowanceDay = false);
      }
    }
  }

  Future<void> _selectThemeMode(
    AppThemeMode mode,
    AppThemeMode currentMode,
  ) async {
    if (_isSavingTheme || _isClearing || mode == currentMode) return;
    setState(() => _isSavingTheme = true);
    try {
      await ref.read(settingsProvider.notifier).setThemeMode(mode);
    } catch (error) {
      if (!mounted) return;
      _showSnackBar(_friendlyError(error, 'Could not update theme.'));
    } finally {
      if (mounted) {
        setState(() => _isSavingTheme = false);
      }
    }
  }

  Future<void> _refreshRates() async {
    if (_isRefreshingRates || _isClearing) return;
    setState(() => _isRefreshingRates = true);
    try {
      await ref.read(currencyProvider(_displayCurrencyCode).notifier).refresh();
      if (!mounted) return;
      final refreshed = ref.read(currencyProvider(_displayCurrencyCode));
      if (!refreshed.isLoading && refreshed.hasError) {
        _showSnackBar(
          _friendlyError(refreshed.error!, 'Could not refresh exchange rates.'),
        );
      }
    } catch (error) {
      if (!mounted) return;
      _showSnackBar(_friendlyError(error, 'Could not refresh exchange rates.'));
    } finally {
      if (mounted) {
        setState(() => _isRefreshingRates = false);
      }
    }
  }

  Future<void> _confirmAndClearData() async {
    if (_isClearing || _isSavingBudget || _isSavingAllowanceDay) return;
    FocusScope.of(context).unfocus();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'Clear all data?',
            style: AppTypography.titleMd.copyWith(color: colors.onSurface),
          ),
          content: Text(
            'This permanently deletes all saved expenses, your monthly budget '
            'settings, and cached exchange rates. You will return to setup.',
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
              child: const Text('Clear data'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true || _isClearing) return;

    setState(() => _isClearing = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final snackMargin = _snackBarMargin(context);

    try {
      final storage = await container.read(storageProvider.future);

      // 1. Wipe all stored expense months and reload expensesProvider.
      final loadedMonths = await storage.loadExpenseMonths();
      if (loadedMonths.value.isNotEmpty) {
        await storage.saveMonths(<String, List<Expense>>{
          for (final key in loadedMonths.value.keys) key: const <Expense>[],
        });
      }
      await container.read(expensesProvider.notifier).load();

      // 2. Wipe currency cache (session memory + disk) and backups.
      try {
        await container.read(currencyServiceProvider).clearCache();
      } on AppException catch (error) {
        if (error.code == AppErrorCode.storageWrite) rethrow;
      }
      await storage.clearCurrencyCache();
      await storage.clearBackups();

      // 3. Reset filters and settings on disk; reloading settings triggers
      //    goRouterProvider's onboarding redirect guard automatically.
      container.invalidate(historyFilterProvider);
      await storage.saveSettings(AppSettings.initial());
      await container.read(settingsProvider.notifier).load();

      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.go(AppRoutes.onboarding);
      } else {
        setState(() => _isClearing = false);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isClearing = false);
      if (messenger.mounted) {
        _presentSnackBar(
          messenger,
          message: _friendlyError(error, 'Could not clear your data.'),
          margin: snackMargin,
        );
      }
    }
  }

  void _retrySettingsLoad() {
    ref.invalidate(settingsProvider);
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

  void _showSnackBar(String message) {
    _presentSnackBar(
      ScaffoldMessenger.of(context),
      message: message,
      margin: _snackBarMargin(context),
    );
  }

  void _presentSnackBar(
    ScaffoldMessengerState messenger, {
    required String message,
    required EdgeInsets margin,
  }) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: margin,
          content: Text(message),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppSettings>>(settingsProvider, (previous, next) {
      final budget = next.value?.monthlyBudget;
      if (budget == null) return;
      final prevBudget = previous?.value?.monthlyBudget;
      if (_lastSyncedBudget == null ||
          (prevBudget != budget && !_budgetFocusNode.hasFocus)) {
        _syncBudgetController(budget);
      }
    });

    final settingsAsync = ref.watch(settingsProvider);
    final isLoadingSettings =
        settingsAsync.isLoading &&
        (!settingsAsync.hasValue || settingsAsync.hasError);
    final settingsError = !settingsAsync.isLoading && settingsAsync.hasError
        ? settingsAsync.error
        : null;
    final settings = (!isLoadingSettings && settingsError == null)
        ? settingsAsync.value
        : null;

    final colors = context.colors;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 360
        ? AppSpacing.md
        : AppSpacing.pageMargin;
    final compactCardPadding = screenWidth < 360;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final navClearance =
        FloatingNavBar.reservedHeight + MediaQuery.paddingOf(context).bottom;
    final scrollBottomPadding = keyboardOpen
        ? AppSpacing.xl
        : navClearance + AppSpacing.xl;

    final AsyncValue<RateQuote>? usdQuoteAsync = settings != null
        ? ref.watch(currencyProvider(_displayCurrencyCode))
        : null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AtmosphericBackground(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: <Widget>[
              _buildBody(
                context: context,
                isLoadingSettings: isLoadingSettings,
                settingsError: settingsError,
                settings: settings,
                usdQuoteAsync: usdQuoteAsync,
                horizontalPadding: horizontalPadding,
                compactCardPadding: compactCardPadding,
                navClearance: navClearance,
                scrollBottomPadding: scrollBottomPadding,
              ),
              if (!keyboardOpen)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: navClearance + AppSpacing.md,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const <double>[0.0, 0.5, 1.0],
                          colors: <Color>[
                            colors.background.withValues(alpha: 0.0),
                            colors.background.withValues(alpha: 0.85),
                            colors.background,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required bool isLoadingSettings,
    required Object? settingsError,
    required AppSettings? settings,
    required AsyncValue<RateQuote>? usdQuoteAsync,
    required double horizontalPadding,
    required bool compactCardPadding,
    required double navClearance,
    required double scrollBottomPadding,
  }) {
    if (isLoadingSettings) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.sm,
            ),
            child: const _SettingsHeader(),
          ),
          Expanded(
            child: _ScrollableStateView(
              bottomClearance: navClearance,
              child: const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: LoadingView(message: 'Loading settings...'),
              ),
            ),
          ),
        ],
      );
    }

    if (settingsError != null || settings == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.sm,
            ),
            child: const _SettingsHeader(),
          ),
          Expanded(
            child: _ScrollableStateView(
              bottomClearance: navClearance,
              child: ErrorView(
                message: settingsError != null
                    ? _friendlyError(
                        settingsError,
                        'Could not load your settings.',
                      )
                    : 'Could not load your settings.',
                onRetry: _retrySettingsLoad,
              ),
            ),
          ),
        ],
      );
    }

    final isBudgetDirty = _isBudgetDirty(settings.monthlyBudget);

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        AppSpacing.md,
        horizontalPadding,
        scrollBottomPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _SettingsHeader(),
          const SizedBox(height: AppSpacing.lg),
          _BudgetAllowanceCard(
            formKey: _budgetFormKey,
            budgetController: _budgetController,
            budgetFocusNode: _budgetFocusNode,
            allowanceDay: settings.allowanceDay,
            compactPadding: compactCardPadding,
            isBudgetDirty: isBudgetDirty,
            isSavingBudget: _isSavingBudget,
            isSavingAllowanceDay: _isSavingAllowanceDay,
            isClearing: _isClearing,
            onSaveBudget: () => _saveBudget(settings.monthlyBudget),
            onOpenAllowanceDayPicker: () =>
                _openAllowanceDayPicker(settings.allowanceDay),
          ),
          const SizedBox(height: AppSpacing.md),
          _ThemeCard(
            selectedMode: settings.themeMode,
            compactPadding: compactCardPadding,
            enabled: !_isSavingTheme && !_isClearing,
            onSelectMode: (mode) => _selectThemeMode(mode, settings.themeMode),
          ),
          const SizedBox(height: AppSpacing.md),
          _CurrencyRatesCard(
            quoteAsync: usdQuoteAsync ?? const AsyncLoading<RateQuote>(),
            compactPadding: compactCardPadding,
            isRefreshing: _isRefreshingRates,
            isClearing: _isClearing,
            onRefresh: _refreshRates,
          ),
          const SizedBox(height: AppSpacing.xl),
          _ClearDataButton(
            isClearing: _isClearing,
            onPressed: (_isClearing || _isSavingBudget || _isSavingAllowanceDay)
                ? null
                : _confirmAndClearData,
          ),
        ],
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Preferences',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'Settings',
            maxLines: 1,
            softWrap: false,
            style: AppTypography.headlineLg.copyWith(color: colors.onSurface),
          ),
        ),
      ],
    );
  }
}

class _ScrollableStateView extends StatelessWidget {
  const _ScrollableStateView({
    required this.bottomClearance,
    required this.child,
  });

  final double bottomClearance;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomClearance),
              child: Center(child: child),
            ),
          ),
        );
      },
    );
  }
}

class _BudgetAllowanceCard extends StatelessWidget {
  const _BudgetAllowanceCard({
    required this.formKey,
    required this.budgetController,
    required this.budgetFocusNode,
    required this.allowanceDay,
    required this.compactPadding,
    required this.isBudgetDirty,
    required this.isSavingBudget,
    required this.isSavingAllowanceDay,
    required this.isClearing,
    required this.onSaveBudget,
    required this.onOpenAllowanceDayPicker,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController budgetController;
  final FocusNode budgetFocusNode;
  final int allowanceDay;
  final bool compactPadding;
  final bool isBudgetDirty;
  final bool isSavingBudget;
  final bool isSavingAllowanceDay;
  final bool isClearing;
  final VoidCallback onSaveBudget;
  final VoidCallback onOpenAllowanceDayPicker;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final budgetEditable = !isSavingBudget && !isClearing;
    final allowanceEditable = !isSavingAllowanceDay && !isClearing;

    final allowanceLabels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          'Allowance day',
          style: AppTypography.titleMd.copyWith(color: colors.onSurface),
        ),
        const SizedBox(height: 2),
        Text(
          'Cycle resets monthly',
          style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
        ),
      ],
    );

    final allowancePill = _AllowanceDayPill(
      allowanceDay: allowanceDay,
      enabled: allowanceEditable,
      isLoading: isSavingAllowanceDay,
      onTap: onOpenAllowanceDayPicker,
    );

    return GlassCard(
      padding: EdgeInsets.all(compactPadding ? AppSpacing.md : AppSpacing.lg),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Monthly budget (EGP)',
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: budgetController,
              focusNode: budgetFocusNode,
              enabled: budgetEditable,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: ExpenseValidator.monthlyBudget,
              onFieldSubmitted: (_) => onSaveBudget(),
              style: AppTypography.tabular(
                AppTypography.titleMd.copyWith(color: colors.onSurface),
              ),
              decoration: InputDecoration(
                hintText: '2500',
                prefixText: 'EGP ',
                prefixStyle: AppTypography.labelLg.copyWith(
                  color: colors.onSurfaceMuted,
                ),
                errorMaxLines: 2,
              ),
            ),
            if (isBudgetDirty || isSavingBudget) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: _CompactPrimaryPillButton(
                  label: isSavingBudget ? 'Saving...' : 'Save',
                  isLoading: isSavingBudget,
                  onPressed: budgetEditable ? onSaveBudget : null,
                ),
              ),
            ],
            Divider(color: colors.glassBorder, height: AppSpacing.xl),
            LayoutBuilder(
              builder: (context, constraints) {
                final stack = constraints.maxWidth < 265 && textScale > 1.5;
                if (stack) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      allowanceLabels,
                      const SizedBox(height: AppSpacing.sm),
                      allowancePill,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(child: allowanceLabels),
                    const SizedBox(width: AppSpacing.sm),
                    allowancePill,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactPrimaryPillButton extends StatelessWidget {
  const _CompactPrimaryPillButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
  });

  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final borderRadius = BorderRadius.circular(AppRadius.pill);

    final button = Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: label,
      onTap: enabled ? onPressed : null,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: colorScheme.primary,
            borderRadius: borderRadius,
          ),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: borderRadius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (isLoading) ...<Widget>[
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.onPrimary,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: AppTypography.labelLg.copyWith(
                          color: colorScheme.onPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Opacity(opacity: enabled ? 1 : 0.55, child: button);
  }
}

class _AllowanceDayPill extends StatelessWidget {
  const _AllowanceDayPill({
    required this.allowanceDay,
    required this.enabled,
    required this.isLoading,
    required this.onTap,
  });

  final int allowanceDay;
  final bool enabled;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(AppRadius.pill);

    final pill = Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: 'Allowance day, Day $allowanceDay',
      onTap: enabled ? onTap : null,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: AppGlass.nested(colors: colors, radius: AppRadius.pill),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: borderRadius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'Day $allowanceDay',
                        maxLines: 1,
                        softWrap: false,
                        style: AppTypography.tabular(AppTypography.labelLg)
                            .copyWith(color: colors.onSurface),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      if (isLoading)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.onSurfaceMuted,
                          ),
                        )
                      else
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: colors.onSurfaceMuted,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return enabled ? pill : Opacity(opacity: 0.55, child: pill);
  }
}

class _AllowanceDayPickerSheet extends StatelessWidget {
  const _AllowanceDayPickerSheet({required this.selectedDay});

  final int selectedDay;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final days = List<int>.generate(
      AppSettings.maxAllowanceDay,
      (index) => index + AppSettings.minAllowanceDay,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
        child: BackdropFilter(
          filter: AppGlass.backdropFilter(),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.94),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.lg),
              ),
              border: Border(top: BorderSide(color: colors.glassBorder)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pageMargin,
                  AppSpacing.md,
                  AppSpacing.pageMargin,
                  AppSpacing.xl,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.track,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Choose allowance day',
                      style: AppTypography.titleMd.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Pick any day from 1 to 28 so every month has a reset date.',
                      style: AppTypography.bodySm.copyWith(
                        color: colors.onSurfaceMuted,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    GridView.builder(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: days.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: AppSpacing.sm,
                            crossAxisSpacing: AppSpacing.sm,
                            mainAxisExtent: 48,
                          ),
                      itemBuilder: (context, index) {
                        final day = days[index];
                        return _SheetDayTile(
                          day: day,
                          selected: day == selectedDay,
                          primaryColor: colorScheme.primary,
                          onPrimaryColor: colorScheme.onPrimary,
                          onTap: () => Navigator.of(context).pop(day),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetDayTile extends StatelessWidget {
  const _SheetDayTile({
    required this.day,
    required this.selected,
    required this.primaryColor,
    required this.onPrimaryColor,
    required this.onTap,
  });

  final int day;
  final bool selected;
  final Color primaryColor;
  final Color onPrimaryColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(AppRadius.base);
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: 'Day $day',
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? primaryColor : colors.glass,
            border: selected ? null : Border.all(color: colors.glassBorder),
            borderRadius: borderRadius,
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$day',
                    maxLines: 1,
                    softWrap: false,
                    style: AppTypography.tabular(AppTypography.labelLg)
                        .copyWith(
                          color: selected ? onPrimaryColor : colors.onSurface,
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.selectedMode,
    required this.compactPadding,
    required this.enabled,
    required this.onSelectMode,
  });

  final AppThemeMode selectedMode;
  final bool compactPadding;
  final bool enabled;
  final ValueChanged<AppThemeMode> onSelectMode;

  static const List<(String, AppThemeMode)> _segments =
      <(String, AppThemeMode)>[
        ('Light', AppThemeMode.light),
        ('Dark', AppThemeMode.dark),
        ('System', AppThemeMode.system),
      ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;

    return GlassCard(
      padding: EdgeInsets.all(compactPadding ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Theme',
            style: AppTypography.titleMd.copyWith(color: colors.onSurface),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: AppGlass.nested(colors: colors, radius: AppRadius.pill),
            child: Row(
              children: <Widget>[
                for (final (label, mode) in _segments)
                  Expanded(
                    child: _ThemeSegment(
                      label: label,
                      selected: mode == selectedMode,
                      enabled: enabled,
                      activeBackground: colorScheme.primary,
                      activeForeground: colorScheme.onPrimary,
                      inactiveForeground: colors.onSurfaceMuted,
                      onTap: () => onSelectMode(mode),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeSegment extends StatelessWidget {
  const _ThemeSegment({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.activeBackground,
    required this.activeForeground,
    required this.inactiveForeground,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final Color activeBackground;
  final Color activeForeground;
  final Color inactiveForeground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      excludeSemantics: true,
      label: '$label theme',
      onTap: enabled ? onTap : null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: borderRadius,
          child: AnimatedContainer(
            duration: AppTheme.stateChange,
            curve: AppTheme.easeOut,
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? activeBackground : Colors.transparent,
              borderRadius: borderRadius,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: AppTypography.labelLg.copyWith(
                  color: selected ? activeForeground : inactiveForeground,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CurrencyRatesCard extends StatelessWidget {
  const _CurrencyRatesCard({
    required this.quoteAsync,
    required this.compactPadding,
    required this.isRefreshing,
    required this.isClearing,
    required this.onRefresh,
  });

  final AsyncValue<RateQuote> quoteAsync;
  final bool compactPadding;
  final bool isRefreshing;
  final bool isClearing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;

    final isBusy = isRefreshing || quoteAsync.isLoading;
    final hasError = !quoteAsync.isLoading && quoteAsync.hasError;
    final quote = !hasError ? quoteAsync.value : null;

    final Widget badge;
    if (isBusy) {
      badge = _RateStatusBadge(
        label: 'Updating',
        background: colors.glassTint,
        borderColor: colors.glassBorder,
        foreground: colors.onSurface,
        leading: SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colorScheme.primary,
          ),
        ),
      );
    } else if (hasError) {
      badge = _RateStatusBadge(
        label: 'Unavailable',
        background: colors.danger.withValues(alpha: 0.14),
        borderColor: colors.danger.withValues(alpha: 0.35),
        foreground: colors.coralText,
        dotColor: colors.danger,
      );
    } else if (quote != null && !quote.isCached) {
      badge = _RateStatusBadge(
        label: 'Live',
        background: colors.success.withValues(alpha: 0.16),
        foreground: colors.mintText,
        dotColor: colors.success,
      );
    } else if (quote != null) {
      badge = _RateStatusBadge(
        label: 'Cached',
        background: colors.glassTint,
        borderColor: colors.glassBorder,
        foreground: colors.onSurface,
        dotColor: colors.onSurfaceMuted,
      );
    } else {
      badge = _RateStatusBadge(
        label: 'Unavailable',
        background: colors.danger.withValues(alpha: 0.14),
        borderColor: colors.danger.withValues(alpha: 0.35),
        foreground: colors.coralText,
        dotColor: colors.danger,
      );
    }

    final actionLabel = isBusy
        ? 'Refreshing...'
        : (hasError ? 'Retry' : 'Refresh rates');

    return GlassCard(
      padding: EdgeInsets.all(compactPadding ? AppSpacing.md : AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                Text(
                  'Currency rates',
                  style: AppTypography.titleMd.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                badge,
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (quote != null) ...<Widget>[
            Text(
              '1 USD = EGP ${_formatRate(quote.rate.rate)}',
              style: AppTypography.tabular(AppTypography.titleMd)
                  .copyWith(color: colors.onSurface),
            ),
            if (quote.isAheadOfClock) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Your phone clock appears behind this rate timestamp.',
                style: AppTypography.labelSm.copyWith(color: colors.coralText),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Updated ${_formatRateTimestamp(quote.rate.timestamp)} · '
              '${CurrencyService.attributionText}',
              style: AppTypography.labelSm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          ] else if (hasError) ...<Widget>[
            Text(
              _friendlyError(
                quoteAsync.error!,
                'Live rates unavailable offline.',
              ),
              style: AppTypography.bodySm.copyWith(color: colors.coralText),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'EGP tracking works offline. Retry when connected.',
              style: AppTypography.labelSm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          ] else ...<Widget>[
            Text(
              'Fetching latest USD exchange rate...',
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _RateActionButton(
            label: actionLabel,
            isBusy: isBusy,
            onPressed: (isBusy || isClearing) ? null : onRefresh,
          ),
        ],
      ),
    );
  }
}

class _RateStatusBadge extends StatelessWidget {
  const _RateStatusBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.dotColor,
    this.borderColor,
    this.leading,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color? dotColor;
  final Color? borderColor;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        border: borderColor == null ? null : Border.all(color: borderColor!),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: 6),
            ] else if (dotColor != null) ...<Widget>[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: AppTypography.labelSm.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RateActionButton extends StatelessWidget {
  const _RateActionButton({
    required this.label,
    required this.isBusy,
    required this.onPressed,
  });

  final String label;
  final bool isBusy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onPressed != null;
    final borderRadius = BorderRadius.circular(AppRadius.pill);

    final button = Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: label,
      onTap: enabled ? onPressed : null,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: AppGlass.nested(colors: colors, radius: AppRadius.pill),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: borderRadius,
            child: Container(
              constraints: const BoxConstraints(minHeight: 42),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (isBusy)
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.onGlass,
                        ),
                      )
                    else
                      Icon(
                        Icons.refresh_rounded,
                        size: 18,
                        color: colors.onGlass,
                      ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: AppTypography.labelLg.copyWith(
                        color: colors.onGlass,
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

    return Opacity(opacity: enabled ? 1 : 0.55, child: button);
  }
}

class _ClearDataButton extends StatelessWidget {
  const _ClearDataButton({required this.isClearing, required this.onPressed});

  final bool isClearing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onPressed != null;
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    final label = isClearing ? 'Clearing data...' : 'Clear data';

    final button = Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: label,
      onTap: enabled ? onPressed : null,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: colors.danger.withValues(alpha: 0.10),
            borderRadius: borderRadius,
            border: Border.all(color: colors.danger),
          ),
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: borderRadius,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (isClearing)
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
                        Icons.delete_forever_outlined,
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

String _formatEditableBudget(double amount) {
  if (!amount.isFinite || amount <= 0) return '';
  final rounded = (amount * 100).roundToDouble() / 100;
  if (rounded == rounded.truncateToDouble()) {
    return rounded.toInt().toString();
  }
  return rounded
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String _formatRate(double rate) {
  if (!rate.isFinite || rate <= 0) return '—';
  return rate.toStringAsFixed(2);
}

String _formatRateTimestamp(DateTime timestamp) =>
    _rateTimestampFormat.format(timestamp.toLocal());

String _friendlyError(Object error, String fallback) {
  if (error is AppException) return error.userMessage;
  return fallback;
}

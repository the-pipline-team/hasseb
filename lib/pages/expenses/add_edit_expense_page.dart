import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/formatters/egp_formatter.dart';
import '../../core/utils/date_cycle_utils.dart';
import '../../core/validators/expense_validator.dart';
import '../../enums/category.dart';
import '../../enums/wallet.dart';
import '../../models/expense.dart';
import '../../providers/currency_provider.dart';
import '../../providers/expenses_provider.dart';
import '../../providers/today_provider.dart';
import '../../router.dart';
import '../../services/currency_service.dart';
import '../../theme/theme.dart';
import '../../widgets/atmospheric_background.dart';
import '../../widgets/category_grid_picker.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pill_button.dart';
import '../../widgets/state_widgets.dart';

final DateFormat _dateChipFormat = DateFormat('EEE, MMM d', 'en_US');
final DateFormat _rateTimestampFormat = DateFormat('MMM d, HH:mm', 'en_US');

int _expenseIdSequence = 0;

/// Full-screen Add / Edit Expense form wired to P1/P2/P3 providers.
///
/// Pass [expenseId] to edit an existing expense, or omit it to create a new
/// one. Preserves historical currency snapshots on metadata-only edits and
/// fetches fresh save quotes via [currencyProvider] for foreign-currency saves.
class AddEditExpensePage extends ConsumerStatefulWidget {
  const AddEditExpensePage({super.key, this.expenseId});

  final String? expenseId;

  @override
  ConsumerState<AddEditExpensePage> createState() => _AddEditExpensePageState();
}

class _AddEditExpensePageState extends ConsumerState<AddEditExpensePage> {
  static const List<String> _allCurrencies = <String>[
    Expense.egpCode,
    ...CurrencyService.supportedCodes,
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final FocusNode _amountFocusNode = FocusNode();
  final FocusNode _titleFocusNode = FocusNode();
  final FocusNode _noteFocusNode = FocusNode();

  late DateTime _selectedDate;
  String _currencyCode = Expense.egpCode;
  ExpenseCategory _category = ExpenseCategory.food;
  Wallet _wallet = Wallet.defaultWallet;
  bool _walletManuallyPicked = false;

  Expense? _originalExpense;
  bool _initializedEdit = false;
  bool _useSavedHistoricalRate = false;
  bool _isSaving = false;

  bool get _isEditMode =>
      widget.expenseId != null && widget.expenseId!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _selectedDate = dateOnly(ref.read(todayProvider));
    _amountController.addListener(_handleAmountChanged);
  }

  @override
  void dispose() {
    _amountController.removeListener(_handleAmountChanged);
    _amountController.dispose();
    _titleController.dispose();
    _noteController.dispose();
    _amountFocusNode.dispose();
    _titleFocusNode.dispose();
    _noteFocusNode.dispose();
    super.dispose();
  }

  void _handleAmountChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _initializeFromExpense(Expense expense) {
    _originalExpense = expense;
    _amountController.text = _formatEditableAmount(expense.amount);
    _titleController.text = expense.title;
    _noteController.text = expense.note ?? '';
    _currencyCode = expense.currencyCode;
    _category = expense.category;
    _wallet = expense.wallet;
    _walletManuallyPicked = true;
    _selectedDate = dateOnly(expense.date);
    _useSavedHistoricalRate = !expense.isEgp;
    _initializedEdit = true;
  }

  bool get _isAmountModifiedFromOriginal {
    final orig = _originalExpense;
    if (orig == null) return false;
    final parsed = ExpenseValidator.parseAmount(_amountController.text);
    if (parsed == null) return true;
    return (parsed - orig.amount).abs() > 0.0001;
  }

  bool get _showingSavedHistoricalRate {
    final orig = _originalExpense;
    if (!_isEditMode || orig == null || orig.isEgp) return false;
    if (_currencyCode != orig.currencyCode) return false;
    if (!_useSavedHistoricalRate) return false;
    return !_isAmountModifiedFromOriginal;
  }

  void _safeBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  Future<void> _openCurrencyPicker() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _CurrencyPickerSheet(
        currencies: _allCurrencies,
        selectedCode: _currencyCode,
      ),
    );
    if (!mounted || picked == null || picked == _currencyCode) return;

    setState(() {
      _currencyCode = picked;
      final orig = _originalExpense;
      if (_isEditMode &&
          orig != null &&
          !orig.isEgp &&
          picked == orig.currencyCode) {
        _useSavedHistoricalRate = true;
      } else {
        _useSavedHistoricalRate = false;
      }
      if (!_isEditMode && !_walletManuallyPicked) {
        _wallet = picked == Expense.egpCode ? Wallet.cash : Wallet.card;
      }
    });
  }

  void _selectCategory(String id) {
    if (_isSaving) return;
    final matched = ExpenseCategory.tryParse(id);
    if (matched == null || matched == _category) return;
    setState(() => _category = matched);
  }

  void _selectWallet(Wallet wallet) {
    if (_isSaving) return;
    setState(() {
      _wallet = wallet;
      _walletManuallyPicked = true;
    });
  }

  void _selectDate(DateTime date) {
    if (_isSaving) return;
    setState(() => _selectedDate = dateOnly(date));
  }

  Future<void> _openDatePicker(DateTime today) async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    final earliestYear = _selectedDate.year < 2020 ? _selectedDate.year : 2020;
    final latestYear = _selectedDate.year > today.year
        ? _selectedDate.year + 1
        : today.year + 1;
    final firstDate = DateTime(earliestYear, 1, 1);
    final lastDate = DateTime(latestYear, 12, 31);
    final initialDate = _selectedDate.isBefore(firstDate)
        ? firstDate
        : (_selectedDate.isAfter(lastDate) ? lastDate : _selectedDate);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (!mounted || picked == null) return;
    _selectDate(picked);
  }

  void _enableLiveRateForEdit() {
    if (_isSaving) return;
    setState(() => _useSavedHistoricalRate = false);
  }

  Future<void> _retryCurrencyRate(String currencyCode) async {
    if (_isSaving) return;
    await ref.read(currencyProvider(currencyCode).notifier).retry();
  }

  Future<bool> _confirmAheadOfClockRate(RateQuote quote) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'Check device clock',
            style: AppTypography.titleMd.copyWith(color: colors.onSurface),
          ),
          content: Text(
            'The live ${quote.rate.currencyCode} rate is timestamped '
            '${_formatRateTimestamp(quote.rate.timestamp)}, which is ahead of '
            'your device clock. Save using 1 ${quote.rate.currencyCode} = '
            '${_formatRate(quote.rate.rate)} EGP anyway?',
            style: AppTypography.bodyMd.copyWith(color: colors.onSurfaceMuted),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Use rate'),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  DateTime _buildPurchaseDate(DateTime now) {
    if (_isEditMode && _originalExpense != null) {
      final origLocal = _originalExpense!.date.toLocal();
      if (isSameDay(_selectedDate, origLocal)) {
        return _originalExpense!.date;
      }
      return DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        origLocal.hour,
        origLocal.minute,
        origLocal.second,
        origLocal.millisecond,
        origLocal.microsecond,
      );
    }

    final localNow = now.toLocal();
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      localNow.hour,
      localNow.minute,
      localNow.second,
      localNow.millisecond,
      localNow.microsecond,
    );
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final parsedAmount = ExpenseValidator.parseAmount(_amountController.text);
    if (parsedAmount == null || parsedAmount <= 0) return;

    final selectedCurrency = _currencyCode;
    final trimmedTitle = _titleController.text.trim();
    final rawNote = _noteController.text.trim();
    final trimmedNote = rawNote.isEmpty ? null : rawNote;
    final selectedCategory = _category;
    final selectedWallet = _wallet;

    setState(() => _isSaving = true);
    try {
      final now = ref.read(clockProvider)();
      final purchaseDate = _buildPurchaseDate(now);

      if (!_isEditMode) {
        final Expense expense;
        if (selectedCurrency == Expense.egpCode) {
          expense = Expense.egp(
            id: _nextExpenseId(now),
            title: trimmedTitle,
            amount: parsedAmount,
            category: selectedCategory,
            wallet: selectedWallet,
            date: purchaseDate,
            savedAt: now,
            note: trimmedNote,
          );
        } else {
          final quote = await ref
              .read(currencyProvider(selectedCurrency).notifier)
              .quoteForSave();
          if (!mounted) return;
          if (_currencyCode != selectedCurrency) return;
          if (quote.isAheadOfClock) {
            final confirmed = await _confirmAheadOfClockRate(quote);
            if (!mounted || !confirmed) return;
          }
          expense = Expense.foreign(
            id: _nextExpenseId(now),
            title: trimmedTitle,
            amount: parsedAmount,
            rate: quote.rate,
            category: selectedCategory,
            wallet: selectedWallet,
            date: purchaseDate,
            note: trimmedNote,
          );
        }

        await ref.read(expensesProvider.notifier).add(expense);
        if (!mounted) return;
        _showSnackBar(
          'Saved "${expense.title}" (${EgpFormatter.egp(expense.amountInEgp)})',
        );
        _safeBack();
        return;
      }

      // Edit mode.
      final orig = _originalExpense;
      if (orig == null) return;

      final currencyChanged = selectedCurrency != orig.currencyCode;
      final amountChanged = (parsedAmount - orig.amount).abs() > 0.0001;
      final rateRefreshed = !orig.isEgp && !_useSavedHistoricalRate;
      final needsNewSnapshot =
          currencyChanged || amountChanged || rateRefreshed;

      final Expense updated;
      if (!needsNewSnapshot) {
        updated = orig.copyWith(
          title: trimmedTitle,
          category: selectedCategory,
          wallet: selectedWallet,
          date: purchaseDate,
          note: trimmedNote,
          clearNote: trimmedNote == null,
        );
      } else if (selectedCurrency == Expense.egpCode) {
        updated = orig
            .withNewSnapshot(amount: parsedAmount, savedAt: now)
            .copyWith(
              title: trimmedTitle,
              category: selectedCategory,
              wallet: selectedWallet,
              date: purchaseDate,
              note: trimmedNote,
              clearNote: trimmedNote == null,
            );
      } else {
        final quote = await ref
            .read(currencyProvider(selectedCurrency).notifier)
            .quoteForSave();
        if (!mounted) return;
        if (_currencyCode != selectedCurrency) return;
        if (quote.isAheadOfClock) {
          final confirmed = await _confirmAheadOfClockRate(quote);
          if (!mounted || !confirmed) return;
        }
        updated = orig
            .withNewSnapshot(amount: parsedAmount, rate: quote.rate)
            .copyWith(
              title: trimmedTitle,
              category: selectedCategory,
              wallet: selectedWallet,
              date: purchaseDate,
              note: trimmedNote,
              clearNote: trimmedNote == null,
            );
      }

      await ref.read(expensesProvider.notifier).edit(updated);
      if (!mounted) return;
      _showSnackBar('Updated "${updated.title}"');
      _safeBack();
    } catch (error) {
      if (!mounted) return;
      _showSnackBar(
        _friendlyError(error, 'Could not save expense. Please try again.'),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 360
        ? AppSpacing.md
        : AppSpacing.pageMargin;

    if (_isEditMode && !_initializedEdit) {
      final expensesAsync = ref.watch(expensesProvider);
      if (expensesAsync.isLoading && !expensesAsync.hasValue) {
        return _buildScaffoldShell(
          horizontalPadding: horizontalPadding,
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: LoadingView(message: 'Loading expense...'),
            ),
          ),
        );
      }
      if (!expensesAsync.isLoading && expensesAsync.hasError) {
        return _buildScaffoldShell(
          horizontalPadding: horizontalPadding,
          body: SingleChildScrollView(
            child: ErrorView(
              message: _friendlyError(
                expensesAsync.error!,
                'Could not load expense.',
              ),
              onRetry: () => ref.invalidate(expensesProvider),
            ),
          ),
        );
      }
      final existing = _findExpense(
        expensesAsync.value ?? const <Expense>[],
        widget.expenseId!,
      );
      if (existing == null) {
        return _buildScaffoldShell(
          horizontalPadding: horizontalPadding,
          body: SingleChildScrollView(
            child: EmptyView(
              icon: Icons.receipt_long_outlined,
              title: 'Expense not found',
              subtitle: 'It may have been deleted.',
              actionLabel: 'Go back',
              onAction: _safeBack,
            ),
          ),
        );
      }
      _initializeFromExpense(existing);
    }

    final shouldWatchCurrency =
        _currencyCode != Expense.egpCode && !_showingSavedHistoricalRate;
    final quoteAsync = shouldWatchCurrency
        ? ref.watch(currencyProvider(_currencyCode))
        : null;
    final parsedAmount = ExpenseValidator.parseAmount(_amountController.text);
    final validPreviewAmount = parsedAmount != null && parsedAmount > 0
        ? parsedAmount
        : null;

    final categoryItems = <CategoryPickerItem>[
      for (final category in ExpenseCategory.values)
        CategoryPickerItem(
          id: category.jsonValue,
          label: category.label,
          icon: _categoryIcon(category),
        ),
    ];

    return _buildScaffoldShell(
      horizontalPadding: horizontalPadding,
      body: Column(
        children: <Widget>[
          Expanded(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  AppSpacing.sm,
                  horizontalPadding,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _AmountCurrencyCard(
                      amountController: _amountController,
                      amountFocusNode: _amountFocusNode,
                      currencyCode: _currencyCode,
                      parsedAmount: validPreviewAmount,
                      enabled: !_isSaving,
                      showingSavedSnapshot: _showingSavedHistoricalRate,
                      savedExpense: _originalExpense,
                      quoteAsync: quoteAsync,
                      onOpenCurrencyPicker: _openCurrencyPicker,
                      onRefreshSavedRate: _enableLiveRateForEdit,
                      onRetryRate: () => _retryCurrencyRate(_currencyCode),
                      onAmountSubmitted: () => _titleFocusNode.requestFocus(),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionLabel(label: 'Title'),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      controller: _titleController,
                      focusNode: _titleFocusNode,
                      enabled: !_isSaving,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      validator: ExpenseValidator.title,
                      onFieldSubmitted: (_) => _noteFocusNode.requestFocus(),
                      style: AppTypography.bodyMd.copyWith(
                        color: context.colors.onSurface,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Koshary, Metro ticket, Spotify...',
                        errorMaxLines: 2,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionLabel(label: 'Category'),
                    const SizedBox(height: AppSpacing.sm),
                    CategoryGridPicker(
                      items: categoryItems,
                      selectedId: _category.jsonValue,
                      onSelected: _selectCategory,
                      enabled: !_isSaving,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionLabel(label: 'Wallet'),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: <Widget>[
                        for (final wallet in Wallet.values)
                          _SelectablePillChip(
                            label: wallet.label,
                            icon: _walletIcon(wallet),
                            selected: wallet == _wallet,
                            enabled: !_isSaving,
                            onTap: () => _selectWallet(wallet),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionLabel(label: 'Date'),
                    const SizedBox(height: AppSpacing.sm),
                    _DateSelectorRow(
                      today: today,
                      selectedDate: _selectedDate,
                      enabled: !_isSaving,
                      onSelectDate: _selectDate,
                      onPickDate: () => _openDatePicker(today),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _SectionLabel(label: 'Optional note'),
                    const SizedBox(height: AppSpacing.sm),
                    _NoteTextField(
                      controller: _noteController,
                      focusNode: _noteFocusNode,
                      enabled: !_isSaving,
                    ),
                  ],
                ),
              ),
            ),
          ),
          _BottomSaveBar(
            horizontalPadding: horizontalPadding,
            isEditMode: _isEditMode,
            isSaving: _isSaving,
            onPressed: _isSaving ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _buildScaffoldShell({
    required double horizontalPadding,
    required Widget body,
  }) {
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
                child: _HeaderBar(
                  title: _isEditMode ? 'Edit expense' : 'Add expense',
                  onClose: _safeBack,
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({required this.title, required this.onClose});

  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: <Widget>[
        Tooltip(
          message: 'Close',
          child: Semantics(
            button: true,
            label: 'Close',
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
                  onTap: onClose,
                  customBorder: const CircleBorder(),
                  child: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: colors.onGlass,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.headlineMd.copyWith(color: colors.onSurface),
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: AppTypography.labelLg.copyWith(color: context.colors.onSurface),
    );
  }
}

class _AmountCurrencyCard extends StatelessWidget {
  const _AmountCurrencyCard({
    required this.amountController,
    required this.amountFocusNode,
    required this.currencyCode,
    required this.parsedAmount,
    required this.enabled,
    required this.showingSavedSnapshot,
    required this.savedExpense,
    required this.quoteAsync,
    required this.onOpenCurrencyPicker,
    required this.onRefreshSavedRate,
    required this.onRetryRate,
    required this.onAmountSubmitted,
  });

  final TextEditingController amountController;
  final FocusNode amountFocusNode;
  final String currencyCode;
  final double? parsedAmount;
  final bool enabled;
  final bool showingSavedSnapshot;
  final Expense? savedExpense;
  final AsyncValue<RateQuote>? quoteAsync;
  final VoidCallback onOpenCurrencyPicker;
  final VoidCallback onRefreshSavedRate;
  final VoidCallback onRetryRate;
  final VoidCallback onAmountSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Amount',
                  style: AppTypography.bodySm.copyWith(
                    color: colors.onSurfaceMuted,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _CurrencySelectorPill(
                currencyCode: currencyCode,
                enabled: enabled,
                onTap: onOpenCurrencyPicker,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          TextFormField(
            controller: amountController,
            focusNode: amountFocusNode,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
            validator: ExpenseValidator.amount,
            onFieldSubmitted: (_) => onAmountSubmitted(),
            style: AppTypography.tabular(
              AppTypography.displayLgMobile.copyWith(color: colors.onSurface),
            ),
            decoration: InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.xs,
              ),
              hintText: '0.00',
              hintStyle: AppTypography.tabular(
                AppTypography.displayLgMobile.copyWith(
                  color: colors.onSurfaceMuted.withValues(alpha: 0.45),
                ),
              ),
              errorStyle: AppTypography.labelSm.copyWith(
                color: colors.coralText,
              ),
              errorMaxLines: 2,
            ),
          ),
          Divider(color: colors.glassBorder, height: AppSpacing.xl),
          _CurrencyConversionStrip(
            currencyCode: currencyCode,
            parsedAmount: parsedAmount,
            showingSavedSnapshot: showingSavedSnapshot,
            savedExpense: savedExpense,
            quoteAsync: quoteAsync,
            enabled: enabled,
            onRefreshSavedRate: onRefreshSavedRate,
            onRetryRate: onRetryRate,
          ),
        ],
      ),
    );
  }
}

class _CurrencySelectorPill extends StatelessWidget {
  const _CurrencySelectorPill({
    required this.currencyCode,
    required this.enabled,
    required this.onTap,
  });

  final String currencyCode;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Select currency, $currencyCode',
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: AppGlass.nested(colors: colors, radius: AppRadius.pill),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: borderRadius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      currencyCode,
                      style: AppTypography.labelLg.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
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
    );
  }
}

class _CurrencyConversionStrip extends StatelessWidget {
  const _CurrencyConversionStrip({
    required this.currencyCode,
    required this.parsedAmount,
    required this.showingSavedSnapshot,
    required this.savedExpense,
    required this.quoteAsync,
    required this.enabled,
    required this.onRefreshSavedRate,
    required this.onRetryRate,
  });

  final String currencyCode;
  final double? parsedAmount;
  final bool showingSavedSnapshot;
  final Expense? savedExpense;
  final AsyncValue<RateQuote>? quoteAsync;
  final bool enabled;
  final VoidCallback onRefreshSavedRate;
  final VoidCallback onRetryRate;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;

    // 1. Default EGP view.
    if (currencyCode == Expense.egpCode) {
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: <Widget>[
          Text(
            'Default currency',
            style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
          ),
          _StatusBadge(
            label: Expense.egpCode,
            background: colors.success.withValues(alpha: 0.16),
            foreground: colors.mintText,
          ),
        ],
      );
    }

    // 2. Edit mode saved historical snapshot (unchanged foreign amount & code).
    if (showingSavedSnapshot && savedExpense != null) {
      final orig = savedExpense!;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _StatusBadge(
                label: 'Saved rate',
                dotColor: colors.onSurfaceMuted,
                background: colors.glassTint,
                foreground: colors.onSurface,
              ),
              Text(
                '1 $currencyCode = ${_formatRate(orig.exchangeRate)} EGP',
                style: AppTypography.tabular(
                  AppTypography.bodySm.copyWith(color: colors.onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  EgpFormatter.egp(orig.amountInEgp),
                  style: AppTypography.tabular(
                    AppTypography.titleMd.copyWith(color: colors.onSurface),
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: enabled ? onRefreshSavedRate : null,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  minimumSize: const Size(48, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Quoted ${_formatRateTimestamp(orig.exchangeRateTimestamp)}',
            style: AppTypography.labelSm.copyWith(color: colors.onSurfaceMuted),
          ),
        ],
      );
    }

    final asyncState = quoteAsync;
    if (asyncState == null || (asyncState.isLoading && !asyncState.hasValue)) {
      return Row(
        children: <Widget>[
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Fetching live $currencyCode rate...',
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          ),
        ],
      );
    }

    if (!asyncState.isLoading && asyncState.hasError) {
      final errorMessage = _friendlyError(
        asyncState.error!,
        "Couldn't load $currencyCode rate.",
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Icon(Icons.cloud_off_rounded, size: 16, color: colors.coralText),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  errorMessage,
                  style: AppTypography.bodySm.copyWith(color: colors.coralText),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              TextButton(
                onPressed: enabled ? onRetryRate : null,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  minimumSize: const Size(48, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Retry',
                  style: AppTypography.labelLg.copyWith(
                    color: colors.coralText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Retry when online or switch to EGP to save offline.',
            style: AppTypography.labelSm.copyWith(color: colors.onSurfaceMuted),
          ),
        ],
      );
    }

    final quote = asyncState.requireValue;
    final convertedEgp = parsedAmount != null
        ? quote.rate.toEgp(parsedAmount!)
        : null;
    final isLive = !quote.isCached;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  _StatusBadge(
                    label: isLive ? 'Live' : 'Cached',
                    dotColor: isLive ? colors.success : colors.onSurfaceMuted,
                    background: isLive
                        ? colors.success.withValues(alpha: 0.16)
                        : colors.glassTint,
                    borderColor: isLive ? null : colors.glassBorder,
                    foreground: isLive ? colors.mintText : colors.onSurface,
                  ),
                  Text(
                    '1 $currencyCode = ${_formatRate(quote.rate.rate)} EGP',
                    style: AppTypography.tabular(
                      AppTypography.bodySm.copyWith(color: colors.onSurface),
                    ),
                  ),
                ],
              ),
            ),
            if (asyncState.isLoading)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colorScheme.primary,
                  ),
                ),
              )
            else
              IconButton(
                onPressed: enabled ? onRetryRate : null,
                tooltip: 'Refresh rate',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 18,
                  color: colors.onSurfaceMuted,
                ),
              ),
          ],
        ),
        if (convertedEgp != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            '≈ ${EgpFormatter.egp(convertedEgp)}',
            style: AppTypography.tabular(
              AppTypography.titleMd.copyWith(color: colors.onSurface),
            ),
          ),
        ],
        if (quote.isAheadOfClock) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Your phone clock appears behind this rate timestamp.',
            style: AppTypography.labelSm.copyWith(color: colors.coralText),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Rate ${_formatRateTimestamp(quote.rate.timestamp)} · '
          '${CurrencyService.attributionText}',
          style: AppTypography.labelSm.copyWith(color: colors.onSurfaceMuted),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.dotColor,
    this.borderColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color? dotColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        border: borderColor == null ? null : Border.all(color: borderColor!),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dotColor != null) ...<Widget>[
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
            style: AppTypography.labelSm.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectablePillChip extends StatelessWidget {
  const _SelectablePillChip({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.icon,
    this.semanticsLabel,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final IconData? icon;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    final foreground = selected ? colorScheme.onPrimary : colors.onSurface;
    final decoration = selected
        ? BoxDecoration(
            color: colorScheme.primary,
            borderRadius: borderRadius,
            border: Border.all(color: colorScheme.primary),
          )
        : BoxDecoration(
            color: colors.glass,
            borderRadius: borderRadius,
            border: Border.all(color: colors.glassBorder),
          );

    final chip = Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: semanticsLabel ?? label,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: decoration,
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
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (icon != null) ...<Widget>[
                      Icon(icon, size: 17, color: foreground),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelLg.copyWith(
                          color: foreground,
                        ),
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

    return enabled ? chip : Opacity(opacity: 0.55, child: chip);
  }
}

class _DateSelectorRow extends StatelessWidget {
  const _DateSelectorRow({
    required this.today,
    required this.selectedDate,
    required this.enabled,
    required this.onSelectDate,
    required this.onPickDate,
  });

  final DateTime today;
  final DateTime selectedDate;
  final bool enabled;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final isTodaySelected = isSameDay(selectedDate, today);
    final isYesterdaySelected = isSameDay(selectedDate, yesterday);
    final isCustomDateSelected = !isTodaySelected && !isYesterdaySelected;
    final formattedDate = _dateChipFormat.format(selectedDate);

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        _SelectablePillChip(
          label: 'Today',
          selected: isTodaySelected,
          enabled: enabled,
          onTap: () => onSelectDate(today),
        ),
        _SelectablePillChip(
          label: 'Yesterday',
          selected: isYesterdaySelected,
          enabled: enabled,
          onTap: () => onSelectDate(yesterday),
        ),
        _SelectablePillChip(
          label: formattedDate,
          icon: Icons.calendar_today_outlined,
          selected: isCustomDateSelected,
          enabled: enabled,
          semanticsLabel: 'Pick date, $formattedDate',
          onTap: onPickDate,
        ),
      ],
    );
  }
}

class _NoteTextField extends StatelessWidget {
  const _NoteTextField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(AppRadius.md);
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      minLines: 2,
      maxLines: 4,
      textCapitalization: TextCapitalization.sentences,
      validator: ExpenseValidator.note,
      style: AppTypography.bodyMd.copyWith(color: colors.onSurface),
      decoration: InputDecoration(
        hintText: 'Add a note, receipt reference, or split info...',
        errorMaxLines: 2,
        border: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: colors.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: colors.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: colors.onSurface, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: colors.coralText),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: BorderSide(color: colors.coralText, width: 2),
        ),
      ),
    );
  }
}

class _BottomSaveBar extends StatelessWidget {
  const _BottomSaveBar({
    required this.horizontalPadding,
    required this.isEditMode,
    required this.isSaving,
    required this.onPressed,
  });

  final double horizontalPadding;
  final bool isEditMode;
  final bool isSaving;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final label = isSaving
        ? 'Saving...'
        : (isEditMode ? 'Save changes' : 'Save expense');

    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        AppSpacing.sm,
        horizontalPadding,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.glassBorder)),
      ),
      child: PillButton(
        label: label,
        style: PillButtonStyle.primary,
        icon: isSaving
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorScheme.onPrimary,
                ),
              )
            : const Icon(Icons.check_rounded, size: 18),
        onPressed: onPressed,
      ),
    );
  }
}

class _CurrencyPickerSheet extends StatelessWidget {
  const _CurrencyPickerSheet({
    required this.currencies,
    required this.selectedCode,
  });

  final List<String> currencies;
  final String selectedCode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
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
                  'Select currency',
                  style: AppTypography.titleMd.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Foreign currencies convert to EGP using live or cached rates.',
                  style: AppTypography.bodySm.copyWith(
                    color: colors.onSurfaceMuted,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < currencies.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  _CurrencyOptionRow(
                    code: currencies[i],
                    name: _currencyName(currencies[i]),
                    selected: currencies[i] == selectedCode,
                    primaryColor: colorScheme.primary,
                    onPrimaryColor: colorScheme.onPrimary,
                    onTap: () => Navigator.of(context).pop(currencies[i]),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CurrencyOptionRow extends StatelessWidget {
  const _CurrencyOptionRow({
    required this.code,
    required this.name,
    required this.selected,
    required this.primaryColor,
    required this.onPrimaryColor,
    required this.onTap,
  });

  final String code;
  final String name;
  final bool selected;
  final Color primaryColor;
  final Color onPrimaryColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(AppRadius.base);
    final foreground = selected ? onPrimaryColor : colors.onSurface;
    final subtitleColor = selected
        ? onPrimaryColor.withValues(alpha: 0.78)
        : colors.onSurfaceMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: '$code, $name',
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
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 14,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          code,
                          style: AppTypography.labelLg.copyWith(
                            color: foreground,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          name,
                          style: AppTypography.bodySm.copyWith(
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_rounded, size: 20, color: foreground),
                ],
              ),
            ),
          ),
        ),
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

String _formatEditableAmount(double amount) {
  if (amount == amount.truncateToDouble()) {
    return amount.toStringAsFixed(0);
  }
  return amount.toStringAsFixed(2);
}

String _formatRate(double rate) => rate.toStringAsFixed(2);

String _formatRateTimestamp(DateTime timestamp) =>
    _rateTimestampFormat.format(timestamp.toLocal());

String _currencyName(String code) => switch (code) {
  'EGP' => 'Egyptian Pound',
  'USD' => 'US Dollar',
  'EUR' => 'Euro',
  'SAR' => 'Saudi Riyal',
  'AED' => 'UAE Dirham',
  'GBP' => 'British Pound',
  _ => code,
};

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

String _nextExpenseId(DateTime now) {
  _expenseIdSequence++;
  return 'exp_${now.microsecondsSinceEpoch}_$_expenseIdSequence';
}

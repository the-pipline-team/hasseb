import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/validators/expense_validator.dart';
import '../../l10n/app_strings.dart';
import '../../models/app_settings.dart';
import '../../providers/locale_provider.dart';
import '../../providers/settings_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';
import '../../widgets/allowance_day_sheet.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pill_button.dart';

/// First-run onboarding page where the user sets their monthly allowance and
/// cycle reset day (1–28).
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  static const List<int> _presetDays = <int>[1, 5, 10, 15, 20, 25, 28];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _budgetController = TextEditingController();
  final FocusNode _budgetFocusNode = FocusNode();

  int _selectedDay = AppSettings.minAllowanceDay;
  bool _isSaving = false;
  bool _isSwitchingLocale = false;

  @override
  void dispose() {
    _budgetController.dispose();
    _budgetFocusNode.dispose();
    super.dispose();
  }

  void _selectDay(int day) {
    if (day == _selectedDay || !AppSettings.isValidAllowanceDay(day)) return;
    setState(() => _selectedDay = day);
  }

  Future<void> _openCustomDayPicker() async {
    FocusScope.of(context).unfocus();
    final s = AppStrings.of(context);
    final picked = await showAllowanceDaySheet(
      context,
      selectedDay: _selectedDay,
      minDay: AppSettings.minAllowanceDay,
      maxDay: AppSettings.maxAllowanceDay,
      title: s.chooseAllowanceDayTitle,
      subtitle: s.chooseAllowanceDaySubtitle(
        AppSettings.minAllowanceDay,
        AppSettings.maxAllowanceDay,
      ),
      daySemanticsBuilder: s.dayNumber,
    );
    if (picked != null && mounted) {
      _selectDay(picked);
    }
  }

  Future<void> _toggleLocale(AppLocale currentLocale) async {
    if (_isSwitchingLocale || _isSaving) return;
    final nextLocale = currentLocale == AppLocale.ar
        ? AppLocale.en
        : AppLocale.ar;
    setState(() => _isSwitchingLocale = true);
    try {
      await ref.read(settingsProvider.notifier).setLocale(nextLocale);
    } catch (error) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      final message = s.friendlyError(
        error,
        fallback: s.couldNotUpdateLanguage,
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() => _isSwitchingLocale = false);
      }
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final amount = ExpenseValidator.parseAmount(_budgetController.text);
    if (amount == null || amount <= 0) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(settingsProvider.notifier)
          .completeOnboarding(
            monthlyBudget: amount,
            allowanceDay: _selectedDay,
          );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      final s = AppStrings.of(context);
      final message = s.friendlyError(error, fallback: s.couldNotSaveBudget);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted && _isSaving) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final currentLocale = ref.watch(localeProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: <Widget>[
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.pageMargin,
                    vertical: AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _HeaderRow(
                        isSwitchingLocale: _isSwitchingLocale,
                        onToggleLocale: () => _toggleLocale(currentLocale),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      const _TitleSection(),
                      const SizedBox(height: AppSpacing.lg),
                      _MonthlyAllowanceCard(
                        controller: _budgetController,
                        focusNode: _budgetFocusNode,
                        onSubmitted: _submit,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _AllowanceDayCard(
                        presetDays: _presetDays,
                        selectedDay: _selectedDay,
                        onSelectDay: _selectDay,
                        onOpenCustomPicker: _openCustomDayPicker,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const _PrivacyNoteCard(),
                      const Spacer(),
                      const SizedBox(height: AppSpacing.xl),
                      PillButton(
                        label: _isSaving ? s.saving : s.saveAndStartTracking,
                        style: PillButtonStyle.primary,
                        icon: _isSaving
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.arrow_forward_rounded, size: 18),
                        onPressed: _isSaving ? null : _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.isSwitchingLocale,
    required this.onToggleLocale,
  });

  final bool isSwitchingLocale;
  final VoidCallback onToggleLocale;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Image.asset(
            'assets/icons/appicon.png',
            width: 32,
            height: 32,
            cacheWidth: 96,
            cacheHeight: 96,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            s.brandTitle,
            style: AppTypography.titleMd.copyWith(color: colors.onSurface),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final pills = Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        const _OfflineBadge(),
        _LanguageTogglePill(enabled: !isSwitchingLocale, onTap: onToggleLocale),
      ],
    );

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[brand, pills],
    );
  }
}

class _LanguageTogglePill extends StatelessWidget {
  const _LanguageTogglePill({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    return Semantics(
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      label: s.quickLanguageSwitchSemantics,
      onTap: enabled ? onTap : null,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: colors.glass,
            border: Border.all(color: colors.glassBorder),
            borderRadius: borderRadius,
          ),
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: borderRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.language_rounded,
                    size: 15,
                    color: colors.onSurfaceMuted,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      s.quickLanguageSwitchLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelSm.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineBadge extends StatelessWidget {
  const _OfflineBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colors.glass,
        border: Border.all(color: colors.glassBorder),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.cloud_off_outlined,
            size: 15,
            color: colors.onSurfaceMuted,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              s.offlineFirst,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelSm.copyWith(color: colors.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

class _TitleSection extends StatelessWidget {
  const _TitleSection();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          s.stepOneOfOne,
          style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          s.setYourCycle,
          style: AppTypography.headlineLg.copyWith(color: colors.onSurface),
        ),
      ],
    );
  }
}

class _MonthlyAllowanceCard extends StatelessWidget {
  const _MonthlyAllowanceCard({
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            s.monthlyAllowance,
            style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: s.validateMonthlyBudget,
            onFieldSubmitted: (_) => onSubmitted(),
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
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.xs,
              ),
              prefixText: s.egpInputPrefix,
              prefixStyle: AppTypography.headlineMd.copyWith(
                color: colors.onSurfaceMuted,
              ),
              hintText: '2500',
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
          const SizedBox(height: AppSpacing.sm),
          Text(
            s.dailyTargetAutoAdjusts,
            style: AppTypography.bodySm.copyWith(color: colors.onSurfaceMuted),
          ),
        ],
      ),
    );
  }
}

class _AllowanceDayCard extends StatelessWidget {
  const _AllowanceDayCard({
    required this.presetDays,
    required this.selectedDay,
    required this.onSelectDay,
    required this.onOpenCustomPicker,
  });

  final List<int> presetDays;
  final int selectedDay;
  final ValueChanged<int> onSelectDay;
  final VoidCallback onOpenCustomPicker;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              Text(
                s.allowanceDay,
                style: AppTypography.titleMd.copyWith(color: colors.onSurface),
              ),
              Text(
                s.everyOrdinalDay(selectedDay),
                style: AppTypography.bodySm.copyWith(
                  color: colors.onSurfaceMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final day in presetDays)
                _DayChip(
                  day: day,
                  selected: day == selectedDay,
                  onTap: () => onSelectDay(day),
                ),
            ],
          ),
          Divider(color: colors.glassBorder, height: AppSpacing.xl),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              Text(
                s.orChooseAnyDay,
                style: AppTypography.bodySm.copyWith(
                  color: colors.onSurfaceMuted,
                ),
              ),
              _CustomDayButton(
                selectedDay: selectedDay,
                onTap: onOpenCustomPicker,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final int day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    return Semantics(
      button: true,
      selected: selected,
      label: s.dayNumber(day),
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? colorScheme.primary : colors.glass,
            border: selected ? null : Border.all(color: colors.glassBorder),
            borderRadius: borderRadius,
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '$day',
                    style: AppTypography.labelLg.copyWith(
                      color: selected
                          ? colorScheme.onPrimary
                          : colors.onSurface,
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

class _CustomDayButton extends StatelessWidget {
  const _CustomDayButton({required this.selectedDay, required this.onTap});

  final int selectedDay;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    final borderRadius = BorderRadius.circular(AppRadius.pill);
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
          color: colors.glass,
          border: Border.all(color: colors.glassBorder),
          borderRadius: borderRadius,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    s.dayNumber(selectedDay),
                    style: AppTypography.labelLg.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    Icons.unfold_more_rounded,
                    size: 16,
                    color: colors.onSurfaceMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrivacyNoteCard extends StatelessWidget {
  const _PrivacyNoteCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final s = AppStrings.of(context);
    return GlassCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.lock_outline_rounded,
            size: 20,
            color: colors.onSurfaceMuted,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              s.privacyNote,
              style: AppTypography.bodySm.copyWith(
                color: colors.onSurfaceMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

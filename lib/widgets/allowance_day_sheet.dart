import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Opens the frosted modal bottom sheet for selecting a monthly allowance day
/// (`[minDay]..[maxDay]`).
Future<int?> showAllowanceDaySheet(
  BuildContext context, {
  required int selectedDay,
  int minDay = 1,
  int maxDay = 28,
  bool useRootNavigator = false,
  String title = 'Choose allowance day',
  String? subtitle,
  String Function(int day)? daySemanticsBuilder,
}) {
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => AllowanceDaySheet(
      selectedDay: selectedDay,
      minDay: minDay,
      maxDay: maxDay,
      title: title,
      subtitle: subtitle,
      daySemanticsBuilder: daySemanticsBuilder,
    ),
  );
}

/// Presentational modal bottom sheet showing a 4-column grid of allowance days.
class AllowanceDaySheet extends StatelessWidget {
  const AllowanceDaySheet({
    super.key,
    required this.selectedDay,
    this.minDay = 1,
    this.maxDay = 28,
    this.title = 'Choose allowance day',
    this.subtitle,
    this.daySemanticsBuilder,
  });

  final int selectedDay;
  final int minDay;
  final int maxDay;
  final String title;
  final String? subtitle;
  final String Function(int day)? daySemanticsBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final count = maxDay - minDay + 1;
    final days = List<int>.generate(count > 0 ? count : 0, (i) => minDay + i);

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
                      title,
                      style: AppTypography.titleMd.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      subtitle ??
                          'Pick any day from $minDay to $maxDay so every month has a reset date.',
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
                        return _AllowanceDayTile(
                          day: day,
                          semanticsLabel:
                              daySemanticsBuilder?.call(day) ?? 'Day $day',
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

class _AllowanceDayTile extends StatelessWidget {
  const _AllowanceDayTile({
    required this.day,
    required this.semanticsLabel,
    required this.selected,
    required this.primaryColor,
    required this.onPrimaryColor,
    required this.onTap,
  });

  final int day;
  final String semanticsLabel;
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
      label: semanticsLabel,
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

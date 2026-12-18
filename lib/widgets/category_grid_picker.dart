import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Immutable data for a single category picker tile.
@immutable
class CategoryPickerItem {
  const CategoryPickerItem({
    required this.id,
    required this.label,
    required this.icon,
  });

  final String id;
  final String label;
  final IconData icon;
}

/// A responsive, presentational selectable grid of category tiles.
///
/// Uses rows of equal-width tiles sized to their content height so text scales
/// cleanly up to 2.0x without vertical clipping.
class CategoryGridPicker extends StatelessWidget {
  const CategoryGridPicker({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    this.crossAxisCount,
    this.enabled = true,
  });

  final List<CategoryPickerItem> items;
  final String? selectedId;
  final ValueChanged<String> onSelected;
  final int? crossAxisCount;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final rawColumns =
            crossAxisCount ?? (constraints.maxWidth < 330 ? 3 : 4);
        final columns = rawColumns < 1 ? 1 : rawColumns;
        final rowCount = (items.length + columns - 1) ~/ columns;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var row = 0; row < rowCount; row++) ...<Widget>[
              if (row > 0) const SizedBox(height: AppSpacing.sm),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var col = 0; col < columns; col++) ...<Widget>[
                      if (col > 0) const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _buildCell(row * columns + col),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCell(int index) {
    if (index >= items.length) {
      return const SizedBox.shrink();
    }
    final item = items[index];
    return _CategoryTile(
      item: item,
      selected: item.id == selectedId,
      enabled: enabled,
      onTap: () => onSelected(item.id),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.item,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final CategoryPickerItem item;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = Theme.of(context).colorScheme;
    final borderRadius = BorderRadius.circular(AppRadius.md);
    final decoration = selected
        ? BoxDecoration(
            color: colorScheme.primary,
            borderRadius: borderRadius,
            border: Border.all(color: colorScheme.primary),
          )
        : AppGlass.nested(colors: colors, radius: AppRadius.md);
    final foreground = selected ? colorScheme.onPrimary : colors.onSurface;
    final labelStyle = AppTypography.bodySm.copyWith(
      color: foreground,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
    );

    final tile = Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: item.label,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: decoration,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: borderRadius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 12,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(item.icon, size: 22, color: foreground),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      item.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: labelStyle,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return enabled ? tile : Opacity(opacity: 0.55, child: tile);
  }
}

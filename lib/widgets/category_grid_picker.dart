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

/// A selectable grid of category tiles.
class CategoryGridPicker extends StatelessWidget {
  const CategoryGridPicker({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    this.crossAxisCount = 3,
  });

  final List<CategoryPickerItem> items;
  final String? selectedId;
  final ValueChanged<String> onSelected;
  final int crossAxisCount;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: crossAxisCount,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.sm,
      crossAxisSpacing: AppSpacing.sm,
      childAspectRatio: 1,
      children: <Widget>[
        for (final item in items)
          _CategoryTile(
            item: item,
            selected: item.id == selectedId,
            onTap: () => onSelected(item.id),
          ),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final CategoryPickerItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final borderRadius = BorderRadius.circular(AppRadius.base);
    final background = selected ? colors.primary : colors.glass;
    final border = selected
        ? Border.all(color: colors.primary)
        : Border.all(color: colors.glassBorder);
    final foreground = selected ? colors.onPrimary : colors.onGlass;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: background,
            borderRadius: borderRadius,
            border: border,
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: borderRadius,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(item.icon, size: 22, color: foreground),
                  const SizedBox(height: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppTypography.labelSm.copyWith(color: foreground),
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

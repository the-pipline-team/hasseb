import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// One destination in the floating navigation bar.
class FloatingNavItem {
  const FloatingNavItem({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

/// Presentational floating pill navigation bar.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<FloatingNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Screens add this much bottom padding so content is not hidden behind the bar.
  static const double reservedHeight = 96;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.pageMargin,
          0,
          AppSpacing.pageMargin,
          AppSpacing.md,
        ),
        child: DecoratedBox(
          decoration: AppGlass.decoration(
            colors: colors,
            radius: AppRadius.full,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: BackdropFilter(
              filter: AppGlass.backdropFilter(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: <Widget>[
                    for (var index = 0; index < items.length; index++)
                      _NavButton(
                        item: items[index],
                        selected: index == currentIndex,
                        onTap: () => onTap(index),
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

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final FloatingNavItem item;
  final bool selected;
  final VoidCallback onTap;

  static const Duration _transitionDuration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final iconColor = selected
        ? colors.primary
        : colors.onGlass.withValues(alpha: 0.55);

    return Tooltip(
      message: item.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        child: SizedBox(
          width: 56,
          height: 48,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: Center(
                child: AnimatedContainer(
                  duration: _transitionDuration,
                  curve: Curves.easeOutCubic,
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: selected ? colors.onPrimary : Colors.transparent,
                    shape: BoxShape.circle,
                    boxShadow: selected
                        ? <BoxShadow>[
                            BoxShadow(
                              color: colors.shadow,
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : const <BoxShadow>[],
                  ),
                  child: Center(
                    child: AnimatedScale(
                      scale: selected ? 1.0 : 0.92,
                      duration: _transitionDuration,
                      curve: Curves.easeOutCubic,
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: iconColor),
                        duration: _transitionDuration,
                        curve: Curves.easeOutCubic,
                        builder: (context, color, _) =>
                            Icon(item.icon, color: color ?? iconColor),
                      ),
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

/// Non-interactive bottom gradient scrim that smoothly fades scrolling content
/// behind the floating navigation bar or bottom bar.
class BottomFadeScrim extends StatelessWidget {
  const BottomFadeScrim({
    super.key,
    required this.height,
    this.midStop = 0.5,
    this.midAlpha = 0.85,
  });

  final double height;
  final double midStop;
  final double midAlpha;

  @override
  Widget build(BuildContext context) {
    final background = context.colors.background;
    return IgnorePointer(
      child: SizedBox(
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: <double>[0.0, midStop, 1.0],
              colors: <Color>[
                background.withValues(alpha: 0.0),
                background.withValues(alpha: midAlpha),
                background,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

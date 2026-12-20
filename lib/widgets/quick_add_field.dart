import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Frosted pill input bar for quick one-line expense entry.
class QuickAddField extends StatefulWidget {
  const QuickAddField({
    super.key,
    required this.onSubmit,
    this.hintText = 'Add: Koshary 45...',
    this.sendTooltip = 'Quick add',
    this.sendSemanticsLabel = 'Quick add expense',
    this.enabled = true,
  });

  /// Returns `true` when the input was accepted and saved (clears the field),
  /// or `false` when invalid so the user can edit their text.
  final Future<bool> Function(String rawInput) onSubmit;
  final String hintText;
  final String sendTooltip;
  final String sendSemanticsLabel;
  final bool enabled;

  @override
  State<QuickAddField> createState() => _QuickAddFieldState();
}

class _QuickAddFieldState extends State<QuickAddField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!widget.enabled || _isSubmitting) return;
    final raw = _controller.text;
    setState(() => _isSubmitting = true);
    try {
      final saved = await widget.onSubmit(raw);
      if (!mounted) return;
      if (saved) {
        _controller.clear();
        _focusNode.unfocus();
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isInteractive = widget.enabled && !_isSubmitting;
    final borderRadius = BorderRadius.circular(AppRadius.pill);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.glass,
        borderRadius: borderRadius,
        border: Border.all(color: colors.glassBorder),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: colors.shadow,
            blurRadius: 24,
            offset: const Offset(0, 8),
            spreadRadius: -6,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: AppGlass.backdropFilter(),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              6,
              6,
              6,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    enabled: widget.enabled,
                    readOnly: _isSubmitting,
                    textInputAction: TextInputAction.send,
                    onEditingComplete: () {},
                    onSubmitted: (_) => _handleSubmit(),
                    style: AppTypography.bodyMd.copyWith(
                      color: colors.onSurface,
                    ),
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      hintText: widget.hintText,
                      hintStyle: AppTypography.bodyMd.copyWith(
                        color: colors.onSurfaceMuted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                _SendButton(
                  enabled: isInteractive,
                  isSubmitting: _isSubmitting,
                  tooltip: widget.sendTooltip,
                  semanticsLabel: widget.sendSemanticsLabel,
                  onTap: _handleSubmit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.enabled,
    required this.isSubmitting,
    required this.tooltip,
    required this.semanticsLabel,
    required this.onTap,
  });

  final bool enabled;
  final bool isSubmitting;
  final String tooltip;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: semanticsLabel,
        child: Opacity(
          opacity: enabled || isSubmitting ? 1 : 0.45,
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
              ),
              child: InkWell(
                onTap: enabled ? onTap : null,
                customBorder: const CircleBorder(),
                child: Center(
                  child: isSubmitting
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.onPrimary,
                          ),
                        )
                      : Icon(
                          Icons.arrow_upward_rounded,
                          size: 20,
                          color: colorScheme.onPrimary,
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

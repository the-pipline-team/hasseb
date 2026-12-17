import 'package:material_ui/material_ui.dart';

import '../theme/app_gradients.dart';

/// Paints the vertical sky gradient behind its child, expanding to fill space.
class AtmosphericBackground extends StatelessWidget {
  const AtmosphericBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned.fill(child: _gradient(context)),
          child,
        ],
      ),
    );
  }

  DecoratedBox _gradient(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: AppGradients.forBrightness(Theme.of(context).brightness),
    ),
  );
}

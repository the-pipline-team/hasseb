import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'providers/theme_provider.dart';
import 'router.dart';
import 'theme/theme.dart';
import 'widgets/atmospheric_background.dart';

/// Application root with router, themes, and atmospheric background.
class HassebApp extends ConsumerWidget {
  const HassebApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    final themeMode = ref.watch(themeProvider);
    return MaterialApp.router(
      title: 'Hasseb',
      routerConfig: router,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      builder: (context, child) =>
          AtmosphericBackground(child: child ?? const SizedBox.shrink()),
    );
  }
}

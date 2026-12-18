import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/errors/app_exception.dart';
import 'providers/initial_load_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/today_provider.dart';
import 'router.dart';
import 'theme/theme.dart';
import 'widgets/atmospheric_background.dart';
import 'widgets/state_widgets.dart';

/// Application root with startup gating, resume date refresh, router, and theme.
class HassebApp extends ConsumerStatefulWidget {
  const HassebApp({super.key});

  @override
  ConsumerState<HassebApp> createState() => _HassebAppState();
}

class _HassebAppState extends ConsumerState<HassebApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(todayProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final startup = ref.watch(initialLoadProvider);
    return startup.when(
      skipLoadingOnRefresh: false,
      loading: () => _buildGateApp(
        themeMode,
        const Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: LoadingView(message: 'Loading your data...'),
          ),
        ),
      ),
      error: (err, _) => _buildGateApp(
        themeMode,
        ErrorView(
          message: AppException.friendlyMessage(
            err,
            fallback: 'Could not load your data.',
          ),
          onRetry: () => ref.read(initialLoadProvider.notifier).retry(),
        ),
      ),
      data: (_) {
        final router = ref.watch(goRouterProvider);
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          title: 'Hasseb',
          routerConfig: router,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: themeMode,
          builder: (context, child) =>
              AtmosphericBackground(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }

  MaterialApp _buildGateApp(ThemeMode themeMode, Widget body) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Hasseb',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: AtmosphericBackground(child: Scaffold(body: body)),
    );
  }
}

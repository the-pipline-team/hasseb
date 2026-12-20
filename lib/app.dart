import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/app_strings.dart';
import 'models/app_settings.dart';
import 'providers/initial_load_provider.dart';
import 'providers/locale_provider.dart';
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

  static const List<Locale> _supportedLocales = <Locale>[
    Locale('en'),
    Locale('ar'),
  ];

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final appLocale = ref.watch(localeProvider);
    final startup = ref.watch(initialLoadProvider);
    return startup.when(
      skipLoadingOnRefresh: false,
      loading: () => _buildGateApp(
        themeMode: themeMode,
        appLocale: appLocale,
        bodyBuilder: (context) {
          final s = AppStrings.of(context);
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: LoadingView(message: s.loadingYourData),
            ),
          );
        },
      ),
      error: (err, _) => _buildGateApp(
        themeMode: themeMode,
        appLocale: appLocale,
        bodyBuilder: (context) {
          final s = AppStrings.of(context);
          return ErrorView(
            message: s.friendlyError(err, fallback: s.couldNotLoadYourData),
            retryLabel: s.tryAgain,
            onRetry: () => ref.read(initialLoadProvider.notifier).retry(),
          );
        },
      ),
      data: (_) {
        final router = ref.watch(goRouterProvider);
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (context) => AppStrings.of(context).appTitle,
          locale: appLocale.toLocale(),
          supportedLocales: _supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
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

  MaterialApp _buildGateApp({
    required ThemeMode themeMode,
    required AppLocale appLocale,
    required WidgetBuilder bodyBuilder,
  }) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppStrings.of(context).appTitle,
      locale: appLocale.toLocale(),
      supportedLocales: _supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: AtmosphericBackground(
        child: Scaffold(body: Builder(builder: bodyBuilder)),
      ),
    );
  }
}

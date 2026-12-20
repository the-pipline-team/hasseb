import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/app_strings.dart';
import 'pages/expenses/add_edit_expense_page.dart';
import 'pages/expenses/expense_details_page.dart';
import 'pages/history/history_page.dart';
import 'pages/home/home_page.dart';
import 'pages/onboarding/onboarding_page.dart';
import 'pages/settings/settings_page.dart';
import 'providers/initial_load_provider.dart';
import 'providers/settings_provider.dart';
import 'widgets/floating_nav_bar.dart';
import 'widgets/state_widgets.dart';

/// Paths for every route in the app.
abstract final class AppRoutes {
  static const String onboarding = '/onboarding';
  static const String home = '/';
  static const String history = '/history';
  static const String settings = '/settings';
  static const String addExpense = '/expenses/add';
  static const String editExpense = '/expenses/:id/edit';
  static const String expenseDetails = '/expenses/:id';
}

class _RouterRefreshBridge extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refreshBridge = _RouterRefreshBridge();

  ref.listen<bool>(initialLoadProvider.select((state) => state.hasValue), (
    previous,
    next,
  ) {
    if (previous != next) refreshBridge.refresh();
  });
  ref.listen<bool>(
    settingsProvider.select((state) => state.value?.isOnboarded ?? false),
    (previous, next) {
      if (previous != next) refreshBridge.refresh();
    },
  );

  final router = GoRouter(
    initialLocation: AppRoutes.home,
    refreshListenable: refreshBridge,
    redirect: (context, state) => _guardRedirect(ref, state),
    errorBuilder: (context, state) {
      final s = AppStrings.of(context);
      return Scaffold(
        body: EmptyView(
          icon: Icons.explore_off_outlined,
          title: s.pageNotFoundTitle,
          subtitle: s.pageNotFoundSubtitle,
          actionLabel: s.goHome,
          onAction: () => context.go(AppRoutes.home),
        ),
      );
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingPage(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            _AppShell(location: state.uri.path, child: child),
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.home,
            builder: (context, state) => const HomePage(),
          ),
          GoRoute(
            path: AppRoutes.history,
            builder: (context, state) => const HistoryPage(),
          ),
          GoRoute(
            path: AppRoutes.settings,
            builder: (context, state) => const SettingsPage(),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.addExpense,
        builder: (context, state) => const AddEditExpensePage(),
      ),
      GoRoute(
        path: AppRoutes.editExpense,
        redirect: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          if (id.isEmpty || id == 'add') return AppRoutes.addExpense;
          return null;
        },
        builder: (context, state) =>
            AddEditExpensePage(expenseId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        path: AppRoutes.expenseDetails,
        builder: (context, state) =>
            ExpenseDetailsPage(expenseId: state.pathParameters['id'] ?? ''),
      ),
    ],
  );

  ref.onDispose(() {
    refreshBridge.dispose();
    router.dispose();
  });
  return router;
});

String? _guardRedirect(Ref ref, GoRouterState state) {
  final startup = ref.read(initialLoadProvider);
  final settings = ref.read(settingsProvider);
  if (!startup.hasValue || !settings.hasValue) return null;

  final onboarded = settings.requireValue.isOnboarded;
  final location = state.uri.path;
  final onOnboarding = location == AppRoutes.onboarding;
  if (!onboarded && !onOnboarding) return AppRoutes.onboarding;
  if (onboarded && onOnboarding) return AppRoutes.home;
  return null;
}

class _AppShell extends StatelessWidget {
  const _AppShell({required this.location, required this.child});

  final String location;
  final Widget child;

  static const List<String> _paths = <String>[
    AppRoutes.home,
    AppRoutes.history,
    AppRoutes.settings,
  ];

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final items = <FloatingNavItem>[
      FloatingNavItem(icon: Icons.home_outlined, label: s.navHome),
      FloatingNavItem(icon: Icons.receipt_long_outlined, label: s.navHistory),
      FloatingNavItem(icon: Icons.settings_outlined, label: s.navSettings),
    ];
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final currentIndex = _paths.indexOf(location);
    return Stack(
      children: <Widget>[
        Positioned.fill(child: child),
        if (!keyboardOpen)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FloatingNavBar(
              items: items,
              currentIndex: currentIndex < 0 ? 0 : currentIndex,
              onTap: (index) => context.go(_paths[index]),
            ),
          ),
      ],
    );
  }
}

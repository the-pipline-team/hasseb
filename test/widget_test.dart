import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/app.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/pages/home/home_page.dart';
import 'package:hasseb/pages/onboarding/onboarding_page.dart';
import 'package:hasseb/providers/initial_load_provider.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/pill_button.dart';
import 'package:hasseb/widgets/state_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LoadingStartupNotifier extends StartupNotifier {
  @override
  Future<StartupState> build() => Completer<StartupState>().future;
}

class _ErrorStartupNotifier extends StartupNotifier {
  int retryCalls = 0;

  @override
  Future<StartupState> build() async {
    throw const AppException(
      AppErrorCode.storageRead,
      'Simulated startup read failure',
    );
  }

  @override
  void retry() {
    retryCalls++;
  }
}

class _RetryTransitionStartupNotifier extends StartupNotifier {
  int buildCalls = 0;
  Completer<StartupState>? retryCompleter;

  @override
  Future<StartupState> build() {
    buildCalls++;
    if (buildCalls == 1) {
      return Future<StartupState>.error(
        const AppException(
          AppErrorCode.storageRead,
          'Simulated startup read failure',
        ),
      );
    }
    return (retryCompleter ??= Completer<StartupState>()).future;
  }

  @override
  void retry() {
    ref.invalidateSelf();
  }
}

void main() {
  testWidgets('shows onboarding when not onboarded', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const ProviderScope(child: HassebApp()));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsOneWidget);
  });

  testWidgets('startup AsyncLoading renders LoadingView and not HomePage', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialLoadProvider.overrideWith(_LoadingStartupNotifier.new),
        ],
        child: const HassebApp(),
      ),
    );
    await tester.pump();

    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
  });

  testWidgets(
    'startup AsyncError renders ErrorView and tapping Try again calls retry',
    (tester) async {
      final notifier = _ErrorStartupNotifier();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [initialLoadProvider.overrideWith(() => notifier)],
          child: const HassebApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.text('Could not read your saved data.'), findsOneWidget);
      expect(find.byType(HomePage), findsNothing);

      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(notifier.retryCalls, 1);
    },
  );

  testWidgets(
    'startup Retry-after-Error visibly transitions back to LoadingView before resolving',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final notifier = _RetryTransitionStartupNotifier();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [initialLoadProvider.overrideWith(() => notifier)],
          child: const HassebApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ErrorView), findsOneWidget);
      expect(find.byType(LoadingView), findsNothing);
      expect(notifier.buildCalls, 1);

      await tester.tap(find.text('Try again'));
      await tester.pump();

      expect(notifier.buildCalls, 2);
      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.byType(ErrorView), findsNothing);

      notifier.retryCompleter!.complete(const StartupState());
      await tester.pumpAndSettle();

      expect(find.byType(LoadingView), findsNothing);
      expect(find.byType(OnboardingPage), findsOneWidget);
    },
  );

  testWidgets(
    'dark-mode primary PillButton uses high-contrast colorScheme.primary',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Center(
            child: PillButton(
              label: 'Save',
              style: PillButtonStyle.primary,
              onPressed: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      final ink = tester.widget<Ink>(find.byType(Ink));
      final decoration = ink.decoration as BoxDecoration?;
      expect(decoration?.color, AppTheme.dark.colorScheme.primary);

      final label = tester.widget<Text>(find.text('Save'));
      expect(label.style?.color, AppTheme.dark.colorScheme.onPrimary);
    },
  );
}

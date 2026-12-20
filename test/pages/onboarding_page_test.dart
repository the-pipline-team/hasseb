import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/app.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/pages/onboarding/onboarding_page.dart';
import 'package:hasseb/providers/locale_provider.dart';
import 'package:hasseb/providers/settings_provider.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/atmospheric_background.dart';
import 'package:hasseb/widgets/pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpySettingsNotifier extends SettingsNotifier {
  int completeCalls = 0;
  Object? errorToThrow;

  @override
  Future<AppSettings> build() async => AppSettings.initial();

  @override
  Future<void> completeOnboarding({
    required double monthlyBudget,
    required int allowanceDay,
  }) async {
    completeCalls++;
    if (errorToThrow != null) throw errorToThrow!;
    state = AsyncData(
      AppSettings(
        monthlyBudget: monthlyBudget,
        allowanceDay: allowanceDay,
        isOnboarded: true,
      ),
    );
  }
}

Widget _wrapPage({ThemeData? theme, SettingsNotifier? settingsNotifier}) {
  return ProviderScope(
    overrides: [
      if (settingsNotifier != null)
        settingsProvider.overrideWith(() => settingsNotifier),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.light,
      home: const AtmosphericBackground(child: OnboardingPage()),
    ),
  );
}

void main() {
  testWidgets(
    'renders brand header, title, allowance input, day chips, privacy note, and CTA',
    (tester) async {
      await tester.pumpWidget(_wrapPage());
      await tester.pumpAndSettle();

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);
      final imageWidget = tester.widget<Image>(imageFinder);
      final imageProvider = imageWidget.image;
      final resolvedProvider = imageProvider is ResizeImage
          ? imageProvider.imageProvider
          : imageProvider;
      expect(
        resolvedProvider,
        isA<AssetImage>().having(
          (asset) => asset.assetName,
          'assetName',
          'assets/icons/appicon.png',
        ),
      );

      expect(find.text('Hasseb · حاسب'), findsOneWidget);
      expect(find.text('Offline-first'), findsOneWidget);
      expect(find.text('Step 1 of 1'), findsOneWidget);
      expect(find.text('Set your cycle'), findsOneWidget);
      expect(find.text('Monthly allowance'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Allowance day'), findsOneWidget);
      expect(find.text('Every 1st'), findsOneWidget);
      for (final day in const <int>[1, 5, 10, 15, 20, 25, 28]) {
        expect(find.text('$day'), findsOneWidget);
      }
      expect(
        find.text('Everything stays on your phone. No account needed.'),
        findsOneWidget,
      );
      expect(find.byType(PillButton), findsOneWidget);
      expect(find.text('Save & start tracking'), findsOneWidget);
    },
  );

  testWidgets(
    'empty and invalid budgets show validation errors and do not call completeOnboarding',
    (tester) async {
      final spy = _SpySettingsNotifier();
      await tester.pumpWidget(_wrapPage(settingsNotifier: spy));
      await tester.pumpAndSettle();

      Future<void> tapSave() async {
        final cta = find.byType(PillButton);
        await tester.ensureVisible(cta);
        await tester.pumpAndSettle();
        await tester.tap(cta);
        await tester.pumpAndSettle();
      }

      // Empty submission.
      await tapSave();
      expect(find.text('Budget is required'), findsOneWidget);
      expect(spy.completeCalls, 0);

      // Zero budget.
      await tester.enterText(find.byType(TextFormField), '0');
      await tapSave();
      expect(find.text('Enter a budget greater than 0'), findsOneWidget);
      expect(spy.completeCalls, 0);

      // Negative budget.
      await tester.enterText(find.byType(TextFormField), '-50');
      await tapSave();
      expect(find.text('Enter a budget greater than 0'), findsOneWidget);
      expect(spy.completeCalls, 0);

      // Non-numeric budget.
      await tester.enterText(find.byType(TextFormField), 'abc');
      await tapSave();
      expect(find.text('Enter a valid budget'), findsOneWidget);
      expect(spy.completeCalls, 0);
    },
  );

  testWidgets(
    'accepts Arabic-Indic digits, updates preset/custom allowance day, and saves via settingsProvider',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Wait for real settingsProvider to load initial settings.
      await container.read(settingsProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const AtmosphericBackground(child: OnboardingPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter Arabic-Indic digits for 2500.
      await tester.enterText(find.byType(TextFormField), '٢٥٠٠');
      await tester.pump();

      // Tap preset chip 20 -> updates header to 'Every 20th'.
      await tester.tap(find.text('20'));
      await tester.pump();
      expect(find.text('Every 20th'), findsOneWidget);
      expect(find.text('Day 20'), findsOneWidget);

      // Open custom 1-28 picker sheet and select day 14.
      await tester.tap(find.text('Day 20'));
      await tester.pumpAndSettle();
      expect(find.text('Choose allowance day'), findsOneWidget);

      await tester.tap(find.text('14'));
      await tester.pumpAndSettle();
      expect(find.text('Every 14th'), findsOneWidget);
      expect(find.text('Day 14'), findsOneWidget);

      // Save via real settingsProvider.
      final cta = find.byType(PillButton);
      await tester.ensureVisible(cta);
      await tester.pumpAndSettle();
      await tester.tap(cta);
      await tester.pumpAndSettle();

      final saved = container.read(settingsProvider).requireValue;
      expect(saved.isOnboarded, isTrue);
      expect(saved.monthlyBudget, 2500);
      expect(saved.allowanceDay, 14);
    },
  );

  testWidgets('shows friendly SnackBar when saving fails with AppException', (
    tester,
  ) async {
    final spy = _SpySettingsNotifier()
      ..errorToThrow = const AppException(
        AppErrorCode.storageWrite,
        'Disk full',
      );
    await tester.pumpWidget(_wrapPage(settingsNotifier: spy));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), '3000');
    final cta = find.byType(PillButton);
    await tester.ensureVisible(cta);
    await tester.pumpAndSettle();
    await tester.tap(cta);
    await tester.pumpAndSettle();

    expect(spy.completeCalls, 1);
    expect(find.text('Could not save. Please try again.'), findsOneWidget);
    expect(find.text('Save & start tracking'), findsOneWidget);
  });

  testWidgets(
    'renders with zero overflow at 320px width in both light and dark themes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(_wrapPage(theme: theme));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Set your cycle'), findsOneWidget);
        expect(find.text('Save & start tracking'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'quick language toggle switches Onboarding to Arabic RTL with zero overflow at 320px and 2.0x text scale',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(2.0),
            ),
            child: HassebApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingPage), findsOneWidget);
      expect(find.text('Set your cycle'), findsOneWidget);
      expect(find.text('العربية'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byType(OnboardingPage))),
        TextDirection.ltr,
      );

      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(OnboardingPage)),
      );
      expect(container.read(localeProvider), AppLocale.ar);
      expect(
        Directionality.of(tester.element(find.byType(OnboardingPage))),
        TextDirection.rtl,
      );
      expect(find.text('اضبط دورتك الشهرية'), findsOneWidget);
      expect(find.text('المصروف الشهري'), findsOneWidget);
      expect(find.text('يوم نزول المصروف'), findsOneWidget);
      expect(find.text('احفظ وابدأ المتابعة'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Verify Dark RTL at 320px + 2.0x text scale as well.
      await container
          .read(settingsProvider.notifier)
          .setThemeMode(AppThemeMode.dark);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

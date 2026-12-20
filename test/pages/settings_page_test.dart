import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hasseb/app.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/pages/home/home_page.dart';
import 'package:hasseb/pages/onboarding/onboarding_page.dart';
import 'package:hasseb/pages/settings/settings_page.dart';
import 'package:hasseb/providers/currency_provider.dart';
import 'package:hasseb/providers/expenses_provider.dart';
import 'package:hasseb/providers/initial_load_provider.dart';
import 'package:hasseb/providers/locale_provider.dart';
import 'package:hasseb/providers/settings_provider.dart';
import 'package:hasseb/providers/storage_provider.dart';
import 'package:hasseb/providers/theme_provider.dart';
import 'package:hasseb/providers/today_provider.dart';
import 'package:hasseb/router.dart';
import 'package:hasseb/services/currency_service.dart';
import 'package:hasseb/services/storage_service.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/floating_nav_bar.dart';
import 'package:hasseb/widgets/state_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/failing_store.dart';

final DateTime _fixedNow = DateTime(2026, 12, 18, 14, 30);

class _LoadingSettingsNotifier extends SettingsNotifier {
  @override
  Future<AppSettings> build() => Completer<AppSettings>().future;
}

class _RetryableSettingsNotifier extends SettingsNotifier {
  int buildCalls = 0;
  Completer<AppSettings>? nextLoad;

  @override
  Future<AppSettings> build() {
    buildCalls++;
    if (buildCalls == 1) {
      return Future<AppSettings>.error(
        const AppException(AppErrorCode.storageRead, 'Read failed'),
      );
    }
    return (nextLoad ??= Completer<AppSettings>()).future;
  }
}

class _SpySettingsNotifier extends SettingsNotifier {
  _SpySettingsNotifier(this._current);

  AppSettings _current;
  int loadCalls = 0;
  final List<double> updatedBudgets = <double>[];
  final List<int> updatedAllowanceDays = <int>[];
  final List<AppThemeMode> updatedThemes = <AppThemeMode>[];
  final List<AppLocale> updatedLocales = <AppLocale>[];
  Completer<void>? budgetGate;
  Object? errorToThrow;

  @override
  Future<AppSettings> build() async => _current;

  @override
  Future<void> load() async {
    loadCalls++;
    await super.load();
  }

  void pushExternal(AppSettings next) {
    _current = next;
    state = AsyncData<AppSettings>(next);
  }

  @override
  Future<void> updateBudget(double monthlyBudget) async {
    updatedBudgets.add(monthlyBudget);
    final gate = budgetGate;
    if (gate != null) await gate.future;
    if (errorToThrow != null) throw errorToThrow!;
    _current = _current.copyWith(monthlyBudget: monthlyBudget);
    state = AsyncData<AppSettings>(_current);
  }

  @override
  Future<void> updateAllowanceDay(int allowanceDay) async {
    updatedAllowanceDays.add(allowanceDay);
    if (errorToThrow != null) throw errorToThrow!;
    _current = _current.copyWith(allowanceDay: allowanceDay);
    state = AsyncData<AppSettings>(_current);
  }

  @override
  Future<void> setThemeMode(AppThemeMode themeMode) async {
    updatedThemes.add(themeMode);
    if (errorToThrow != null) throw errorToThrow!;
    _current = _current.copyWith(themeMode: themeMode);
    state = AsyncData<AppSettings>(_current);
  }

  @override
  Future<void> setLocale(AppLocale locale) async {
    updatedLocales.add(locale);
    if (errorToThrow != null) throw errorToThrow!;
    _current = _current.copyWith(locale: locale);
    state = AsyncData<AppSettings>(_current);
  }
}

class _SwitchableRateAdapter implements HttpClientAdapter {
  bool offline = false;
  int calls = 0;
  Completer<void>? gate;
  double usdPerEgp = 0.02; // 1 USD = 50.00 EGP
  int timestampUnix =
      DateTime.utc(2026, 12, 18, 10, 0).millisecondsSinceEpoch ~/ 1000;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{
        'result': 'success',
        'time_last_update_unix': timestampUnix,
        'base_code': 'EGP',
        'rates': <String, dynamic>{
          'USD': usdPerEgp,
          'EUR': 0.0185,
          'SAR': 0.075,
          'AED': 0.073,
          'GBP': 0.0155,
        },
      }),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<CurrencyService> _createCurrencyService({
  required _SwitchableRateAdapter adapter,
  List<CurrencyRate> cached = const <CurrencyRate>[],
  DateTime Function()? clock,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final storage = await StorageService.create();
  if (cached.isNotEmpty) {
    await storage.cacheRates(cached);
  }
  return CurrencyService(
    storage,
    adapter: adapter,
    clock: clock ?? () => _fixedNow,
  );
}

Widget _buildTestApp({
  required SettingsNotifier settingsNotifier,
  CurrencyService? currencyService,
  ThemeData? theme,
  Locale? locale,
  TextScaler? textScaler,
  EdgeInsets viewInsets = EdgeInsets.zero,
  GoRouter? router,
}) {
  final effectiveRouter =
      router ??
      GoRouter(
        initialLocation: AppRoutes.settings,
        routes: <RouteBase>[
          GoRoute(
            path: AppRoutes.settings,
            builder: (context, state) => const SettingsPage(),
          ),
          GoRoute(
            path: AppRoutes.onboarding,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('OnboardingScreen'))),
          ),
        ],
      );

  return ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(() => _fixedNow),
      settingsProvider.overrideWith(() => settingsNotifier),
      if (currencyService != null)
        currencyServiceProvider.overrideWithValue(currencyService),
    ],
    child: MaterialApp.router(
      theme: theme ?? AppTheme.light,
      locale: locale,
      supportedLocales: const <Locale>[Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: effectiveRouter,
      builder: (context, child) {
        Widget wrapped = child ?? const SizedBox.shrink();
        if (textScaler != null || viewInsets != EdgeInsets.zero) {
          final data = MediaQuery.of(context);
          wrapped = MediaQuery(
            data: data.copyWith(
              textScaler: textScaler ?? data.textScaler,
              viewInsets: viewInsets,
            ),
            child: wrapped,
          );
        }
        return wrapped;
      },
    ),
  );
}

AppSettings _sampleSettings({
  double monthlyBudget = 3000,
  int allowanceDay = 5,
  AppThemeMode themeMode = AppThemeMode.system,
  AppLocale locale = AppLocale.en,
}) {
  return AppSettings(
    monthlyBudget: monthlyBudget,
    allowanceDay: allowanceDay,
    isOnboarded: true,
    themeMode: themeMode,
    locale: locale,
  );
}

void main() {
  group('SettingsPage loading and error states', () {
    testWidgets('shows LoadingView while settings are loading', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(settingsNotifier: _LoadingSettingsNotifier()),
      );
      await tester.pump();

      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.text('Loading settings...'), findsOneWidget);
      expect(find.text('Preferences'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
    });

    testWidgets(
      'shows ErrorView and Retry visibly transitions back to LoadingView',
      (tester) async {
        final notifier = _RetryableSettingsNotifier();
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: notifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ErrorView), findsOneWidget);
        expect(find.text('Could not read your saved data.'), findsOneWidget);
        expect(notifier.buildCalls, 1);

        await tester.tap(find.text('Try again'));
        await tester.pump();

        expect(notifier.buildCalls, 2);
        expect(find.byType(LoadingView), findsOneWidget);
        expect(find.byType(ErrorView), findsNothing);

        notifier.nextLoad!.complete(_sampleSettings(monthlyBudget: 4200));
        await tester.pumpAndSettle();

        expect(find.byType(LoadingView), findsNothing);
        expect(find.text('Monthly budget (EGP)'), findsOneWidget);
        final field = tester.widget<TextFormField>(find.byType(TextFormField));
        expect(field.controller?.text, '4200');
      },
    );
  });

  group('SettingsPage budget editing', () {
    testWidgets(
      'renders saved budget, rejects zero/invalid input without saving, accepts Arabic-Indic digits, and shows SnackBar',
      (tester) async {
        final spy = _SpySettingsNotifier(_sampleSettings(monthlyBudget: 3000));
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: spy,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        final fieldFinder = find.byType(TextFormField);
        expect(
          tester.widget<TextFormField>(fieldFinder).controller?.text,
          '3000',
        );
        // Save button is hidden while budget matches saved value.
        expect(find.text('Save'), findsNothing);

        // Zero budget -> validation error, no save.
        await tester.enterText(fieldFinder, '0');
        await tester.pump();
        expect(find.text('Save'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Enter a budget greater than 0'), findsOneWidget);
        expect(spy.updatedBudgets, isEmpty);

        // Non-numeric budget -> validation error, no save.
        await tester.enterText(fieldFinder, 'abc');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Enter a valid budget'), findsOneWidget);
        expect(spy.updatedBudgets, isEmpty);

        // Empty budget -> validation error, no save.
        await tester.enterText(fieldFinder, '');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Budget is required'), findsOneWidget);
        expect(spy.updatedBudgets, isEmpty);

        // Arabic-Indic digits ('٣٥٠٠' -> 3500) -> saves cleanly.
        await tester.enterText(fieldFinder, '٣٥٠٠');
        await tester.pump();
        expect(find.text('Save'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(spy.updatedBudgets, <double>[3500]);
        expect(
          tester.widget<TextFormField>(fieldFinder).controller?.text,
          '3500',
        );
        expect(find.text('Save'), findsNothing);
        expect(find.text('Monthly budget updated'), findsOneWidget);

        // Keyboard Done also submits a valid budget change.
        await tester.enterText(fieldFinder, '4000');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(spy.updatedBudgets, <double>[3500, 4000]);
        expect(
          tester.widget<TextFormField>(fieldFinder).controller?.text,
          '4000',
        );
        expect(find.text('Save'), findsNothing);
      },
    );

    testWidgets(
      'locks Save while saving and preserves user input on failure SnackBar',
      (tester) async {
        final gate = Completer<void>();
        final spy = _SpySettingsNotifier(_sampleSettings(monthlyBudget: 3000))
          ..budgetGate = gate
          ..errorToThrow = const AppException(
            AppErrorCode.storageWrite,
            'Disk full',
          );
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: spy,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField), '4500');
        await tester.pump();

        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(find.text('Saving...'), findsOneWidget);

        // Second tap while in flight is ignored.
        await tester.tap(find.text('Saving...'));
        await tester.pump();
        expect(spy.updatedBudgets, <double>[4500]);

        gate.complete();
        await tester.pumpAndSettle();

        expect(find.text('Could not save. Please try again.'), findsOneWidget);
        expect(find.text('Save'), findsOneWidget);
      },
    );

    testWidgets(
      'syncs external budget update when unfocused without clobbering focused input',
      (tester) async {
        final spy = _SpySettingsNotifier(_sampleSettings(monthlyBudget: 3000));
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: spy,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        final fieldFinder = find.byType(TextFormField);

        // Unfocused external update syncs field cleanly.
        spy.pushExternal(_sampleSettings(monthlyBudget: 3800));
        await tester.pump();
        expect(
          tester.widget<TextFormField>(fieldFinder).controller?.text,
          '3800',
        );

        // Focus field and type partial edit; external update must not overwrite it.
        await tester.tap(fieldFinder);
        await tester.enterText(fieldFinder, '49');
        await tester.pump();
        spy.pushExternal(_sampleSettings(monthlyBudget: 4100));
        await tester.pump();
        expect(
          tester.widget<TextFormField>(fieldFinder).controller?.text,
          '49',
        );
      },
    );
  });

  group('SettingsPage allowance day picker', () {
    testWidgets(
      'opens 1-28 sheet on Day pill tap and persists selected allowance day',
      (tester) async {
        final spy = _SpySettingsNotifier(_sampleSettings(allowanceDay: 5));
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: spy,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Allowance day'), findsOneWidget);
        expect(find.text('Cycle resets monthly'), findsOneWidget);
        expect(find.text('Day 5'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Allowance day, Day 5'));
        await tester.pumpAndSettle();

        expect(find.text('Choose allowance day'), findsOneWidget);
        expect(find.bySemanticsLabel('Day 1'), findsOneWidget);
        expect(find.bySemanticsLabel('Day 28'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.bySemanticsLabel('Day 18'),
          120,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.bySemanticsLabel('Day 18'));
        await tester.pumpAndSettle();

        expect(spy.updatedAllowanceDays, <int>[18]);
        expect(find.text('Day 18'), findsOneWidget);
        expect(find.text('Allowance day set to Day 18'), findsOneWidget);
      },
    );

    testWidgets(
      'opens allowance-day sheet on root navigator above FloatingNavBar so Day 28 is visible and tappable',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final spy = _SpySettingsNotifier(_sampleSettings(allowanceDay: 5));
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        final navTapCalls = <int>[];
        final shellRouter = GoRouter(
          initialLocation: AppRoutes.settings,
          routes: <RouteBase>[
            ShellRoute(
              builder: (context, state, child) => Stack(
                children: <Widget>[
                  Positioned.fill(child: child),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: FloatingNavBar(
                      items: const <FloatingNavItem>[
                        FloatingNavItem(
                          icon: Icons.home_outlined,
                          label: 'Home',
                        ),
                        FloatingNavItem(
                          icon: Icons.receipt_long_outlined,
                          label: 'History',
                        ),
                        FloatingNavItem(
                          icon: Icons.settings_outlined,
                          label: 'Settings',
                        ),
                      ],
                      currentIndex: 2,
                      onTap: navTapCalls.add,
                    ),
                  ),
                ],
              ),
              routes: <RouteBase>[
                GoRoute(
                  path: AppRoutes.settings,
                  builder: (context, state) => const SettingsPage(),
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              clockProvider.overrideWithValue(() => _fixedNow),
              settingsProvider.overrideWith(() => spy),
              currencyServiceProvider.overrideWithValue(currencyService),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: shellRouter,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(padding: const EdgeInsets.only(top: 24, bottom: 24)),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Allowance day, Day 5'));
        await tester.pumpAndSettle();

        // Sheet is rendered on the root navigator above FloatingNavBar.
        final day28Finder = find.bySemanticsLabel('Day 28');
        expect(day28Finder, findsOneWidget);

        // Day 28 is inside the viewport above the bottom safe area, and
        // tapping it selects Day 28 instead of hitting FloatingNavBar beneath.
        final day28Rect = tester.getRect(day28Finder);
        expect(day28Rect.bottom, lessThanOrEqualTo(844 - 24));

        await tester.tap(day28Finder);
        await tester.pumpAndSettle();

        expect(navTapCalls, isEmpty);
        expect(spy.updatedAllowanceDays, <int>[28]);
        expect(find.text('Day 28'), findsOneWidget);
        expect(find.text('Allowance day set to Day 28'), findsOneWidget);
      },
    );
  });

  group('SettingsPage theme switcher', () {
    testWidgets(
      'renders Light, Dark, System with active selection and updates themeProvider immediately',
      (tester) async {
        final spy = _SpySettingsNotifier(
          _sampleSettings(themeMode: AppThemeMode.system),
        );
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(() => _fixedNow),
            settingsProvider.overrideWith(() => spy),
            currencyServiceProvider.overrideWithValue(currencyService),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: ThemeMode.system,
              home: const SettingsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Theme'), findsOneWidget);
        expect(find.text('Light'), findsOneWidget);
        expect(find.text('Dark'), findsOneWidget);
        expect(find.text('System'), findsOneWidget);
        expect(container.read(themeProvider), ThemeMode.system);

        await tester.tap(find.bySemanticsLabel('Dark theme'));
        await tester.pumpAndSettle();
        expect(spy.updatedThemes, <AppThemeMode>[AppThemeMode.dark]);
        expect(container.read(themeProvider), ThemeMode.dark);

        await tester.tap(find.bySemanticsLabel('Light theme'));
        await tester.pumpAndSettle();
        expect(spy.updatedThemes, <AppThemeMode>[
          AppThemeMode.dark,
          AppThemeMode.light,
        ]);
        expect(container.read(themeProvider), ThemeMode.light);

        await tester.tap(find.bySemanticsLabel('System theme'));
        await tester.pumpAndSettle();
        expect(container.read(themeProvider), ThemeMode.system);
      },
    );
  });

  group('SettingsPage currency rates card (live Dio integration)', () {
    testWidgets(
      'renders Loading state then Live rate, timestamp, attribution, and Refresh rates action',
      (tester) async {
        final gate = Completer<void>();
        final adapter = _SwitchableRateAdapter()..gate = gate;
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: _SpySettingsNotifier(_sampleSettings()),
            currencyService: currencyService,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Loading state while Dio fetch is in flight.
        expect(find.text('Currency rates'), findsOneWidget);
        expect(find.text('Updating'), findsOneWidget);
        expect(find.text('Refreshing...'), findsOneWidget);

        gate.complete();
        await tester.pumpAndSettle();

        // Live state after Dio resolves.
        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = EGP 50.00'), findsOneWidget);
        expect(
          find.textContaining(CurrencyService.attributionText),
          findsOneWidget,
        );
        expect(find.textContaining('Updated '), findsOneWidget);
        expect(find.text('Refresh rates'), findsOneWidget);
        expect(adapter.calls, 1);
      },
    );

    testWidgets(
      'tapping Refresh rates bypasses fresh cache to stay Live when online, and safely falls back to neutral Cached when offline',
      (tester) async {
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: _SpySettingsNotifier(_sampleSettings()),
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        // First load fetches live (and populates fresh cache).
        expect(adapter.calls, 1);
        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = EGP 50.00'), findsOneWidget);

        // Tap Refresh rates while online with a fresh cache -> must perform a
        // live Dio call and remain Live (NOT flip to Cached!).
        adapter.usdPerEgp = 1 / 50.50;
        await tester.ensureVisible(find.text('Refresh rates'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Refresh rates'));
        await tester.pumpAndSettle();

        expect(adapter.calls, 2);
        expect(find.text('Live'), findsOneWidget);
        expect(find.text('Cached'), findsNothing);
        expect(find.text('1 USD = EGP 50.50'), findsOneWidget);

        // Go offline and tap Refresh rates -> preserves cache and gracefully
        // falls back to calm neutral Cached badge.
        adapter.offline = true;
        await tester.tap(find.text('Refresh rates'));
        await tester.pumpAndSettle();

        expect(adapter.calls, 3);
        expect(find.text('Cached'), findsOneWidget);
        expect(find.text('1 USD = EGP 50.50'), findsOneWidget);
        final cachedText = tester.widget<Text>(find.text('Cached'));
        expect(cachedText.style?.color, AppColors.light.onSurface);
        expect(cachedText.style?.color, isNot(AppColors.light.coralText));
        expect(cachedText.style?.color, isNot(AppColors.light.danger));

        // Back online -> Refresh rates recovers to Live again.
        adapter.offline = false;
        await tester.tap(find.text('Refresh rates'));
        await tester.pumpAndSettle();

        expect(adapter.calls, 4);
        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = EGP 50.50'), findsOneWidget);
      },
    );

    testWidgets(
      'renders Cached state with calm neutral styling (never coral/danger) and refreshes stale cache when online',
      (tester) async {
        final adapter = _SwitchableRateAdapter()
          ..offline = true
          ..usdPerEgp = 1 / 52.0; // 1 USD = 52.00 EGP once online
        final staleCached = CurrencyRate(
          currencyCode: 'USD',
          rate: 49.50,
          timestamp: DateTime.utc(2026, 12, 16, 12, 0), // > 24h old
        );
        final currencyService = await _createCurrencyService(
          adapter: adapter,
          cached: <CurrencyRate>[staleCached],
        );

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: _SpySettingsNotifier(_sampleSettings()),
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cached'), findsOneWidget);
        expect(find.text('1 USD = EGP 49.50'), findsOneWidget);
        expect(
          find.textContaining(CurrencyService.attributionText),
          findsOneWidget,
        );

        // Verify Cached badge text uses calm neutral onSurface, NOT coralText/danger.
        final cachedText = tester.widget<Text>(find.text('Cached'));
        expect(cachedText.style?.color, AppColors.light.onSurface);
        expect(cachedText.style?.color, isNot(AppColors.light.coralText));
        expect(cachedText.style?.color, isNot(AppColors.light.danger));

        // Come back online and tap Refresh rates -> fetches live 52.00 quote.
        adapter.offline = false;
        await tester.ensureVisible(find.text('Refresh rates'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Refresh rates'));
        await tester.pumpAndSettle();

        expect(adapter.calls, 2);
        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = EGP 52.00'), findsOneWidget);
      },
    );

    testWidgets(
      'renders Error / Unavailable state when offline without cache and Retry recovers to Live',
      (tester) async {
        final adapter = _SwitchableRateAdapter()..offline = true;
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: _SpySettingsNotifier(_sampleSettings()),
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Unavailable'), findsOneWidget);
        expect(
          find.text('No exchange rate is available right now.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(adapter.calls, 1);

        // Come back online and tap Retry.
        adapter.offline = false;
        await tester.ensureVisible(find.text('Retry'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(adapter.calls, 2);
        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1 USD = EGP 50.00'), findsOneWidget);
        expect(find.text('Refresh rates'), findsOneWidget);
      },
    );
  });

  group('SettingsPage clear data flow', () {
    testWidgets(
      'Cancel leaves all data intact; Confirm wipes expenses, settings, and rate cache and redirects cleanly to Onboarding',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final storage = await StorageService.create();
        await storage.saveSettings(
          AppSettings(
            monthlyBudget: 3500,
            allowanceDay: 12,
            isOnboarded: true,
            themeMode: AppThemeMode.dark,
          ),
        );
        final expense = Expense.egp(
          id: 'exp-1',
          title: 'Koshary',
          amount: 60,
          category: ExpenseCategory.food,
          wallet: Wallet.cash,
          date: DateTime(2026, 12, 18, 12, 0),
          savedAt: DateTime(2026, 12, 18, 12, 0),
        );
        await storage.saveMonth(expense.monthKey, <Expense>[expense]);
        await storage.cacheRate(
          CurrencyRate(
            currencyCode: 'USD',
            rate: 50,
            timestamp: DateTime.utc(2026, 12, 18, 9, 0),
          ),
        );

        final adapter = _SwitchableRateAdapter();
        final currencyService = CurrencyService(
          storage,
          adapter: adapter,
          clock: () => _fixedNow,
        );

        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(() => _fixedNow),
            storageProvider.overrideWith((ref) async => storage),
            currencyServiceProvider.overrideWithValue(currencyService),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const HassebApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Navigate to Settings tab.
        container.read(goRouterProvider).go(AppRoutes.settings);
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);

        // Tap Clear data -> opens confirmation AlertDialog.
        final clearButton = find.text('Clear data');
        await tester.ensureVisible(clearButton);
        await tester.pumpAndSettle();
        await tester.tap(clearButton);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Clear all data?'), findsOneWidget);

        // Tap Cancel -> nothing wiped, stays on SettingsPage.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(SettingsPage), findsOneWidget);
        expect(container.read(settingsProvider).requireValue.isOnboarded, true);
        expect(container.read(expensesProvider).requireValue, hasLength(1));
        expect(storage.readCachedRates(), isNotEmpty);

        // Open dialog again and confirm Clear data.
        await tester.tap(clearButton);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Clear data'),
          ),
        );
        await tester.pumpAndSettle();

        // Redirected cleanly to OnboardingPage with zero errors or "null".
        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(find.byType(SettingsPage), findsNothing);
        expect(find.textContaining('null'), findsNothing);

        // Disk & providers are completely reset.
        final resetSettings = container.read(settingsProvider).requireValue;
        expect(resetSettings, AppSettings.initial());
        expect(container.read(themeProvider), ThemeMode.system);
        expect(container.read(expensesProvider).requireValue, isEmpty);
        expect((await storage.loadAllExpenses()).value, isEmpty);
        expect((await storage.loadSettings()).value, AppSettings.initial());
        expect(storage.readCachedRates(), isEmpty);
      },
    );

    testWidgets(
      'shows friendly SnackBar and stays on Settings when clear data storage write fails',
      (tester) async {
        final disk = FailingStore();
        useStore(disk);
        final storage = await StorageService.create();
        await storage.saveSettings(_sampleSettings(monthlyBudget: 2500));

        final adapter = _SwitchableRateAdapter();
        final currencyService = CurrencyService(
          storage,
          adapter: adapter,
          clock: () => _fixedNow,
        );

        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(() => _fixedNow),
            storageProvider.overrideWith((ref) async => storage),
            currencyServiceProvider.overrideWithValue(currencyService),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: GoRouter(
                initialLocation: AppRoutes.settings,
                routes: <RouteBase>[
                  GoRoute(
                    path: AppRoutes.settings,
                    builder: (context, state) => const SettingsPage(),
                  ),
                  GoRoute(
                    path: AppRoutes.onboarding,
                    builder: (context, state) => const Scaffold(
                      body: Center(child: Text('OnboardingScreen')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Refuse writes so clearing settings fails with storageWrite.
        disk.refuseAllWrites = true;

        final clearButton = find.text('Clear data');
        await tester.ensureVisible(clearButton);
        await tester.pumpAndSettle();
        await tester.tap(clearButton);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Clear data'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(SettingsPage), findsOneWidget);
        expect(find.text('Could not save. Please try again.'), findsOneWidget);
        expect(find.text('Clear data'), findsOneWidget);
      },
    );

    testWidgets(
      'Clear Data clears startup recovery warnings so no stale banner survives re-onboarding',
      (tester) async {
        // Seed corrupted pending_write journal so startup produces a recovery warning.
        SharedPreferences.setMockInitialValues(<String, Object>{
          'pending_write': '{broken json',
          'settings': jsonEncode(
            _sampleSettings(monthlyBudget: 3000, allowanceDay: 5).toJson(),
          ),
        });
        final storage = await StorageService.create();
        expect(storage.recoveryWarnings, isNotEmpty);

        final adapter = _SwitchableRateAdapter();
        final currencyService = CurrencyService(
          storage,
          adapter: adapter,
          clock: () => _fixedNow,
        );

        final container = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(() => _fixedNow),
            storageProvider.overrideWith((ref) async => storage),
            currencyServiceProvider.overrideWithValue(currencyService),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const HassebApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Startup warning is present on Home before Clear Data.
        expect(
          container.read(initialLoadProvider).requireValue.hasWarnings,
          isTrue,
        );
        expect(find.byType(HomePage), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);

        // Navigate to Settings and confirm Clear data.
        container.read(goRouterProvider).go(AppRoutes.settings);
        await tester.pumpAndSettle();

        final clearButton = find.text('Clear data');
        await tester.ensureVisible(clearButton);
        await tester.pumpAndSettle();
        await tester.tap(clearButton);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Clear data'),
          ),
        );
        await tester.pumpAndSettle();

        // Startup warnings and storage recovery warnings must be cleared.
        expect(find.byType(OnboardingPage), findsOneWidget);
        expect(
          container.read(initialLoadProvider).requireValue.hasWarnings,
          isFalse,
        );
        expect(storage.recoveryWarnings, isEmpty);

        // Complete onboarding again and verify Home has NO stale warning banner.
        await container
            .read(settingsProvider.notifier)
            .completeOnboarding(monthlyBudget: 2500, allowanceDay: 1);
        await tester.pumpAndSettle();

        expect(find.byType(HomePage), findsOneWidget);
        expect(find.text('Dismiss'), findsNothing);
      },
    );
  });

  group('SettingsPage responsive overflow checks', () {
    for (final (modeName, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'zero overflow at 320px width and 2.0x text scale in $modeName mode (keyboard closed, open, dirty budget, and day sheet)',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final adapter = _SwitchableRateAdapter();
          final currencyService = await _createCurrencyService(
            adapter: adapter,
          );

          // Closed keyboard
          await tester.pumpWidget(
            _buildTestApp(
              settingsNotifier: _SpySettingsNotifier(
                _sampleSettings(monthlyBudget: 12500, allowanceDay: 28),
              ),
              currencyService: currencyService,
              theme: theme,
              textScaler: const TextScaler.linear(2.0),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.textContaining('null'), findsNothing);

          // Dirty budget reveals Save button at 320px + 2.0x text scale
          await tester.enterText(find.byType(TextFormField), '15000');
          await tester.pump();
          expect(find.text('Save'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Open 1-28 Allowance day picker sheet at 320px + 2.0x text scale
          await tester.ensureVisible(
            find.bySemanticsLabel('Allowance day, Day 28'),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel('Allowance day, Day 28'));
          await tester.pumpAndSettle();
          expect(find.text('Choose allowance day'), findsOneWidget);
          expect(tester.takeException(), isNull);
          Navigator.of(tester.element(find.text('Choose allowance day'))).pop();
          await tester.pumpAndSettle();

          // Open keyboard (260px bottom viewInsets) + Unavailable rate state
          final offlineAdapter = _SwitchableRateAdapter()..offline = true;
          final offlineCurrencyService = await _createCurrencyService(
            adapter: offlineAdapter,
          );
          await tester.pumpWidget(
            _buildTestApp(
              settingsNotifier: _SpySettingsNotifier(
                _sampleSettings(monthlyBudget: 12500, allowanceDay: 28),
              ),
              currencyService: offlineCurrencyService,
              theme: theme,
              textScaler: const TextScaler.linear(2.0),
              viewInsets: const EdgeInsets.only(bottom: 260),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Unavailable'), findsOneWidget);
          expect(find.text('Retry'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('SettingsPage pull-to-refresh', () {
    testWidgets(
      'pull-to-refresh reloads settings and triggers live Dio currency refresh while keeping cached fallback offline',
      (tester) async {
        final settingsNotifier = _SpySettingsNotifier(_sampleSettings());
        final adapter = _SwitchableRateAdapter();
        final currencyService = await _createCurrencyService(adapter: adapter);

        await tester.pumpWidget(
          _buildTestApp(
            settingsNotifier: settingsNotifier,
            currencyService: currencyService,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RefreshIndicator), findsOneWidget);
        expect(find.text('1 USD = EGP 50.00'), findsOneWidget);
        expect(find.text('Live'), findsOneWidget);
        expect(adapter.calls, 1);

        // Update live rate on mock Dio adapter and pull down to refresh.
        adapter.usdPerEgp = 1 / 52.0; // 1 USD = 52.00 EGP
        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        expect(settingsNotifier.loadCalls, 1);
        expect(adapter.calls, 2);
        expect(find.text('1 USD = EGP 52.00'), findsOneWidget);
        expect(find.text('Live'), findsOneWidget);

        // Go offline and pull down again: cached fallback is preserved.
        adapter.offline = true;
        await tester.fling(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        expect(settingsNotifier.loadCalls, 2);
        expect(adapter.calls, 3);
        expect(find.text('1 USD = EGP 52.00'), findsOneWidget);
        expect(find.text('Cached'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('SettingsPage bilingual localization & RTL', () {
    testWidgets(
      'switching English <-> العربية updates localeProvider, flips Directionality to RTL, translates cards/badges, and persists',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final storage = await StorageService.create();
        await storage.saveSettings(_sampleSettings());
        final adapter = _SwitchableRateAdapter();
        final currencyService = CurrencyService(
          storage,
          adapter: adapter,
          clock: () => _fixedNow,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              clockProvider.overrideWithValue(() => _fixedNow),
              storageProvider.overrideWith((ref) async => storage),
              currencyServiceProvider.overrideWithValue(currencyService),
            ],
            child: const HassebApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Navigate to Settings tab.
        await tester.tap(find.bySemanticsLabel('Settings').first);
        await tester.pumpAndSettle();

        expect(find.byType(SettingsPage), findsOneWidget);
        expect(find.text('Language'), findsOneWidget);
        expect(find.text('English'), findsOneWidget);
        expect(find.text('العربية'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(SettingsPage))),
          TextDirection.ltr,
        );

        // Tap العربية to switch to Arabic RTL.
        await tester.ensureVisible(find.text('العربية'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('العربية'));
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SettingsPage)),
        );
        expect(container.read(localeProvider), AppLocale.ar);
        expect((await storage.loadSettings()).value.locale, AppLocale.ar);
        expect(
          Directionality.of(tester.element(find.byType(SettingsPage))),
          TextDirection.rtl,
        );
        expect(find.text('التفضيلات'), findsOneWidget);
        expect(find.text('الإعدادات'), findsOneWidget);
        expect(find.text('المظهر'), findsOneWidget);
        expect(find.text('اللغة'), findsOneWidget);
        expect(find.text('أسعار الصرف'), findsOneWidget);
        expect(find.text('مباشر'), findsOneWidget);
        expect(find.text('1 USD = EGP 50.00'), findsOneWidget);
        expect(find.text('مسح البيانات'), findsOneWidget);

        // Switch back to English LTR.
        await tester.ensureVisible(find.text('English'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();

        expect(container.read(localeProvider), AppLocale.en);
        expect(
          Directionality.of(tester.element(find.byType(SettingsPage))),
          TextDirection.ltr,
        );
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Live'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    for (final (modeName, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'zero overflow in Arabic RTL at 320px and 2.0x text scale in $modeName mode',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final adapter = _SwitchableRateAdapter();
          final currencyService = await _createCurrencyService(
            adapter: adapter,
          );
          final notifier = _SpySettingsNotifier(
            _sampleSettings(
              monthlyBudget: 12500,
              allowanceDay: 28,
              locale: AppLocale.ar,
            ),
          );

          await tester.pumpWidget(
            _buildTestApp(
              settingsNotifier: notifier,
              currencyService: currencyService,
              theme: theme,
              locale: const Locale('ar'),
              textScaler: const TextScaler.linear(2.0),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            Directionality.of(tester.element(find.byType(SettingsPage))),
            TextDirection.rtl,
          );
          expect(find.text('الإعدادات'), findsOneWidget);
          expect(find.text('اللغة'), findsOneWidget);
          expect(find.text('أسعار الصرف'), findsOneWidget);
          expect(find.text('مباشر'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}

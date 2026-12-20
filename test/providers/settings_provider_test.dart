// test/providers/settings_provider_test.dart
//
// P1-T5: settingsProvider and themeProvider on the real SharedPreferences
// over a platform store that can fail (test/support/failing_store.dart).
// "Cold reopen" = a new SharedPreferences and a new ProviderContainer over
// the same platform data.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/constants/app_constants.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/models/app_settings.dart';
import 'package:hasseb/providers/initial_load_provider.dart';
import 'package:hasseb/providers/locale_provider.dart';
import 'package:hasseb/providers/settings_provider.dart';
import 'package:hasseb/providers/theme_provider.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../support/failing_store.dart';

const settingsKey = AppConstants.settingsKey;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FailingStore store;
  late ProviderContainer c;

  ProviderContainer cold() {
    useStore(store);
    return ProviderContainer.test();
  }

  setUp(() {
    store = FailingStore();
    c = cold();
  });

  SettingsNotifier notifier() => c.read(settingsProvider.notifier);
  Future<AppSettings> reopened() => cold().read(settingsProvider.future);
  Matcher appError(AppErrorCode code) =>
      throwsA(isA<AppException>().having((e) => e.code, 'code', code));

  test('first launch: initial settings, not onboarded, system theme', () async {
    final s = await c.read(settingsProvider.future);
    expect((s.isOnboarded, s.monthlyBudget), (false, 0.0));
    expect(c.read(themeProvider), ThemeMode.system);
  });

  test('onboarding is saved and survives a cold restart', () async {
    await c.read(settingsProvider.future);
    await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
    final s = c.read(settingsProvider).requireValue;
    expect((s.isOnboarded, s.monthlyBudget, s.allowanceDay), (true, 3100, 1));
    expect(await reopened(), s);
  });

  group('validation (the AppSettings constructor decides)', () {
    for (final (name, budget, day) in [
      ('allowance day 29', 3100.0, 29),
      ('allowance day 0', 3100.0, 0),
      ('budget 0', 0.0, 1),
      ('negative budget', -5.0, 1),
    ]) {
      test('$name → invalidData, nothing saved', () async {
        await c.read(settingsProvider.future);
        await expectLater(
          notifier().completeOnboarding(
            monthlyBudget: budget,
            allowanceDay: day,
          ),
          appError(AppErrorCode.invalidData),
        );
        expect(c.read(settingsProvider).requireValue.isOnboarded, isFalse);
        expect(await store.stored(settingsKey), isNull);
      });
    }
  });

  test('court C1: a reload, then a theme change, keeps onboarding', () async {
    await c.read(settingsProvider.future);
    await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 5);
    await notifier().load();
    c.invalidate(settingsProvider);
    await c.read(settingsProvider.future);
    await notifier().setThemeMode(AppThemeMode.dark);
    final s = await reopened();
    expect(
      (s.isOnboarded, s.allowanceDay, s.themeMode),
      (true, 5, AppThemeMode.dark),
    );
  });

  test('theme: follows settings; a budget change does not rebuild it; a '
      'theme change does not rebuild startup', () async {
    await c.read(initialLoadProvider.future);
    await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
    var themeChanges = 0;
    var startupChanges = 0;
    c.listen(themeProvider, (_, _) => themeChanges++);
    c.listen(initialLoadProvider, (_, _) => startupChanges++);

    await notifier().updateBudget(4000);
    expect(c.read(themeProvider), ThemeMode.system);
    expect(themeChanges, 0);

    await notifier().setThemeMode(AppThemeMode.light);
    expect(c.read(themeProvider), ThemeMode.light);
    expect(themeChanges, 1);
    expect(c.read(initialLoadProvider).hasValue, isTrue);
    expect(startupChanges, 0, reason: 'no splash flash on a settings edit');
  });

  group('failed saves: the state always equals disk', () {
    Future<AppSettings> onboarded() async {
      await c.read(settingsProvider.future);
      await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
      return c.read(settingsProvider).requireValue;
    }

    for (final mode in ['refused', 'throws']) {
      test('$mode → error, old value kept, cold reopen agrees', () async {
        final before = await onboarded();
        (mode == 'refused' ? store.refuseSet : store.throwSet).add(settingsKey);
        await expectLater(
          notifier().updateBudget(9999),
          appError(AppErrorCode.storageWrite),
        );
        expect(c.read(settingsProvider).requireValue, before);
        store.heal();
        expect(await reopened(), before);
      });
    }

    test('court C9: platform saved it, then failed → state shows what disk '
        'holds', () async {
      await onboarded();
      store.persistThenThrow.add(settingsKey);
      await expectLater(
        notifier().updateBudget(9999),
        appError(AppErrorCode.storageWrite),
      );
      expect(c.read(settingsProvider).requireValue.monthlyBudget, 9999);
      store.heal();
      expect((await reopened()).monthlyBudget, 9999);
    });

    test('failed save AND failed re-read → error state, changes refused '
        'until load() works', () async {
      await onboarded();
      store.refuseSet.add(settingsKey);
      store.failReads = true;
      await expectLater(
        notifier().updateBudget(9999),
        appError(AppErrorCode.storageWrite),
      );
      expect(c.read(settingsProvider).hasError, isTrue);
      store.refuseSet.clear();
      await expectLater(
        notifier().setThemeMode(AppThemeMode.dark),
        appError(AppErrorCode.storageRead),
      );
      store.heal();
      await notifier().load();
      expect(c.read(settingsProvider).requireValue.monthlyBudget, 3100);
      expect(
        c.read(settingsProvider).requireValue.themeMode,
        AppThemeMode.system,
      );
    });
  });

  group('ordering', () {
    test('two changes started together both land', () async {
      await c.read(settingsProvider.future);
      await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
      await Future.wait([
        notifier().setThemeMode(AppThemeMode.dark),
        notifier().updateBudget(5000),
      ]);
      final s = await reopened();
      expect((s.monthlyBudget, s.themeMode), (5000, AppThemeMode.dark));
      expect(c.read(settingsProvider).requireValue, s);
    });

    test('court C2: a change started during a reload is not lost', () async {
      await c.read(settingsProvider.future);
      await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
      final reload = notifier().load();
      final change = notifier().updateAllowanceDay(10);
      await Future.wait([reload, change]);
      expect(c.read(settingsProvider).requireValue.allowanceDay, 10);
      expect((await reopened()).allowanceDay, 10);
    });
  });

  test('damaged settings: defaults + one startup warning; acknowledged and '
      'replaced by onboarding → no warning after a reload', () async {
    await store.setValue('String', 'flutter.$settingsKey', '{broken');
    final startup = await c.read(initialLoadProvider.future);
    expect(startup.warnings, hasLength(1));
    expect(c.read(settingsProvider).requireValue.isOnboarded, isFalse);
    await c.read(initialLoadProvider.notifier).acknowledgeWarnings();
    expect(c.read(initialLoadProvider).requireValue.hasWarnings, isFalse);

    // Still damaged on disk: a reload truthfully reports it again.
    c.read(initialLoadProvider.notifier).retry();
    expect((await c.read(initialLoadProvider.future)).hasWarnings, isTrue);

    await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
    c.read(initialLoadProvider.notifier).retry();
    expect((await c.read(initialLoadProvider.future)).hasWarnings, isFalse);
    expect((await reopened()).isOnboarded, isTrue);
  });

  test('locale: defaults to en, persists setLocale(ar) across cold restart, '
      'and localeProvider only rebuilds on locale changes', () async {
    await c.read(initialLoadProvider.future);
    expect(c.read(localeProvider), AppLocale.en);

    var localeChanges = 0;
    var startupChanges = 0;
    c.listen(localeProvider, (_, _) => localeChanges++);
    c.listen(initialLoadProvider, (_, _) => startupChanges++);

    await notifier().completeOnboarding(monthlyBudget: 3100, allowanceDay: 1);
    await notifier().setThemeMode(AppThemeMode.dark);
    expect(c.read(localeProvider), AppLocale.en);
    expect(localeChanges, 0);

    await notifier().setLocale(AppLocale.ar);
    expect(c.read(localeProvider), AppLocale.ar);
    expect(localeChanges, 1);
    expect(startupChanges, 0);

    final persisted = await reopened();
    expect(persisted.locale, AppLocale.ar);
    expect(persisted.isOnboarded, isTrue);
    expect(persisted.themeMode, AppThemeMode.dark);

    await notifier().setLocale(AppLocale.en);
    expect(c.read(localeProvider), AppLocale.en);
    expect(localeChanges, 2);
    expect((await reopened()).locale, AppLocale.en);
  });
}

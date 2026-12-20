import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/allowance_countdown.dart';
import 'package:hasseb/widgets/atmospheric_background.dart';
import 'package:hasseb/widgets/daily_limit_card.dart';
import 'package:hasseb/widgets/floating_nav_bar.dart';
import 'package:hasseb/widgets/pill_button.dart';
import 'package:hasseb/widgets/quick_add_field.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {ThemeData? theme, double? width}) {
  final content = width == null ? child : SizedBox(width: width, child: child);
  return MaterialApp(
    theme: theme ?? AppTheme.light,
    home: AtmosphericBackground(
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: content,
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('DailyLimitCard', () {
    testWidgets('renders all 3 tones, fires onAddExpense, and shows footer', (
      tester,
    ) async {
      var addTaps = 0;

      for (final (tone, label, amount)
          in const <(DailyLimitTone, String, String)>[
            (DailyLimitTone.onTrack, 'On track', 'EGP 85.00'),
            (DailyLimitTone.caution, 'Tight budget', 'EGP 18.00'),
            (DailyLimitTone.overBudget, 'Over budget', '-EGP 25.00'),
          ]) {
        await tester.pumpWidget(
          _wrap(
            DailyLimitCard(
              availableText: amount,
              statusLabel: label,
              tone: tone,
              dailyTargetText: 'EGP 100.00',
              spentTodayText: 'EGP 15.00',
              onAddExpense: () => addTaps++,
              remainingCycleText: 'EGP 1,550 / 2,500 · 12 days left',
              cycleProgress: 0.38,
              footer: const AllowanceCountdown(
                daysLeft: 12,
                nextAllowanceDateText: 'Dec 20',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Available to spend now'), findsOneWidget);
        expect(find.text(amount), findsOneWidget);
        expect(find.text(label), findsOneWidget);
        expect(find.text('Daily target'), findsOneWidget);
        expect(find.text('EGP 100.00'), findsOneWidget);
        expect(find.text('Spent today'), findsOneWidget);
        expect(find.text('EGP 15.00'), findsOneWidget);
        expect(find.text('Remaining cycle budget'), findsOneWidget);
        expect(find.text('EGP 1,550 / 2,500 · 12 days left'), findsOneWidget);
        expect(find.text('Next allowance in 12 days'), findsOneWidget);
        expect(find.text('Dec 20'), findsOneWidget);

        final heroText = tester.widget<Text>(find.text(amount));
        if (tone == DailyLimitTone.overBudget) {
          expect(heroText.style?.color, AppColors.light.coralText);
        } else {
          expect(heroText.style?.color, AppColors.light.onSurface);
        }
      }

      await tester.tap(find.byType(PillButton));
      await tester.pump();
      expect(addTaps, 1);
    });

    testWidgets(
      'renders with zero overflow at 320px width in light and dark themes',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await tester.pumpWidget(
            _wrap(
              DailyLimitCard(
                availableText: '-EGP 12,345.67',
                statusLabel: 'Over budget',
                tone: DailyLimitTone.overBudget,
                dailyTargetText: 'EGP 1,250.00',
                spentTodayText: 'EGP 13,595.67',
                onAddExpense: () {},
                remainingCycleText: '-EGP 9,850 / 25,000 · 28 days left',
                cycleProgress: 1.5,
                footer: const AllowanceCountdown(
                  daysLeft: 28,
                  nextAllowanceDateText: 'Jan 15',
                ),
              ),
              theme: theme,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('-EGP 12,345.67'), findsOneWidget);
        }
      },
    );

    testWidgets(
      'renders full Remaining cycle budget without single-line clipping at 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          _wrap(
            DailyLimitCard(
              availableText: '-EGP 95,253.00',
              statusLabel: 'Over budget',
              tone: DailyLimitTone.overBudget,
              dailyTargetText: 'EGP 2,500.00',
              spentTodayText: 'EGP 97,753.00',
              onAddExpense: () {},
              remainingCycleText: '-EGP 95,253 / 5,000 · 2 days left',
              cycleProgress: 1.0,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final labelFinder = find.text('Remaining cycle budget');
        expect(labelFinder, findsOneWidget);
        final labelWidget = tester.widget<Text>(labelFinder);
        expect(labelWidget.maxLines, 2);
        expect(labelWidget.softWrap, isTrue);
        expect(labelWidget.overflow, isNot(TextOverflow.ellipsis));
      },
    );

    for (final (modeName, theme) in <(String, ThemeData)>[
      ('Light', AppTheme.light),
      ('Dark', AppTheme.dark),
    ]) {
      testWidgets(
        'animates availableText, status pill, and cycleProgress with zero overflow at 320px + 2.0x text scale in $modeName mode',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          Widget buildCard({
            required String availableText,
            required String statusLabel,
            required DailyLimitTone tone,
            required double cycleProgress,
          }) {
            return MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2.0)),
                child: child!,
              ),
              home: AtmosphericBackground(
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: DailyLimitCard(
                      availableText: availableText,
                      statusLabel: statusLabel,
                      tone: tone,
                      dailyTargetText: 'EGP 100.00',
                      spentTodayText: 'EGP 25.00',
                      onAddExpense: () {},
                      remainingCycleText: 'EGP 1,800 / 3,000 · 12 days left',
                      cycleProgress: cycleProgress,
                    ),
                  ),
                ),
              ),
            );
          }

          await tester.pumpWidget(
            buildCard(
              availableText: 'EGP 120.00',
              statusLabel: 'On track',
              tone: DailyLimitTone.onTrack,
              cycleProgress: 0.20,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(AnimatedSwitcher), findsNWidgets(2));
          expect(
            find.byKey(const ValueKey<String>('EGP 120.00')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey<String>('On track')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<LinearProgressIndicator>(
                  find.byType(LinearProgressIndicator),
                )
                .value,
            closeTo(0.20, 0.001),
          );
          expect(tester.takeException(), isNull);

          // Update state and verify smooth mid-animation and settled values.
          await tester.pumpWidget(
            buildCard(
              availableText: '-EGP 12,345.67',
              statusLabel: 'Over budget',
              tone: DailyLimitTone.overBudget,
              cycleProgress: 0.85,
            ),
          );
          await tester.pump(const Duration(milliseconds: 120));

          final midProgress = tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value!;
          expect(midProgress, greaterThan(0.20));
          expect(midProgress, lessThan(0.85));
          expect(tester.takeException(), isNull);

          await tester.pumpAndSettle();

          expect(
            find.byKey(const ValueKey<String>('-EGP 12,345.67')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey<String>('Over budget')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<LinearProgressIndicator>(
                  find.byType(LinearProgressIndicator),
                )
                .value,
            closeTo(0.85, 0.001),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('FloatingNavBar', () {
    testWidgets(
      'animates active tab pill with AnimatedContainer and settles cleanly',
      (tester) async {
        var activeIndex = 0;
        const items = <FloatingNavItem>[
          FloatingNavItem(icon: Icons.home_outlined, label: 'Home'),
          FloatingNavItem(icon: Icons.receipt_long_outlined, label: 'History'),
          FloatingNavItem(icon: Icons.settings_outlined, label: 'Settings'),
        ];

        await tester.pumpWidget(
          _wrap(
            StatefulBuilder(
              builder: (context, setState) => FloatingNavBar(
                items: items,
                currentIndex: activeIndex,
                onTap: (index) => setState(() => activeIndex = index),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AnimatedContainer), findsNWidgets(3));
        await tester.tap(find.bySemanticsLabel('History'));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        expect(activeIndex, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('PillButton', () {
    testWidgets(
      'renders meta right-aligned on a single row at 320px in light and dark modes',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await tester.pumpWidget(
            _wrap(
              PillButton(
                label: 'Add expense',
                icon: const Icon(Icons.add_rounded, size: 18),
                meta: '30 sec',
                style: PillButtonStyle.primary,
                onPressed: () {},
              ),
              theme: theme,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final labelRect = tester.getRect(find.text('Add expense'));
          final metaRect = tester.getRect(find.text('30 sec'));
          expect(metaRect.left, greaterThan(labelRect.left));
          expect(
            (metaRect.center.dy - labelRect.center.dy).abs(),
            lessThan(4.0),
          );
        }
      },
    );

    testWidgets(
      'renders with zero vertical clip or overflow under 2.0x text scaling at 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!,
            ),
            home: AtmosphericBackground(
              child: Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: PillButton(
                      label: 'Add expense',
                      icon: const Icon(Icons.add_rounded, size: 18),
                      meta: '30 sec',
                      style: PillButtonStyle.primary,
                      onPressed: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final buttonRect = tester.getRect(find.byType(PillButton));
        final labelRect = tester.getRect(find.text('Add expense'));
        expect(buttonRect.height, greaterThan(48.0));
        expect(labelRect.top, greaterThanOrEqualTo(buttonRect.top));
        expect(labelRect.bottom, lessThanOrEqualTo(buttonRect.bottom));
      },
    );
  });

  group('AllowanceCountdown', () {
    testWidgets('uses singular for 1 day and plural for other day counts', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const AllowanceCountdown(
            daysLeft: 1,
            nextAllowanceDateText: 'Dec 18',
          ),
        ),
      );
      expect(find.text('Next allowance in 1 day'), findsOneWidget);
      expect(find.text('Dec 18'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const AllowanceCountdown(
            daysLeft: 12,
            nextAllowanceDateText: 'Dec 29',
          ),
        ),
      );
      expect(find.text('Next allowance in 12 days'), findsOneWidget);
      expect(find.text('Dec 29'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          const AllowanceCountdown(
            daysLeft: 3,
            nextAllowanceDateText: 'Jan 1',
            customLabel: 'Allowance resets soon',
          ),
        ),
      );
      expect(find.text('Allowance resets soon'), findsOneWidget);
      expect(find.text('Jan 1'), findsOneWidget);
    });
  });

  group('QuickAddField', () {
    testWidgets(
      'submits text, clears on true, preserves on false, and prevents double submit',
      (tester) async {
        final submitted = <String>[];
        var returnValue = true;
        Completer<bool>? pending;

        await tester.pumpWidget(
          _wrap(
            QuickAddField(
              onSubmit: (raw) {
                submitted.add(raw);
                final currentPending = pending;
                if (currentPending != null) return currentPending.future;
                return Future<bool>.value(returnValue);
              },
            ),
          ),
        );

        // Valid submit clears text.
        await tester.enterText(find.byType(TextField), 'Koshary 45');
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        await tester.pumpAndSettle();
        expect(submitted, <String>['Koshary 45']);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          isEmpty,
        );

        // Invalid submit preserves text.
        returnValue = false;
        await tester.enterText(find.byType(TextField), 'just words');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        expect(submitted, <String>['Koshary 45', 'just words']);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'just words',
        );

        // Pending submit shows progress indicator and blocks duplicate tap.
        pending = Completer<bool>();
        await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(submitted.length, 3);

        // Second tap while submitting is ignored.
        await tester.tap(find.byTooltip('Quick add'));
        await tester.pump();
        expect(submitted.length, 3);

        pending.complete(true);
        await tester.pumpAndSettle();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          isEmpty,
        );
      },
    );

    testWidgets('retains focus when onSubmit returns false', (tester) async {
      var returnValue = false;

      await tester.pumpWidget(
        _wrap(QuickAddField(onSubmit: (_) async => returnValue)),
      );

      final fieldFinder = find.byType(TextField);
      await tester.tap(fieldFinder);
      await tester.pump();
      await tester.enterText(fieldFinder, 'invalid entry');
      await tester.pump();

      final focusNode = tester.widget<TextField>(fieldFinder).focusNode!;
      expect(focusNode.hasFocus, isTrue);

      // Submit via Send button with validation failure -> keeps focus.
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isTrue);
      expect(
        tester.widget<TextField>(fieldFinder).controller?.text,
        'invalid entry',
      );

      // Submit via keyboard Send action with validation failure -> keeps focus.
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isTrue);

      // Valid submit clears text and releases focus.
      returnValue = true;
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      expect(focusNode.hasFocus, isFalse);
      expect(tester.widget<TextField>(fieldFinder).controller?.text, isEmpty);
    });
  });
}

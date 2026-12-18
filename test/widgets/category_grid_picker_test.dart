import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/atmospheric_background.dart';
import 'package:hasseb/widgets/category_grid_picker.dart';
import 'package:material_ui/material_ui.dart';

const List<CategoryPickerItem> _sampleItems = <CategoryPickerItem>[
  CategoryPickerItem(
    id: 'food',
    label: 'Food',
    icon: Icons.restaurant_outlined,
  ),
  CategoryPickerItem(
    id: 'transport',
    label: 'Transport',
    icon: Icons.directions_bus_outlined,
  ),
  CategoryPickerItem(
    id: 'phone_internet',
    label: 'Phone & Internet',
    icon: Icons.wifi_outlined,
  ),
  CategoryPickerItem(
    id: 'study_materials',
    label: 'Study Materials',
    icon: Icons.menu_book_outlined,
  ),
  CategoryPickerItem(
    id: 'outings',
    label: 'Outings',
    icon: Icons.local_activity_outlined,
  ),
  CategoryPickerItem(
    id: 'bills',
    label: 'Bills',
    icon: Icons.receipt_outlined,
  ),
];

Widget _wrapPicker(
  Widget child, {
  ThemeData? theme,
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light,
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: inner!,
    ),
    home: AtmosphericBackground(
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  group('CategoryGridPicker', () {
    testWidgets('renders items, fires onSelected, and respects enabled flag', (
      tester,
    ) async {
      final selectedIds = <String>[];

      await tester.pumpWidget(
        _wrapPicker(
          CategoryGridPicker(
            items: _sampleItems,
            selectedId: 'food',
            onSelected: selectedIds.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final item in _sampleItems) {
        expect(find.text(item.label), findsOneWidget);
      }

      await tester.tap(find.text('Transport'));
      await tester.pump();
      expect(selectedIds, <String>['transport']);

      // Disabled picker ignores taps.
      await tester.pumpWidget(
        _wrapPicker(
          CategoryGridPicker(
            items: _sampleItems,
            selectedId: 'transport',
            enabled: false,
            onSelected: selectedIds.add,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Bills'));
      await tester.pump();
      expect(selectedIds, <String>['transport']);
    });

    testWidgets(
      'uses colorScheme.primary and onPrimary for selected tile in light and dark modes',
      (tester) async {
        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await tester.pumpWidget(
            _wrapPicker(
              CategoryGridPicker(
                items: _sampleItems,
                selectedId: 'food',
                onSelected: (_) {},
              ),
              theme: theme,
            ),
          );
          await tester.pumpAndSettle();

          final foodText = tester.widget<Text>(find.text('Food'));
          expect(foodText.style?.color, theme.colorScheme.onPrimary);

          final foodInk = tester.widget<Ink>(
            find.ancestor(
              of: find.text('Food'),
              matching: find.byType(Ink),
            ),
          );
          final decoration = foodInk.decoration as BoxDecoration?;
          expect(decoration?.color, theme.colorScheme.primary);
        }
      },
    );

    testWidgets(
      'renders with zero overflow or vertical clipping at 320px width and 2.0x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await tester.pumpWidget(
            _wrapPicker(
              CategoryGridPicker(
                items: _sampleItems,
                selectedId: 'study_materials',
                onSelected: (_) {},
              ),
              theme: theme,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          // 3 columns at < 330px -> 6 items = 2 rows.
          expect(find.byType(IntrinsicHeight), findsNWidgets(2));
        }
      },
    );

    testWidgets('uses 4 columns on wider viewports', (tester) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        _wrapPicker(
          CategoryGridPicker(
            items: _sampleItems,
            selectedId: 'food',
            onSelected: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 4 columns at >= 330px -> 6 items = 2 rows, 4th item on row 1.
      final foodRect = tester.getRect(find.text('Food'));
      final studyRect = tester.getRect(find.text('Study Materials'));
      expect((foodRect.top - studyRect.top).abs(), lessThan(40));
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/theme/theme.dart';
import 'package:hasseb/widgets/expense_row.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {double? width}) {
  final content = width == null ? child : SizedBox(width: width, child: child);
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: Center(child: content)),
  );
}

void main() {
  testWidgets(
    'renders title, subtitle, amountText, and optional secondaryAmountText',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ExpenseRow(
            title: 'Morning Coffee',
            subtitle: 'Food · 08:30',
            amountText: 'EGP 85.00',
            secondaryAmountText: r'$1.70',
            icon: Icons.coffee_outlined,
          ),
        ),
      );

      expect(find.text('Morning Coffee'), findsOneWidget);
      expect(find.text('Food · 08:30'), findsOneWidget);
      expect(find.text('EGP 85.00'), findsOneWidget);
      expect(find.text(r'$1.70'), findsOneWidget);
      expect(find.byIcon(Icons.coffee_outlined), findsOneWidget);
    },
  );

  testWidgets('fires onTap and onDelete callbacks', (tester) async {
    var tapped = 0;
    var deleted = 0;

    await tester.pumpWidget(
      _wrap(
        ExpenseRow(
          title: 'Metro Ticket',
          subtitle: 'Transport · 09:15',
          amountText: 'EGP 15.00',
          icon: Icons.train_outlined,
          onTap: () => tapped++,
          onDelete: () => deleted++,
        ),
      ),
    );

    await tester.tap(find.text('Metro Ticket'));
    await tester.pump();
    expect(tapped, 1);
    expect(deleted, 0);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pump();
    expect(deleted, 1);
  });

  testWidgets(
    'renders without overflow at 320px width with long title, amount, and delete',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          ExpenseRow(
            title: 'Supermarket Weekly Groceries And Household Supplies Bundle',
            subtitle: 'Groceries · Today 18:45',
            amountText: 'EGP 1,250.00',
            secondaryAmountText: r'$25.00',
            icon: Icons.shopping_cart_outlined,
            onTap: () {},
            onDelete: () {},
          ),
          width: 320,
        ),
      );

      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('EGP 1,250.00'), findsOneWidget);
      expect(find.byTooltip('Delete'), findsOneWidget);
    },
  );

  testWidgets(
    'renders Transport · 09:04 alongside EGP 99,999.00 with zero overflow',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          ExpenseRow(
            title: 'car',
            subtitle: 'Transport · 09:04',
            amountText: 'EGP 99,999.00',
            icon: Icons.directions_bus_outlined,
            onTap: () {},
            onDelete: () {},
          ),
          width: 360,
        ),
      );

      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('car'), findsOneWidget);
      expect(find.text('Transport · 09:04'), findsOneWidget);
      expect(find.text('EGP 99,999.00'), findsOneWidget);
      expect(tester.getSize(find.byTooltip('Delete')).width, 36);
    },
  );

  testWidgets(
    'renders with zero overflow at 320px width under 2.0x text scaling',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: ExpenseRow(
                  title: 'Supermarket Weekly Groceries And Household Supplies',
                  subtitle: 'Food · 18:45',
                  amountText: 'EGP 99,999.00',
                  secondaryAmountText: 'USD 2,000.00',
                  icon: Icons.shopping_cart_outlined,
                  onTap: () {},
                  onDelete: () {},
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('EGP 99,999.00'), findsOneWidget);
      expect(find.text('USD 2,000.00'), findsOneWidget);
      expect(find.byTooltip('Delete'), findsOneWidget);
    },
  );

  testWidgets('wraps leading icon in Hero only when iconHeroTag is provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const ExpenseRow(
          title: 'Plain Coffee',
          subtitle: 'Food · 08:30',
          amountText: 'EGP 45.00',
          icon: Icons.coffee_outlined,
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);

    await tester.pumpWidget(
      _wrap(
        const ExpenseRow(
          title: 'Hero Coffee',
          subtitle: 'Food · 08:30',
          amountText: 'EGP 45.00',
          icon: Icons.coffee_outlined,
          iconHeroTag: 'expense-icon-42',
        ),
      ),
    );
    final hero = tester.widget<Hero>(find.byType(Hero));
    expect(hero.tag, 'expense-icon-42');
  });
}

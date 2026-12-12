import 'package:flutter_test/flutter_test.dart';

import 'package:hasseb/app.dart';

void main() {
  // TODO(P6; Statistics, settings and QA; replace this scaffold with app/navigation regression tests):
  // TODO(P6 dependencies: P3 app/router and P3/P4/P5/P6 UI implementations):
  testWidgets('Hasseb app scaffold renders', (tester) async {
    await tester.pumpWidget(const HassebApp());
    expect(find.text('Hasseb - repository scaffold'), findsOneWidget);
  });
}

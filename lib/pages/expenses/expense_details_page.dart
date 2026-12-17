import 'package:material_ui/material_ui.dart';

/// Placeholder expense details page.
class ExpenseDetailsPage extends StatelessWidget {
  const ExpenseDetailsPage({super.key, required this.expenseId});

  final String expenseId;

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('ExpenseDetailsPage')));
  }
}

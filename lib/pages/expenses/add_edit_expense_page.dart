import 'package:material_ui/material_ui.dart';

/// Placeholder add/edit expense page.
class AddEditExpensePage extends StatelessWidget {
  const AddEditExpensePage({super.key, this.expenseId});

  final String? expenseId;

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('AddEditExpensePage')));
  }
}

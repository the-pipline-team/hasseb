// lib/core/utils/expense_id_generator.dart
//
// Shared collision-resistant local ID generator for newly created expenses.
// PURE DART — no Flutter imports.

int _expenseIdSequence = 0;

/// Returns a unique local expense ID from [now] and a monotonically increasing
/// in-session counter.
String nextExpenseId(DateTime now) {
  _expenseIdSequence++;
  return 'exp_${now.microsecondsSinceEpoch}_$_expenseIdSequence';
}

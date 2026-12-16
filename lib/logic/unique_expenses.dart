// lib/logic/unique_expenses.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
//
// ONE rule for duplicate IDs, used by every screen's calculation (Home daily
// limit, Today list, History, Statistics) BEFORE any month/day filtering
// (review round 2): the FIRST record with a given ID wins. So all four
// screens always describe the same set of expenses, whatever the input
// order. P1's normal load already removes duplicates; this is the safety
// net if a list ever contains one (for example during a cross-month move).
//
// PURE DART: no Flutter or Riverpod imports.

import '../models/expense.dart';

/// [expenses] with only the first record for each ID, order kept.
List<Expense> uniqueById(Iterable<Expense> expenses) {
  final seen = <String>{};
  return [
    for (final expense in expenses)
      if (seen.add(expense.id)) expense,
  ];
}

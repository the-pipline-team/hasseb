// lib/providers/statistics_providers.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// Used by: P6's Statistics page; P6's month selector picks (year, month).
//
// PROPOSED CONTRACT (TASKS.md Day 1 lock: needs team approval):
//   categoryTotalsProvider((year, month))
//     Provider.family<AsyncValue<CategoryTotals>, (int, int)>
//     CategoryTotals { totals (every category, 0 if unused), total,
//       expenseCount, percentOf(c), topCategory (null when empty),
//       nonZeroSorted }
// Calendar month in local time (not the allowance cycle). Loading and
// errors pass through from P1 (expenseSourceProvider).
//
// The family argument is a record, which has value equality, so
// `categoryTotalsProvider((2028, 3))` is the same provider on every build.
// Each month is disposed when no screen watches it.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/category_totals.dart';
import 'p2_sources.dart';

final categoryTotalsProvider = Provider.autoDispose
    .family<AsyncValue<CategoryTotals>, (int year, int month)>((ref, ym) {
      final (year, month) = ym;
      return mapAsync(
        ref.watch(expenseSourceProvider),
        (expenses) =>
            calculateCategoryTotals(expenses, year: year, month: month),
      );
    });

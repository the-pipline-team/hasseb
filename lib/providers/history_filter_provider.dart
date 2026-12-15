// lib/providers/history_filter_provider.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// Used by: P5's History page (month selector, search box, category chips,
// "load more"). filteredExpensesProvider (history_providers.dart) combines
// this filter with P1's expensesProvider once P1-T4 lands.
//
// PROPOSED CONTRACT (TASKS.md Day 1 lock: needs team approval):
//   NotifierProvider<HistoryFilterNotifier, HistoryFilter>
//   state  : HistoryFilter (pure value, lib/logic/history_filter.dart)
//   actions: showMonth, previousMonth, nextMonth, search, selectCategory,
//            clear, loadMore. Every action except loadMore resets to page 1.
//   no loading/error state: it is synchronous and never fails.
// P5: ref.watch(historyFilterProvider) to display,
//     ref.read(historyFilterProvider.notifier).search('uber') for actions.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../enums/category.dart';
import '../logic/history_filter.dart';
import 'today_provider.dart';

final historyFilterProvider =
    NotifierProvider<HistoryFilterNotifier, HistoryFilter>(
      HistoryFilterNotifier.new,
    );

class HistoryFilterNotifier extends Notifier<HistoryFilter> {
  /// Opens on the current calendar month, page 1, no search. Reads the
  /// app's one clock (clockProvider) once: the History screen keeps the
  /// month the user picked even if midnight passes while it is open.
  @override
  HistoryFilter build() => HistoryFilter.forMonthOf(ref.read(clockProvider)());

  void showMonth(int year, int month) => state = state.withMonth(year, month);
  void previousMonth() => state = state.previousMonth();
  void nextMonth() => state = state.nextMonth();
  void search(String query) => state = state.withQuery(query);
  void selectCategory(ExpenseCategory? category) =>
      state = state.withCategory(category);
  void clear() => state = state.cleared();
  void loadMore() => state = state.nextPage();
}
